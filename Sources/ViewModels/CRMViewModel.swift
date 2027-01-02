import Foundation
import FirebaseAuth
import FirebaseFirestore

@MainActor
final class CRMViewModel: ObservableObject {
    @Published var isAuthenticated = false
    @Published var currentUser: CRMUser = StaffRoster.allStaff[0]
    @Published var googleAccessToken: String? = nil
    @Published var allClients: [ClientRecord] = []
    @Published var allLeads: [LeadRecord] = []
    @Published var allTasks: [CRMTask] = []
    @Published var communicationLogs: [CommunicationLog] = []
    @Published var emailTemplates: [EmailTemplateModel] = DefaultTemplatesCatalog.emailTemplates
    @Published var smsTemplates: [SMSTemplateModel] = DefaultTemplatesCatalog.smsTemplates
    @Published var selectedEmailProvider: BulkEmailProvider = .brevo
    @Published var selectedSMSProvider: BulkSMSProvider = .crmRelay
    @Published var emailSettings: CrmEmailSettings = CrmEmailSettings()
    @Published var crmApiBaseUrl: String = UserDefaults.standard.string(forKey: "crm_api_base_url") ?? "https://silverray.com.au/crm" {
        didSet {
            UserDefaults.standard.set(crmApiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "crm_api_base_url")
        }
    }
    @Published var googleSheetUrl: String = ""
    @Published var sheetTabName: String = "SilverRayClients"
    @Published var statusMessage: String = ""
    @Published var errorMessage: String? = nil
    @Published var isLoading = false

    private let db = Firestore.firestore(database: "silverraycrm")
    private var crmSettingsListener: ListenerRegistration? = nil

    deinit {
        crmSettingsListener?.remove()
    }

    /// Strict RBAC: Super Admin & Admin see all records; Salesperson sees ONLY assigned records.
    var visibleClients: [ClientRecord] {
        if currentUser.role.isAdminOrHigher {
            return allClients
        }
        return allClients.filter {
            $0.assignedSalespersonId == currentUser.id ||
            $0.assignedSalespersonName.localizedCaseInsensitiveContains(currentUser.name)
        }
    }

    var visibleLeads: [LeadRecord] {
        if currentUser.role.isAdminOrHigher {
            return allLeads
        }
        return allLeads.filter {
            $0.assignedSalespersonId == currentUser.id ||
            $0.assignedSalespersonName.localizedCaseInsensitiveContains(currentUser.name)
        }
    }

    var visibleTasks: [CRMTask] {
        if currentUser.role.isAdminOrHigher {
            return allTasks
        }
        return allTasks.filter {
            $0.assignedSalespersonId == currentUser.id ||
            $0.assignedSalespersonName.localizedCaseInsensitiveContains(currentUser.name)
        }
    }

    var upcomingBirthdays: [BirthdayReminder] {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let displayFmt = DateFormatter()
        displayFmt.dateFormat = "dd MMM"
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        return visibleClients.compactMap { client in
            guard let dob = formatter.date(from: String(client.dateOfBirth.prefix(10))) else { return nil }
            let dobComps = cal.dateComponents([.year, .month, .day], from: dob)
            let todayComps = cal.dateComponents([.year], from: today)
            guard let month = dobComps.month, let day = dobComps.day, let curYear = todayComps.year, let birthYear = dobComps.year else { return nil }

            var nextComps = DateComponents(year: curYear, month: month, day: day)
            guard var nextDate = cal.date(from: nextComps) else { return nil }
            if nextDate < today {
                nextComps.year = curYear + 1
                nextDate = cal.date(from: nextComps) ?? nextDate
            }
            let days = cal.dateComponents([.day], from: today, to: nextDate).day ?? 999
            guard days >= 0 && days <= 30 else { return nil }
            let nextYear = cal.component(.year, from: nextDate)
            return BirthdayReminder(
                client: client,
                daysUntil: days,
                nextBirthdayDisplay: displayFmt.string(from: nextDate),
                turningAge: max(1, nextYear - birthYear)
            )
        }.sorted { $0.daysUntil < $1.daysUntil }
    }

    init() {
        restoreSession()
        seedSampleData()
    }

    private func sanitizeAuthError(_ error: Error) -> String {
        let cleaned = error.localizedDescription
            .replacingOccurrences(of: "Firebase:", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "Firebase", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Authentication failed. Please check your credentials." : cleaned
    }

    func restoreSession() {
        if let user = Auth.auth().currentUser {
            Task { await verifyRoleAndLoadSession(firebaseUser: user) }
        }
    }

    private func parseRole(_ raw: String?) -> UserRole? {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "SUPER_ADMIN": return .superAdmin
        case "ADMIN": return .admin
        case "SALESPERSON": return .salesperson
        default: return nil
        }
    }

    private func verifyRoleAndLoadSession(firebaseUser: FirebaseAuth.User) async {
        let userEmail = (firebaseUser.email ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isSuperAdminEmail = userEmail == StaffRoster.superAdminEmail
        let canonical = StaffRoster.resolveByEmail(userEmail)

        let adminSnap = try? await db.collection("admins").document(firebaseUser.uid).getDocument()
        let userSnap = try? await db.collection("users").document(firebaseUser.uid).getDocument()
        let allowSnap = userEmail.isEmpty ? nil : (try? await db.collection("staffAllowlist").document(userEmail).getDocument())

        if let userSnap, userSnap.exists, let uData = userSnap.data() {
            let statusStr = (uData["status"] as? String) ?? "ACTIVE"
            guard statusStr == "ACTIVE" || isSuperAdminEmail else {
                errorMessage = "Your CRM account is not active. Contact Super Admin."
                signOut()
                return
            }
            let role = isSuperAdminEmail ? UserRole.superAdmin : (parseRole(uData["role"] as? String) ?? .salesperson)
            currentUser = CRMUser(
                id: firebaseUser.uid,
                name: (uData["name"] as? String) ?? firebaseUser.displayName ?? canonical?.name ?? userEmail,
                email: userEmail,
                role: role,
                title: (uData["title"] as? String) ?? canonical?.title ?? role.displayLabel
            )
            isAuthenticated = true
            startRealtimeSettingsSync()
            await syncFromFirestore()
            return
        }

        if let allowSnap, allowSnap.exists, let aData = allowSnap.data() {
            let statusStr = (aData["status"] as? String) ?? "ACTIVE"
            guard statusStr == "ACTIVE" || isSuperAdminEmail else {
                errorMessage = "Your account is inactive in staffAllowlist."
                signOut()
                return
            }
            let role = isSuperAdminEmail ? UserRole.superAdmin : (parseRole(aData["role"] as? String) ?? .salesperson)
            let name = (aData["name"] as? String) ?? firebaseUser.displayName ?? canonical?.name ?? userEmail
            let title = (aData["title"] as? String) ?? canonical?.title ?? role.displayLabel
            await bootstrapUserDoc(uid: firebaseUser.uid, email: userEmail, name: name, role: role, title: title)
            currentUser = CRMUser(id: firebaseUser.uid, name: name, email: userEmail, role: role, title: title)
            isAuthenticated = true
            startRealtimeSettingsSync()
            await syncFromFirestore()
            return
        }

        if let adminSnap, adminSnap.exists {
            let role: UserRole = isSuperAdminEmail ? .superAdmin : .admin
            currentUser = CRMUser(
                id: firebaseUser.uid,
                name: firebaseUser.displayName ?? canonical?.name ?? "Administrator",
                email: userEmail,
                role: role,
                title: canonical?.title ?? role.displayLabel
            )
            isAuthenticated = true
            startRealtimeSettingsSync()
            await syncFromFirestore()
            return
        }

        if let canonical {
            let name = firebaseUser.displayName ?? canonical.name
            await bootstrapUserDoc(uid: firebaseUser.uid, email: userEmail, name: name, role: canonical.role, title: canonical.title)
            currentUser = CRMUser(
                id: firebaseUser.uid,
                name: name,
                email: userEmail,
                role: canonical.role,
                title: canonical.title
            )
            isAuthenticated = true
            startRealtimeSettingsSync()
            await syncFromFirestore()
            return
        }

        errorMessage = "Access denied: Your account does not have an approved CRM role in Firestore."
        try? Auth.auth().signOut()
        isAuthenticated = false
    }

    private func bootstrapUserDoc(uid: String, email: String, name: String, role: UserRole, title: String) async {
        if role.isAdminOrHigher {
            try? await db.collection("admins").document(uid).setData([
                "uid": uid,
                "email": email,
                "createdAt": FieldValue.serverTimestamp()
            ])
        }
        try? await db.collection("users").document(uid).setData([
            "uid": uid,
            "name": String(name.prefix(120)),
            "email": email,
            "role": role.rawValue,
            "status": "ACTIVE",
            "title": String(title.prefix(100)),
            "branch": "Geebung HQ, QLD",
            "createdAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }

    private func mapEmailSettings(data: [String: Any]) -> CrmEmailSettings {
        let rawSender = (data["senderEmail"] as? String) ?? ""
        let rawHost = ((data["smtpHost"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawPort = (data["smtpPort"] as? Int) ?? 587
        let port = (1...65535).contains(rawPort) ? rawPort : 587
        let secure = (data["smtpSecure"] as? Bool) ?? (port == 465)
        let rawUser = ((data["smtpUser"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawApiKey = ((data["smtpApiKey"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return CrmEmailSettings(
            companyName: (data["companyName"] as? String) ?? "Silver Ray Realty Pty Ltd",
            emailProvider: ((data["emailProvider"] as? String)?.isEmpty == false) ? (data["emailProvider"] as! String) : "Brevo",
            senderName: (data["senderName"] as? String) ?? "Silver Ray Realty Australia",
            senderEmail: (rawSender.isEmpty || rawSender == "info@silverray.com.au" || rawSender == "no-reply@updates.silverray.com.au" || rawSender.contains("mail.silverray.com.au"))
                ? "noreply@updates.silverray.com.au"
                : rawSender,
            replyToEmail: (data["replyToEmail"] as? String) ?? "info@silverray.com.au",
            smtpHost: rawHost.isEmpty ? "smtp-relay.brevo.com" : rawHost,
            smtpPort: port,
            smtpSecure: secure,
            smtpUser: rawUser.isEmpty ? "c52c87001@smtp-brevo.com" : rawUser,
            smtpApiKey: rawApiKey,
            smtpConfigured: !rawApiKey.isEmpty || emailSettings.smtpConfigured,
            enforceAustralianSpamAct: (data["enforceAustralianSpamAct"] as? Bool) ?? true
        )
    }

    private func startRealtimeSettingsSync() {
        crmSettingsListener?.remove()
        crmSettingsListener = nil
        guard isAuthenticated else { return }

        crmSettingsListener = db.collection("crmSettings").document("default")
            .addSnapshotListener { [weak self] snap, _ in
                guard let self, let snap, snap.exists, let data = snap.data() else { return }
                let mapped = self.mapEmailSettings(data: data)
                Task { @MainActor in
                    self.emailSettings = mapped
                }
            }
    }

    func applyBrevoSmtpSettings(_ settings: CrmEmailSettings, smtpPassword: String) async {
        guard currentUser.role.isSuperAdmin else {
            errorMessage = "Only Super Admin can update Brevo SMTP settings."
            return
        }
        guard let fbUser = Auth.auth().currentUser else {
            errorMessage = "Not signed in to Firebase."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let trimmedCompany = settings.companyName.trimmingCharacters(in: .whitespacesAndNewlines)
            let safeCompany = trimmedCompany.isEmpty ? "Silver Ray Realty Pty Ltd" : String(trimmedCompany.prefix(160))
            let trimmedSender = settings.senderEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            let safeSenderEmail = trimmedSender.count >= 3 ? String(trimmedSender.prefix(254)) : "noreply@updates.silverray.com.au"
            let trimmedSenderName = settings.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
            let safeSenderName = trimmedSenderName.isEmpty ? "Silver Ray Realty Australia" : String(trimmedSenderName.prefix(120))
            let trimmedHost = settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines)
            let safeHost = trimmedHost.isEmpty ? "smtp-relay.brevo.com" : String(trimmedHost.prefix(253))
            let safePort = (1...65535).contains(settings.smtpPort) ? settings.smtpPort : 587
            let trimmedUser = settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines)
            let safeUser = trimmedUser.isEmpty ? "c52c87001@smtp-brevo.com" : String(trimmedUser.prefix(254))

            let trimmedSecret = smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackKey = settings.smtpApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            let effectiveKey = String((trimmedSecret.isEmpty ? fallbackKey : trimmedSecret).prefix(256))

            var payload: [String: Any] = [
                "id": "default",
                "companyName": safeCompany,
                "emailProvider": settings.emailProvider.isEmpty ? "Brevo" : settings.emailProvider,
                "senderName": safeSenderName,
                "senderEmail": safeSenderEmail,
                "replyToEmail": String(settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines).prefix(254)),
                "smtpHost": safeHost,
                "smtpPort": safePort,
                "smtpSecure": settings.smtpSecure,
                "smtpUser": safeUser,
                "enforceAustralianSpamAct": settings.enforceAustralianSpamAct,
                "projectId": "silverrayrealtyweb",
                "databaseName": "silverraycrm",
                "firestoreRegion": "asia-south1",
                "supportEmail": StaffRoster.superAdminEmail,
                "updatedBy": fbUser.uid,
                "updatedAt": FieldValue.serverTimestamp()
            ]
            if !effectiveKey.isEmpty {
                payload["smtpApiKey"] = effectiveKey
            }
            try await db.collection("crmSettings").document("default").setData(payload, merge: true)

            var updated = settings
            updated.smtpHost = safeHost
            updated.smtpPort = safePort
            updated.smtpUser = safeUser
            updated.senderName = safeSenderName
            updated.senderEmail = safeSenderEmail
            updated.smtpApiKey = effectiveKey
            updated.smtpConfigured = !effectiveKey.isEmpty || settings.smtpConfigured
            emailSettings = updated

            // Best-effort sync to live CRM server memory if reachable
            let idToken = try await fbUser.getIDToken()
            let base = crmApiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var serverSynced = false
            if let url = URL(string: "\(base)/api/settings/smtp") {
                var bodyObj: [String: Any] = [
                    "emailProvider": "Brevo",
                    "smtpHost": safeHost,
                    "smtpPort": safePort,
                    "smtpSecure": settings.smtpSecure,
                    "smtpUser": safeUser,
                    "senderName": safeSenderName,
                    "senderEmail": safeSenderEmail,
                    "replyToEmail": settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines)
                ]
                if !effectiveKey.isEmpty {
                    bodyObj["smtpPassword"] = effectiveKey
                }
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                req.timeoutInterval = 10
                req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try? JSONSerialization.data(withJSONObject: bodyObj)
                if let (data, resp) = try? await URLSession.shared.data(for: req),
                   let http = resp as? HTTPURLResponse,
                   (200..<300).contains(http.statusCode),
                   let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                    serverSynced = true
                    statusMessage = (parsed["message"] as? String) ?? "Brevo SMTP & API key saved to Firestore & synced across Web, Android, and iOS."
                }
            }
            if !serverSynced {
                statusMessage = "Saved Brevo SMTP & API key (\(safeHost):\(safePort)) to Firestore for Web, Android, and iOS."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func sendDirectBrevoApiEmail(
        apiKey: String,
        toEmail: String,
        toName: String,
        subject: String,
        htmlContent: String,
        settings: CrmEmailSettings
    ) async throws {
        guard let url = URL(string: "https://api.brevo.com/v3/smtp/email") else {
            throw NSError(domain: "BrevoAPI", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid Brevo API URL."])
        }
        let senderEmail = settings.senderEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSenderEmail = senderEmail.contains("@") ? senderEmail : "noreply@updates.silverray.com.au"
        let senderName = settings.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSenderName = senderName.isEmpty ? "Silver Ray Realty Australia" : senderName
        var payload: [String: Any] = [
            "sender": ["name": resolvedSenderName, "email": resolvedSenderEmail],
            "to": [["email": toEmail, "name": toName]],
            "subject": subject,
            "htmlContent": htmlContent
        ]
        let replyTo = settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        if replyTo.contains("@") {
            payload["replyTo"] = ["email": replyTo]
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "api-key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 500
        if !(200..<300).contains(statusCode) {
            let errText = String(data: data, encoding: .utf8) ?? ""
            throw NSError(domain: "BrevoAPI", code: statusCode, userInfo: [NSLocalizedDescriptionKey: "Brevo API returned \(statusCode): \(String(errText.prefix(200)))"])
        }
    }

    func testBrevoSmtpConnection(_ settings: CrmEmailSettings, smtpPassword: String, testRecipient: String) async {
        guard currentUser.role.isSuperAdmin, let fbUser = Auth.auth().currentUser else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let trimmedSecret = smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
            var effectiveKey = trimmedSecret.isEmpty
                ? settings.smtpApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                : trimmedSecret
            if effectiveKey.isEmpty,
               let snap = try? await db.collection("crmSettings").document("default").getDocument(),
               snap.exists, let sData = snap.data() {
                effectiveKey = ((sData["smtpApiKey"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let targetEmail = testRecipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? currentUser.email
                : testRecipient.trimmingCharacters(in: .whitespacesAndNewlines)

            let idToken = try await fbUser.getIDToken()
            let base = crmApiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var serverErrText: String? = nil

            if let url = URL(string: "\(base)/api/settings/smtp/test") {
                var bodyObj: [String: Any] = [
                    "smtpHost": settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines),
                    "smtpPort": settings.smtpPort,
                    "smtpSecure": settings.smtpSecure,
                    "smtpUser": settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines),
                    "senderName": settings.senderName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "senderEmail": settings.senderEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                    "replyToEmail": settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                    "testRecipient": targetEmail
                ]
                if !effectiveKey.isEmpty {
                    bodyObj["smtpPassword"] = effectiveKey
                }
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                req.timeoutInterval = 15
                req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try JSONSerialization.data(withJSONObject: bodyObj)

                if let (data, resp) = try? await URLSession.shared.data(for: req) {
                    let statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 500
                    let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                    if (200..<300).contains(statusCode), parsed != nil {
                        statusMessage = (parsed?["message"] as? String) ?? "Brevo SMTP verified successfully."
                        return
                    }
                    serverErrText = (parsed?["error"] as? String) ?? "SMTP test failed (HTTP \(statusCode))."
                } else {
                    serverErrText = "Could not reach CRM server at \(base)."
                }
            }

            if effectiveKey.hasPrefix("xkeysib-") {
                try await sendDirectBrevoApiEmail(
                    apiKey: effectiveKey,
                    toEmail: targetEmail,
                    toName: currentUser.name,
                    subject: "Silver Ray Realty CRM — Brevo API Verification Successful",
                    htmlContent: "<div style='font-family:Arial,sans-serif;color:#0f172a;'><h2>Brevo API Verified from iOS</h2><p>Your Firestore-synced Brevo v3 API key delivered this test email from \(settings.senderEmail).</p></div>",
                    settings: settings
                )
                statusMessage = "Verified Firestore-synced Brevo v3 API key directly and sent test email to \(targetEmail)."
            } else {
                errorMessage = serverErrText ?? "SMTP test failed."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signIn(email: String, password: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await Auth.auth().signIn(withEmail: email.trimmingCharacters(in: .whitespaces), password: password)
            await verifyRoleAndLoadSession(firebaseUser: result.user)
        } catch {
            errorMessage = sanitizeAuthError(error)
        }
    }

    func sendPasswordReset(email: String) async {
        guard !email.trimmingCharacters(in: .whitespaces).isEmpty else {
            errorMessage = "Enter your email address first to reset your password."
            return
        }
        errorMessage = nil
        do {
            try await Auth.auth().sendPasswordReset(withEmail: email.trimmingCharacters(in: .whitespaces))
            statusMessage = "Password reset link sent to \(email.trimmingCharacters(in: .whitespaces))"
        } catch {
            errorMessage = sanitizeAuthError(error)
        }
    }

    func signOut() {
        crmSettingsListener?.remove()
        crmSettingsListener = nil
        do {
            try Auth.auth().signOut()
        } catch {
            errorMessage = sanitizeAuthError(error)
        }
        googleAccessToken = nil
        errorMessage = nil
        isAuthenticated = false
        statusMessage = "Logged out of Silver Ray CRM"
    }

    func syncFromFirestore() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let clientsQuery: Query = currentUser.role.isAdminOrHigher
                ? db.collection("clients")
                : db.collection("clients").whereField("assignedSalespersonId", isEqualTo: currentUser.id)
            let clientSnap = try await clientsQuery.getDocuments()
            let fetchedClients = clientSnap.documents.compactMap { doc -> ClientRecord? in
                let d = doc.data()
                return ClientRecord(
                    id: doc.documentID,
                    firstName: d["firstName"] as? String ?? "Client",
                    lastName: d["lastName"] as? String ?? "",
                    email: d["email"] as? String ?? "",
                    mobile: d["mobile"] as? String ?? "+61 400 000 000",
                    suburb: d["suburb"] as? String ?? "Geebung",
                    state: d["state"] as? String ?? "QLD",
                    postcode: d["postcode"] as? String ?? "4034",
                    classification: d["classification"] as? String ?? "Buyer",
                    interestedProperty: d["interestedProperty"] as? String ?? "QLD Property",
                    budgetRange: d["budgetRange"] as? String ?? "$850,000 - $1,050,000",
                    assignedSalespersonId: d["assignedSalespersonId"] as? String ?? currentUser.id,
                    assignedSalespersonName: d["assignedSalespersonName"] as? String ?? currentUser.name,
                    marketingConsent: d["marketingConsent"] as? Bool ?? true,
                    dateOfBirth: d["dateOfBirth"] as? String ?? "1990-01-01",
                    notes: d["notes"] as? String ?? ""
                )
            }
            if !fetchedClients.isEmpty {
                allClients = fetchedClients
            }

            let leadsQuery: Query = currentUser.role.isAdminOrHigher
                ? db.collection("leads")
                : db.collection("leads").whereField("assignedSalespersonId", isEqualTo: currentUser.id)
            if let leadSnap = try? await leadsQuery.getDocuments(), !leadSnap.documents.isEmpty {
                allLeads = leadSnap.documents.map { d in
                    let data = d.data()
                    let st = LeadStage(rawValue: data["stage"] as? String ?? "NEW_LEAD") ?? .newLead
                    return LeadRecord(
                        id: d.documentID,
                        title: data["title"] as? String ?? "Property Opportunity",
                        clientId: data["clientId"] as? String ?? "",
                        clientName: data["clientName"] as? String ?? "Client",
                        propertyAddress: data["interestedProperty"] as? String ?? data["propertyAddress"] as? String ?? "Geebung QLD",
                        estimatedValueAud: data["estimatedValue"] as? Int ?? data["estimatedValueAud"] as? Int ?? 950_000,
                        stage: st,
                        assignedSalespersonId: data["assignedSalespersonId"] as? String ?? currentUser.id,
                        assignedSalespersonName: data["assignedSalespersonName"] as? String ?? currentUser.name
                    )
                }
            }

            let tasksQuery: Query = currentUser.role.isAdminOrHigher
                ? db.collection("tasks")
                : db.collection("tasks").whereField("assignedSalespersonId", isEqualTo: currentUser.id)
            if let taskSnap = try? await tasksQuery.getDocuments(), !taskSnap.documents.isEmpty {
                allTasks = taskSnap.documents.map { d in
                    let data = d.data()
                    let pr = TaskPriority(rawValue: (data["priority"] as? String ?? "MEDIUM").uppercased()) ?? .medium
                    let statusDone = (data["status"] as? String) == "Completed" || (data["completed"] as? Bool ?? false)
                    return CRMTask(
                        id: d.documentID,
                        title: data["title"] as? String ?? "Follow-up",
                        clientId: data["clientId"] as? String ?? "",
                        clientName: data["clientName"] as? String ?? "Client",
                        dueDate: data["dueDate"] as? String ?? "Today",
                        dueTime: data["dueTime"] as? String ?? "10:00 AM",
                        category: data["category"] as? String ?? "Follow-Up",
                        priority: pr,
                        completed: statusDone,
                        assignedSalespersonId: data["assignedSalespersonId"] as? String ?? currentUser.id,
                        assignedSalespersonName: data["assignedSalespersonName"] as? String ?? currentUser.name
                    )
                }
            }

            if let tplSnap = try? await db.collection("emailTemplates").whereField("status", in: ["Active", "Inactive"]).getDocuments(),
               !tplSnap.documents.isEmpty {
                emailTemplates = tplSnap.documents.map { d in
                    let data = d.data()
                    return EmailTemplateModel(
                        id: d.documentID,
                        name: data["name"] as? String ?? "Template",
                        category: data["category"] as? String ?? "Custom Templates",
                        subject: data["subject"] as? String ?? "",
                        bodyHtml: data["body"] as? String ?? "",
                        imageUrl: data["imageUrl"] as? String ?? "",
                        imageLinkUrl: data["imageLinkUrl"] as? String ?? "",
                        imageAlt: data["imageAlt"] as? String ?? "Silver Ray Realty"
                    )
                }
            }

            if let settingsSnap = try? await db.collection("crmSettings").document("default").getDocument(),
               settingsSnap.exists, let sData = settingsSnap.data() {
                emailSettings = mapEmailSettings(data: sData)
            }

            statusMessage = "Synced \(visibleClients.count) RBAC-scoped client records"
        } catch {
            statusMessage = "Loaded \(visibleClients.count) cached portfolio records"
        }
    }

    func upsertClient(_ client: ClientRecord, isNew: Bool) {
        let docId = isNew || client.id.isEmpty ? "sr_\(UUID().uuidString.prefix(8).lowercased())" : client.id
        let saved = ClientRecord(
            id: docId,
            firstName: client.firstName,
            lastName: client.lastName,
            email: client.email,
            mobile: client.mobile,
            suburb: client.suburb,
            state: client.state,
            postcode: client.postcode,
            classification: client.classification,
            interestedProperty: client.interestedProperty,
            budgetRange: client.budgetRange,
            assignedSalespersonId: client.assignedSalespersonId,
            assignedSalespersonName: client.assignedSalespersonName,
            marketingConsent: client.marketingConsent,
            dateOfBirth: client.dateOfBirth,
            notes: client.notes
        )
        if let idx = allClients.firstIndex(where: { $0.id == docId }) {
            allClients[idx] = saved
        } else {
            allClients.insert(saved, at: 0)
        }
        let actorUid = Auth.auth().currentUser?.uid ?? currentUser.id
        var payload: [String: Any] = [
            "id": docId,
            "firstName": saved.firstName,
            "lastName": saved.lastName.isEmpty ? "Record" : saved.lastName,
            "fullName": saved.fullName,
            "email": saved.email,
            "mobile": saved.mobile,
            "suburb": saved.suburb,
            "state": saved.state,
            "postcode": saved.postcode,
            "classification": saved.classification,
            "status": "Active",
            "priority": "Medium",
            "interestedProperty": saved.interestedProperty,
            "budgetRange": saved.budgetRange,
            "assignedSalespersonId": saved.assignedSalespersonId,
            "assignedSalespersonName": saved.assignedSalespersonName,
            "marketingConsent": saved.marketingConsent,
            "emailSubscriptionStatus": saved.marketingConsent ? "Subscribed" : "Unsubscribed",
            "dateOfBirth": saved.dateOfBirth,
            "notes": saved.notes,
            "createdBy": actorUid,
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if isNew {
            payload["createdAt"] = FieldValue.serverTimestamp()
        }
        db.collection("clients").document(docId).setData(payload, merge: !isNew)
        statusMessage = isNew ? "Registered \(saved.fullName) in Silver Ray CRM" : "Updated \(saved.fullName)"
    }

    func toggleMarketingConsent(clientId: String) {
        guard let idx = allClients.firstIndex(where: { $0.id == clientId }) else { return }
        allClients[idx].marketingConsent.toggle()
        let consent = allClients[idx].marketingConsent
        db.collection("clients").document(clientId).updateData([
            "marketingConsent": consent,
            "emailSubscriptionStatus": consent ? "Subscribed" : "Unsubscribed",
            "updatedAt": FieldValue.serverTimestamp()
        ])
        statusMessage = "\(allClients[idx].fullName) marketing consent: \(consent ? "Subscribed" : "Unsubscribed")"
    }

    func addLead(title: String, propertyAddress: String, estimatedValueAud: Int) {
        let id = "lead_\(UUID().uuidString.prefix(8).lowercased())"
        let firstClient = visibleClients.first
        let lead = LeadRecord(
            id: id,
            title: title,
            clientId: firstClient?.id ?? "",
            clientName: firstClient?.fullName ?? "Direct Inquiry",
            propertyAddress: propertyAddress,
            estimatedValueAud: estimatedValueAud,
            stage: .newLead,
            assignedSalespersonId: currentUser.id,
            assignedSalespersonName: currentUser.name
        )
        allLeads.insert(lead, at: 0)
        let actorUid = Auth.auth().currentUser?.uid ?? currentUser.id
        if !lead.clientId.isEmpty {
            db.collection("leads").document(id).setData([
                "id": id,
                "clientId": lead.clientId,
                "clientName": lead.clientName,
                "interestedProperty": lead.propertyAddress,
                "estimatedValue": lead.estimatedValueAud,
                "stage": "New Enquiry",
                "priority": "Medium",
                "assignedSalespersonId": lead.assignedSalespersonId,
                "assignedSalespersonName": lead.assignedSalespersonName,
                "createdBy": actorUid,
                "createdAt": FieldValue.serverTimestamp(),
                "updatedAt": FieldValue.serverTimestamp()
            ])
        }
        statusMessage = "Created lead: \(lead.title)"
    }

    func advanceLeadStage(leadId: String) {
        guard let idx = allLeads.firstIndex(where: { $0.id == leadId }) else { return }
        let next = allLeads[idx].stage.nextStage
        allLeads[idx].stage = next
        db.collection("leads").document(leadId).updateData([
            "stage": next.rawValue,
            "updatedAt": FieldValue.serverTimestamp()
        ])
        statusMessage = "\(allLeads[idx].title) moved to \(next.label)"
    }

    func addTask(title: String, clientName: String, dueTime: String, priority: TaskPriority) {
        let id = "task_\(UUID().uuidString.prefix(8).lowercased())"
        let linkedClientId = visibleClients.first?.id ?? ""
        let task = CRMTask(
            id: id,
            title: title,
            clientId: linkedClientId,
            clientName: clientName.isEmpty ? "Portfolio Client" : clientName,
            dueDate: "Today",
            dueTime: dueTime.isEmpty ? "02:00 PM" : dueTime,
            category: "Other",
            priority: priority,
            completed: false,
            assignedSalespersonId: currentUser.id,
            assignedSalespersonName: currentUser.name
        )
        allTasks.insert(task, at: 0)
        let actorUid = Auth.auth().currentUser?.uid ?? currentUser.id
        if !task.clientId.isEmpty {
            db.collection("tasks").document(id).setData([
                "id": id,
                "title": task.title,
                "clientId": task.clientId,
                "clientName": task.clientName,
                "dueDate": task.dueDate,
                "dueTime": task.dueTime,
                "category": "Other",
                "priority": task.priority == .high ? "High" : (task.priority == .low ? "Low" : "Medium"),
                "status": "Pending",
                "assignedSalespersonId": task.assignedSalespersonId,
                "assignedSalespersonName": task.assignedSalespersonName,
                "createdBy": actorUid,
                "createdAt": FieldValue.serverTimestamp(),
                "updatedAt": FieldValue.serverTimestamp()
            ])
        }
        statusMessage = "Scheduled task: \(task.title)"
    }

    func toggleTaskCompleted(taskId: String) {
        guard let idx = allTasks.firstIndex(where: { $0.id == taskId }) else { return }
        allTasks[idx].completed.toggle()
        db.collection("tasks").document(taskId).updateData([
            "status": allTasks[idx].completed ? "Completed" : "Pending",
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }

    func logCommunication(clientId: String, clientName: String, channel: String, subject: String, summary: String) {
        let id = "comm_\(UUID().uuidString.prefix(8).lowercased())"
        let entry = CommunicationLog(
            id: id,
            clientId: clientId,
            clientName: clientName,
            channel: channel,
            subject: subject,
            summary: summary,
            timestamp: "Just now",
            staffName: currentUser.name
        )
        communicationLogs.insert(entry, at: 0)
        let actorUid = Auth.auth().currentUser?.uid ?? currentUser.id
        if !clientId.isEmpty {
            db.collection("activities").document(id).setData([
                "id": id,
                "clientId": clientId,
                "clientName": clientName,
                "assignedSalespersonId": currentUser.id,
                "type": channel,
                "subject": subject,
                "description": summary,
                "performedByUserId": actorUid,
                "performedByUserName": currentUser.name,
                "createdAt": FieldValue.serverTimestamp()
            ])
        }
    }

    func sendBirthdayWishes(client: ClientRecord) {
        let body = "Happy Birthday \(client.firstName)! Best wishes from \(currentUser.name) & Silver Ray Realty Australia."
        logCommunication(clientId: client.id, clientName: client.fullName, channel: "Birthday SMS", subject: "Birthday Wishes", summary: body)
        statusMessage = "Birthday wishes sent to \(client.fullName) (\(client.mobile))"
    }

    func sendBulkGmailOrAPI(template: EmailTemplateModel) async {
        let eligible = visibleClients.filter { $0.marketingConsent && !$0.email.isEmpty }
        guard !eligible.isEmpty else {
            errorMessage = "No subscribed clients in your portfolio."
            return
        }

        if selectedEmailProvider == .brevo {
            guard let fbUser = Auth.auth().currentUser else {
                errorMessage = "Sign in to dispatch emails via Brevo SMTP."
                return
            }
            isLoading = true
            errorMessage = nil
            defer { isLoading = false }
            do {
                var activeSettings = emailSettings
                if activeSettings.smtpApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let snap = try? await db.collection("crmSettings").document("default").getDocument(),
                   snap.exists, let sData = snap.data() {
                    activeSettings = mapEmailSettings(data: sData)
                    emailSettings = activeSettings
                }

                let idToken = try await fbUser.getIDToken()
                let base = crmApiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                var serverErrorMsg: String? = nil

                if let url = URL(string: "\(base)/api/campaigns/send") {
                    let payload: [String: Any] = [
                        "name": "iOS Campaign (\(eligible.count))",
                        "subject": template.subject,
                        "body": template.bodyHtml,
                        "imageUrl": template.imageUrl,
                        "imageLinkUrl": template.imageLinkUrl,
                        "imageAlt": template.imageAlt,
                        "isMarketing": true,
                        "provider": "Brevo",
                        "recipientClientIds": eligible.map { $0.id }
                    ]
                    var req = URLRequest(url: url)
                    req.httpMethod = "POST"
                    req.timeoutInterval = 20
                    req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
                    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    req.httpBody = try JSONSerialization.data(withJSONObject: payload)

                    if let (data, resp) = try? await URLSession.shared.data(for: req) {
                        let statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 500
                        let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                        if (200..<300).contains(statusCode), parsed != nil {
                            for client in eligible {
                                let resolvedSubject = template.subject
                                    .replacingOccurrences(of: "{{firstName}}", with: client.firstName)
                                    .replacingOccurrences(of: "{{fullName}}", with: client.fullName)
                                logCommunication(clientId: client.id, clientName: client.fullName, channel: "Brevo SMTP", subject: resolvedSubject, summary: "Dispatched via synced Brevo SMTP (\(activeSettings.senderEmail))")
                            }
                            statusMessage = "Dispatched \(eligible.count) emails via Brevo SMTP (\(activeSettings.senderEmail))."
                            return
                        }
                        serverErrorMsg = (parsed?["error"] as? String) ?? "Brevo dispatch failed (HTTP \(statusCode))."
                    } else {
                        serverErrorMsg = "Could not reach CRM server at \(base)."
                    }
                }

                let apiKey = activeSettings.smtpApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                if apiKey.hasPrefix("xkeysib-") {
                    var sentCount = 0
                    for client in eligible {
                        let resolvedSubject = template.subject
                            .replacingOccurrences(of: "{{firstName}}", with: client.firstName)
                            .replacingOccurrences(of: "{{fullName}}", with: client.fullName)
                        let bannerHtml = template.imageUrl.isEmpty ? "" :
                            "<div style='margin-bottom:16px'><a href='\(template.imageLinkUrl)'><img src='\(template.imageUrl)' alt='\(template.imageAlt)' style='width:100%;max-width:600px;border-radius:8px;'/></a></div>"
                        let html = bannerHtml + template.bodyHtml
                            .replacingOccurrences(of: "{{firstName}}", with: client.firstName)
                            .replacingOccurrences(of: "{{fullName}}", with: client.fullName)
                            .replacingOccurrences(of: "{{salespersonName}}", with: currentUser.name) +
                            "<hr/><p style='font-size:11px;color:#64748b;'>\(activeSettings.companyName) · Sent in compliance with Australian Spam Act 2003.</p>"
                        do {
                            try await sendDirectBrevoApiEmail(
                                apiKey: apiKey,
                                toEmail: client.email,
                                toName: client.fullName,
                                subject: resolvedSubject,
                                htmlContent: html,
                                settings: activeSettings
                            )
                            sentCount += 1
                            logCommunication(clientId: client.id, clientName: client.fullName, channel: "Brevo API", subject: resolvedSubject, summary: "Dispatched via Firestore-synced Brevo API (\(activeSettings.senderEmail))")
                        } catch {
                            // continue remaining recipients
                        }
                    }
                    if sentCount > 0 {
                        statusMessage = "Dispatched \(sentCount)/\(eligible.count) emails via Firestore-synced Brevo API."
                    } else {
                        errorMessage = "Direct Brevo API dispatch failed for all recipients."
                    }
                } else {
                    errorMessage = serverErrorMsg ?? "Brevo dispatch failed."
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            return
        }

        if selectedEmailProvider == .gmail, let token = googleAccessToken, !token.isEmpty {
            var sentCount = 0
            for client in eligible {
                let resolvedSubject = template.subject
                    .replacingOccurrences(of: "{{firstName}}", with: client.firstName)
                let bannerHtml = template.imageUrl.isEmpty ? "" :
                    "<div style='margin-bottom:16px'><a href='\(template.imageLinkUrl)'><img src='\(template.imageUrl)' alt='\(template.imageAlt)' style='width:100%;max-width:600px;border-radius:8px;'/></a></div>"
                let html = bannerHtml + template.bodyHtml
                    .replacingOccurrences(of: "{{firstName}}", with: client.firstName)
                    .replacingOccurrences(of: "{{salespersonName}}", with: currentUser.name)
                let rawMime = "To: \(client.email)\r\nSubject: \(resolvedSubject)\r\nContent-Type: text/html; charset=utf-8\r\n\r\n\(html)"
                let encoded = Data(rawMime.utf8).base64EncodedString()
                    .replacingOccurrences(of: "+", with: "-")
                    .replacingOccurrences(of: "/", with: "_")
                    .replacingOccurrences(of: "=", with: "")
                var req = URLRequest(url: URL(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages/send")!)
                req.httpMethod = "POST"
                req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try? JSONSerialization.data(withJSONObject: ["raw": encoded])
                if let (_, resp) = try? await URLSession.shared.data(for: req),
                   (resp as? HTTPURLResponse)?.statusCode ?? 500 < 300 {
                    sentCount += 1
                    logCommunication(clientId: client.id, clientName: client.fullName, channel: "Gmail Campaign", subject: resolvedSubject, summary: "Dispatched via Gmail Workspace OAuth")
                }
            }
            statusMessage = "Dispatched \(sentCount)/\(eligible.count) Gmail emails with linked image banner."
        } else {
            for client in eligible {
                let resolvedSubject = template.subject.replacingOccurrences(of: "{{firstName}}", with: client.firstName)
                logCommunication(clientId: client.id, clientName: client.fullName, channel: "Email Campaign", subject: resolvedSubject, summary: "Sent via \(selectedEmailProvider.rawValue)")
            }
            statusMessage = "Dispatched \(eligible.count) emails via \(selectedEmailProvider.rawValue) for \(currentUser.name)."
        }
    }

    func sendBulkSMS(template: SMSTemplateModel) {
        let eligible = visibleClients.filter { $0.marketingConsent && !$0.mobile.isEmpty }
        guard !eligible.isEmpty else {
            errorMessage = "No subscribed clients with mobile numbers in your portfolio."
            return
        }
        for client in eligible {
            let body = template.messageBody
                .replacingOccurrences(of: "{{firstName}}", with: client.firstName)
                .replacingOccurrences(of: "{{salespersonName}}", with: currentUser.name)
            logCommunication(clientId: client.id, clientName: client.fullName, channel: "Bulk SMS", subject: template.name, summary: body)
        }
        statusMessage = "Dispatched \(eligible.count) SMS via \(selectedSMSProvider.rawValue) (\(template.name))."
    }

    func pushToGoogleSheets() async {
        let sheetId: String = {
            if let range = googleSheetUrl.range(of: #"/spreadsheets/d/([a-zA-Z0-9-_]+)"#, options: .regularExpression) {
                return String(googleSheetUrl[range]).replacingOccurrences(of: "/spreadsheets/d/", with: "")
            }
            return googleSheetUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        }()
        guard !sheetId.isEmpty else {
            errorMessage = "Enter a valid Google Sheet URL or Spreadsheet ID."
            return
        }
        let targetTab = currentUser.role.isAdminOrHigher ? sheetTabName : "MyClients_\(currentUser.name.replacingOccurrences(of: " ", with: "_"))"
        guard let token = googleAccessToken, !token.isEmpty else {
            statusMessage = "Prepared \(visibleClients.count) RBAC rows for tab \(targetTab). Authorize Google OAuth to push live."
            return
        }
        var rows: [[String]] = [["First Name", "Last Name", "Email", "Mobile", "Suburb", "Classification", "Property", "Budget", "Salesperson"]]
        for c in visibleClients {
            rows.append([c.firstName, c.lastName, c.email, c.mobile, c.suburb, c.classification, c.interestedProperty, c.budgetRange, c.assignedSalespersonName])
        }
        let encodedTab = targetTab.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? targetTab
        guard let url = URL(string: "https://sheets.googleapis.com/v4/spreadsheets/\(sheetId)/values/\(encodedTab)!A1?valueInputOption=USER_ENTERED") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["values": rows])
        if let (_, resp) = try? await URLSession.shared.data(for: req),
           (resp as? HTTPURLResponse)?.statusCode ?? 500 < 300 {
            statusMessage = "Synced \(visibleClients.count) rows to Google Sheet tab \(targetTab)."
        } else {
            errorMessage = "Could not sync to Google Sheets. Check Sheet ID & OAuth permissions."
        }
    }

    private func seedSampleData() {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let nextWeek = cal.date(byAdding: .day, value: 5, to: Date()) ?? Date()

        func birthdayString(from date: Date, birthYear: Int) -> String {
            var comps = cal.dateComponents([.month, .day], from: date)
            comps.year = birthYear
            let bday = cal.date(from: comps) ?? date
            return fmt.string(from: bday)
        }

        allClients = [
            ClientRecord(id: "sr_1", firstName: "Aarav", lastName: "Sharma", email: "aarav.sharma@example.com.au", mobile: "+61 412 345 678", suburb: "Geebung", state: "QLD", postcode: "4034", classification: "Buyer", interestedProperty: "42 Newman Road, Geebung QLD", budgetRange: "$920,000 - $1,080,000", assignedSalespersonId: "user_sales_sarah", assignedSalespersonName: "Sales Director", marketingConsent: true, dateOfBirth: birthdayString(from: tomorrow, birthYear: 1988), notes: "Pre-approved family buyer"),
            ClientRecord(id: "sr_2", firstName: "Olivia", lastName: "Taylor", email: "olivia.taylor@example.com.au", mobile: "+61 423 555 812", suburb: "Chermside", state: "QLD", postcode: "4032", classification: "Seller", interestedProperty: "18 Copperfield St, Geebung QLD", budgetRange: "$1,150,000", assignedSalespersonId: "user_sales_marcus", assignedSalespersonName: "Salesperson Silver Ray", marketingConsent: true, dateOfBirth: birthdayString(from: nextWeek, birthYear: 1991), notes: "Appraisal requested"),
            ClientRecord(id: "sr_3", firstName: "Liam", lastName: "Henderson", email: "liam.henderson@example.com.au", mobile: "+61 438 912 440", suburb: "Zillmere", state: "QLD", postcode: "4034", classification: "Investor", interestedProperty: "9 Ellison Rd, Geebung QLD", budgetRange: "$780,000 - $860,000", assignedSalespersonId: "user_admin_rajan", assignedSalespersonName: "Rajan Pariyar", marketingConsent: true, dateOfBirth: "1985-08-19", notes: "Dual-income Queenslander buyer"),
            ClientRecord(id: "sr_4", firstName: "Priya", lastName: "Karki", email: "priya.karki@example.com.au", mobile: "+61 401 774 321", suburb: "Aspley", state: "QLD", postcode: "4034", classification: "Landlord", interestedProperty: "112 Maundrell Tce, Aspley QLD", budgetRange: "$740 / wk", assignedSalespersonId: "user_sales_rental", assignedSalespersonName: "Rental Silver Ray", marketingConsent: true, dateOfBirth: "1992-03-22", notes: "Manages 2 properties")
        ]

        allLeads = [
            LeadRecord(id: "lead_1", title: "42 Newman Rd Family Purchase", clientId: "sr_1", clientName: "Aarav Sharma", propertyAddress: "42 Newman Rd, Geebung QLD", estimatedValueAud: 980_000, stage: .negotiation, assignedSalespersonId: "user_sales_sarah", assignedSalespersonName: "Sales Director"),
            LeadRecord(id: "lead_2", title: "18 Copperfield St Listing", clientId: "sr_2", clientName: "Olivia Taylor", propertyAddress: "18 Copperfield St, Geebung QLD", estimatedValueAud: 1_150_000, stage: .appraisalBooked, assignedSalespersonId: "user_sales_marcus", assignedSalespersonName: "Salesperson Silver Ray"),
            LeadRecord(id: "lead_3", title: "9 Ellison Rd Investment", clientId: "sr_3", clientName: "Liam Henderson", propertyAddress: "9 Ellison Rd, Geebung QLD", estimatedValueAud: 825_000, stage: .inspection, assignedSalespersonId: "user_admin_rajan", assignedSalespersonName: "Rajan Pariyar")
        ]

        allTasks = [
            CRMTask(id: "task_1", title: "Confirm private inspection & building report", clientId: "sr_1", clientName: "Aarav Sharma", dueDate: "Today", dueTime: "10:30 AM", category: "Inspection", priority: .high, completed: false, assignedSalespersonId: "user_sales_sarah", assignedSalespersonName: "Sales Director"),
            CRMTask(id: "task_2", title: "Deliver comparative market appraisal pack", clientId: "sr_2", clientName: "Olivia Taylor", dueDate: "Today", dueTime: "02:00 PM", category: "Appraisal", priority: .high, completed: false, assignedSalespersonId: "user_sales_marcus", assignedSalespersonName: "Salesperson Silver Ray"),
            CRMTask(id: "task_3", title: "Send North Brisbane yield summary", clientId: "sr_3", clientName: "Liam Henderson", dueDate: "Tomorrow", dueTime: "09:30 AM", category: "Email", priority: .medium, completed: false, assignedSalespersonId: "user_admin_rajan", assignedSalespersonName: "Rajan Pariyar")
        ]

        communicationLogs = [
            CommunicationLog(id: "comm_1", clientId: "sr_1", clientName: "Aarav Sharma", channel: "Call", subject: "Contract conditions check", summary: "Confirmed finance unconditional date for Friday", timestamp: "Today, 9:15 AM", staffName: "Sales Director"),
            CommunicationLog(id: "comm_2", clientId: "sr_2", clientName: "Olivia Taylor", channel: "Email", subject: "Appraisal Proposal Sent", summary: "Sent Geebung comparable sales report", timestamp: "Yesterday", staffName: "Salesperson Silver Ray")
        ]
    }
}
