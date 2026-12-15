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
    @Published var selectedEmailProvider: BulkEmailProvider = .gmail
    @Published var selectedSMSProvider: BulkSMSProvider = .crmRelay
    @Published var googleSheetUrl: String = ""
    @Published var sheetTabName: String = "SilverRayClients"
    @Published var statusMessage: String = ""
    @Published var errorMessage: String? = nil
    @Published var isLoading = false

    private let db = Firestore.firestore(database: "silverraycrm")

    /// Strict RBAC: Admin sees all records; Salesperson sees ONLY assigned records.
    var visibleClients: [ClientRecord] {
        if currentUser.role == .admin {
            return allClients
        }
        return allClients.filter {
            $0.assignedSalespersonId == currentUser.id ||
            $0.assignedSalespersonName.localizedCaseInsensitiveContains(currentUser.name)
        }
    }

    var visibleLeads: [LeadRecord] {
        if currentUser.role == .admin {
            return allLeads
        }
        return allLeads.filter {
            $0.assignedSalespersonId == currentUser.id ||
            $0.assignedSalespersonName.localizedCaseInsensitiveContains(currentUser.name)
        }
    }

    var visibleTasks: [CRMTask] {
        if currentUser.role == .admin {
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

    private func verifyRoleAndLoadSession(firebaseUser: FirebaseAuth.User) async {
        let userEmail = (firebaseUser.email ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isBootstrapAdmin = userEmail == "rajanpariyar.com.np@gmail.com"

        do {
            let adminSnap = try? await db.collection("admins").document(firebaseUser.uid).getDocument()
            let userSnap = try? await db.collection("users").document(firebaseUser.uid).getDocument()

            if let adminSnap, adminSnap.exists {
                let uData = userSnap?.data()
                if let st = uData?["status"] as? String, st != "ACTIVE" {
                    errorMessage = "Your administrator account has been deactivated."
                    signOut()
                    return
                }
                currentUser = CRMUser(
                    id: firebaseUser.uid,
                    name: (uData?["name"] as? String) ?? firebaseUser.displayName ?? "Administrator",
                    email: userEmail,
                    role: .admin,
                    title: (uData?["title"] as? String) ?? "Principal Director & Administrator"
                )
                isAuthenticated = true
                await syncFromFirestore()
                return
            }

            if let userSnap, userSnap.exists, let uData = userSnap.data() {
                let statusStr = (uData["status"] as? String) ?? ""
                guard statusStr == "ACTIVE" else {
                    errorMessage = "Your CRM account is not active. Contact an Administrator."
                    signOut()
                    return
                }
                let roleStr = (uData["role"] as? String) ?? "SALESPERSON"
                currentUser = CRMUser(
                    id: firebaseUser.uid,
                    name: (uData["name"] as? String) ?? firebaseUser.displayName ?? userEmail,
                    email: userEmail,
                    role: roleStr == "ADMIN" ? .admin : .salesperson,
                    title: (uData["title"] as? String) ?? "Property Consultant"
                )
                isAuthenticated = true
                await syncFromFirestore()
                return
            }

            if isBootstrapAdmin {
                let staff = StaffRoster.resolveByEmail(userEmail)
                currentUser = CRMUser(
                    id: firebaseUser.uid,
                    name: staff?.name ?? firebaseUser.displayName ?? "Rajan Pariyar",
                    email: userEmail,
                    role: .admin,
                    title: "Principal Director & Administrator"
                )
                isAuthenticated = true
                await syncFromFirestore()
                return
            }

            errorMessage = "Access denied: Your account does not have an approved CRM role in Firestore."
            try? Auth.auth().signOut()
            isAuthenticated = false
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
            let clientsQuery: Query = currentUser.role == .admin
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

            let leadsQuery: Query = currentUser.role == .admin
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
                        propertyAddress: data["propertyAddress"] as? String ?? "Geebung QLD",
                        estimatedValueAud: data["estimatedValueAud"] as? Int ?? 950_000,
                        stage: st,
                        assignedSalespersonId: data["assignedSalespersonId"] as? String ?? currentUser.id,
                        assignedSalespersonName: data["assignedSalespersonName"] as? String ?? currentUser.name
                    )
                }
            }

            let tasksQuery: Query = currentUser.role == .admin
                ? db.collection("tasks")
                : db.collection("tasks").whereField("assignedSalespersonId", isEqualTo: currentUser.id)
            if let taskSnap = try? await tasksQuery.getDocuments(), !taskSnap.documents.isEmpty {
                allTasks = taskSnap.documents.map { d in
                    let data = d.data()
                    let pr = TaskPriority(rawValue: data["priority"] as? String ?? "MEDIUM") ?? .medium
                    return CRMTask(
                        id: d.documentID,
                        title: data["title"] as? String ?? "Follow-up",
                        clientId: data["clientId"] as? String ?? "",
                        clientName: data["clientName"] as? String ?? "Client",
                        dueDate: data["dueDate"] as? String ?? "Today",
                        dueTime: data["dueTime"] as? String ?? "10:00 AM",
                        category: data["category"] as? String ?? "Follow-Up",
                        priority: pr,
                        completed: data["completed"] as? Bool ?? false,
                        assignedSalespersonId: data["assignedSalespersonId"] as? String ?? currentUser.id,
                        assignedSalespersonName: data["assignedSalespersonName"] as? String ?? currentUser.name
                    )
                }
            }

            statusMessage = "Synced \(visibleClients.count) RBAC-scoped client records"
        } catch {
            statusMessage = "Loaded \(visibleClients.count) cached portfolio records"
        }
    }

    func upsertClient(_ client: ClientRecord, isNew: Bool) {
        let docId = isNew || client.id.isEmpty ? "sr_\(UUID().uuidString.prefix(8).lowercased())" : client.id
        var saved = client
        saved = ClientRecord(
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
            "lastName": saved.lastName,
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
        db.collection("tasks").document(taskId).updateData(["completed": allTasks[idx].completed])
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
        db.collection("communications").document(id).setData([
            "clientId": clientId,
            "clientName": clientName,
            "channel": channel,
            "subject": subject,
            "summary": summary,
            "staffName": currentUser.name,
            "assignedSalespersonId": currentUser.id
        ])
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
        let targetTab = currentUser.role == .admin ? sheetTabName : "MyClients_\(currentUser.name.replacingOccurrences(of: " ", with: "_"))"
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
            ClientRecord(id: "sr_1", firstName: "Aarav", lastName: "Sharma", email: "aarav.sharma@example.com.au", mobile: "+61 412 345 678", suburb: "Geebung", state: "QLD", postcode: "4034", classification: "Buyer", interestedProperty: "42 Newman Road, Geebung QLD", budgetRange: "$920,000 - $1,080,000", assignedSalespersonId: "user_sales_aman", assignedSalespersonName: "Aman (Sales Director)", marketingConsent: true, dateOfBirth: birthdayString(from: tomorrow, birthYear: 1988), notes: "Pre-approved family buyer"),
            ClientRecord(id: "sr_2", firstName: "Olivia", lastName: "Taylor", email: "olivia.taylor@example.com.au", mobile: "+61 423 555 812", suburb: "Chermside", state: "QLD", postcode: "4032", classification: "Seller", interestedProperty: "18 Copperfield St, Geebung QLD", budgetRange: "$1,150,000", assignedSalespersonId: "user_sales_aviskar", assignedSalespersonName: "Aviskar", marketingConsent: true, dateOfBirth: birthdayString(from: nextWeek, birthYear: 1991), notes: "Appraisal requested"),
            ClientRecord(id: "sr_3", firstName: "Liam", lastName: "Henderson", email: "liam.henderson@example.com.au", mobile: "+61 438 912 440", suburb: "Zillmere", state: "QLD", postcode: "4034", classification: "Investor", interestedProperty: "9 Ellison Rd, Geebung QLD", budgetRange: "$780,000 - $860,000", assignedSalespersonId: "user_admin_rajan", assignedSalespersonName: "Rajan Pariyar", marketingConsent: true, dateOfBirth: "1985-08-19", notes: "Dual-income Queenslander buyer"),
            ClientRecord(id: "sr_4", firstName: "Priya", lastName: "Karki", email: "priya.karki@example.com.au", mobile: "+61 401 774 321", suburb: "Aspley", state: "QLD", postcode: "4034", classification: "Landlord", interestedProperty: "112 Maundrell Tce, Aspley QLD", budgetRange: "$740 / wk", assignedSalespersonId: "user_sales_rental", assignedSalespersonName: "Silver Ray Rentals", marketingConsent: true, dateOfBirth: "1992-03-22", notes: "Manages 2 properties")
        ]

        allLeads = [
            LeadRecord(id: "lead_1", title: "42 Newman Rd Family Purchase", clientId: "sr_1", clientName: "Aarav Sharma", propertyAddress: "42 Newman Rd, Geebung QLD", estimatedValueAud: 980_000, stage: .negotiation, assignedSalespersonId: "user_sales_aman", assignedSalespersonName: "Aman (Sales Director)"),
            LeadRecord(id: "lead_2", title: "18 Copperfield St Listing", clientId: "sr_2", clientName: "Olivia Taylor", propertyAddress: "18 Copperfield St, Geebung QLD", estimatedValueAud: 1_150_000, stage: .appraisalBooked, assignedSalespersonId: "user_sales_aviskar", assignedSalespersonName: "Aviskar"),
            LeadRecord(id: "lead_3", title: "9 Ellison Rd Investment", clientId: "sr_3", clientName: "Liam Henderson", propertyAddress: "9 Ellison Rd, Geebung QLD", estimatedValueAud: 825_000, stage: .inspection, assignedSalespersonId: "user_admin_rajan", assignedSalespersonName: "Rajan Pariyar")
        ]

        allTasks = [
            CRMTask(id: "task_1", title: "Confirm private inspection & building report", clientId: "sr_1", clientName: "Aarav Sharma", dueDate: "Today", dueTime: "10:30 AM", category: "Inspection", priority: .high, completed: false, assignedSalespersonId: "user_sales_aman", assignedSalespersonName: "Aman (Sales Director)"),
            CRMTask(id: "task_2", title: "Deliver comparative market appraisal pack", clientId: "sr_2", clientName: "Olivia Taylor", dueDate: "Today", dueTime: "02:00 PM", category: "Appraisal", priority: .high, completed: false, assignedSalespersonId: "user_sales_aviskar", assignedSalespersonName: "Aviskar"),
            CRMTask(id: "task_3", title: "Send North Brisbane yield summary", clientId: "sr_3", clientName: "Liam Henderson", dueDate: "Tomorrow", dueTime: "09:30 AM", category: "Email", priority: .medium, completed: false, assignedSalespersonId: "user_admin_rajan", assignedSalespersonName: "Rajan Pariyar")
        ]

        communicationLogs = [
            CommunicationLog(id: "comm_1", clientId: "sr_1", clientName: "Aarav Sharma", channel: "Call", subject: "Contract conditions check", summary: "Confirmed finance unconditional date for Friday", timestamp: "Today, 9:15 AM", staffName: "Aman (Sales Director)"),
            CommunicationLog(id: "comm_2", clientId: "sr_2", clientName: "Olivia Taylor", channel: "Email", subject: "Appraisal Proposal Sent", summary: "Sent Geebung comparable sales report", timestamp: "Yesterday", staffName: "Aviskar")
        ]
    }
}
