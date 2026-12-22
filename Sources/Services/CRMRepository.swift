import Foundation
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage
import UIKit

enum CRMServiceError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let msg): return msg
        }
    }
}

final class CRMRepository: @unchecked Sendable {
    private static let apiBaseUrlKey = "silverray_crm_api_base_url"
    static let defaultApiBaseUrl = "https://silverray.com.au/crm"
    static let defaultDatabaseId = "silverraycrm"

    private var db: Firestore {
        Firestore.firestore(database: Self.defaultDatabaseId)
    }

    func getSavedApiBaseUrl() -> String {
        if let saved = UserDefaults.standard.string(forKey: Self.apiBaseUrlKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !saved.isEmpty {
            return trimTrailingSlash(saved)
        }
        if let plistUrl = Bundle.main.object(forInfoDictionaryKey: "CRM_API_BASE_URL") as? String {
            let trimmed = plistUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !trimmed.contains("$(") {
                return trimTrailingSlash(trimmed)
            }
        }
        return Self.defaultApiBaseUrl
    }

    func saveApiBaseUrl(_ url: String) {
        let clean = trimTrailingSlash(url.trimmingCharacters(in: .whitespacesAndNewlines))
        if clean.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.apiBaseUrlKey)
        } else {
            UserDefaults.standard.set(clean, forKey: Self.apiBaseUrlKey)
        }
    }

    func resolveBrevoApiKey(sessionSecret: String) -> String {
        let trimmed = sessionSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("xkeysib-") {
            return trimmed
        }
        return ""
    }

    func hasConfiguredBrevoApiKey(sessionSecret: String) -> Bool {
        !resolveBrevoApiKey(sessionSecret: sessionSecret).isEmpty
    }

    func resolveApprovedUser(firebaseUser: User) async throws -> CrmUser {
        let email = firebaseUser.email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if !firebaseUser.isEmailVerified {
            throw CRMServiceError.message("Email not verified. Please verify your email or use \"Sign in with Google\".")
        }

        let isSuperEmail = (email == CanonicalRoster.superAdminEmail)
        let canonical = CanonicalRoster.findByEmail(email)

        let userDoc = try await db.collection("users").document(firebaseUser.uid).getDocument()
        if userDoc.exists, let data = userDoc.data() {
            let status = (data["status"] as? String) ?? "ACTIVE"
            if status != "ACTIVE" && !isSuperEmail {
                throw CRMServiceError.message("Account status is \(status). Contact Super Admin.")
            }
            if let role = isSuperEmail ? UserRole.superAdmin : UserRole.fromRaw(data["role"] as? String) {
                return CrmUser(
                    uid: firebaseUser.uid,
                    name: (data["name"] as? String) ?? firebaseUser.displayName ?? canonical?.name ?? email,
                    email: email,
                    role: role,
                    status: status,
                    title: (data["title"] as? String) ?? canonical?.title ?? "",
                    branch: (data["branch"] as? String) ?? "Geebung HQ, QLD",
                    phone: (data["phone"] as? String) ?? canonical?.phone ?? ""
                )
            }
        }

        if !email.isEmpty,
           let allowDoc = try? await db.collection("staffAllowlist").document(email).getDocument(),
           allowDoc.exists,
           let data = allowDoc.data() {
            let status = (data["status"] as? String) ?? "ACTIVE"
            if status != "ACTIVE" && !isSuperEmail {
                throw CRMServiceError.message("Account inactive in staffAllowlist.")
            }
            let role = isSuperEmail ? UserRole.superAdmin : (UserRole.fromRaw(data["role"] as? String) ?? .salesperson)
            let name = (data["name"] as? String) ?? firebaseUser.displayName ?? email
            try await bootstrapUserDocs(
                uid: firebaseUser.uid,
                email: email,
                name: name,
                role: role,
                title: data["title"] as? String,
                branch: data["branch"] as? String,
                phone: data["phone"] as? String
            )
            return CrmUser(uid: firebaseUser.uid, name: name, email: email, role: role, status: "ACTIVE")
        }

        if let canonical {
            let name = firebaseUser.displayName ?? canonical.name
            try await bootstrapUserDocs(
                uid: firebaseUser.uid,
                email: email,
                name: name,
                role: canonical.role,
                title: canonical.title,
                branch: canonical.branch,
                phone: canonical.phone
            )
            return CrmUser(
                uid: firebaseUser.uid,
                name: name,
                email: email,
                role: canonical.role,
                status: "ACTIVE",
                title: canonical.title,
                branch: canonical.branch,
                phone: canonical.phone
            )
        }

        throw CRMServiceError.message("Your account (\(email)) is not approved for Silver Ray Realty CRM.")
    }

    private func bootstrapUserDocs(
        uid: String,
        email: String,
        name: String,
        role: UserRole,
        title: String?,
        branch: String?,
        phone: String?
    ) async throws {
        if role.isAdminOrHigher {
            try? await db.collection("admins").document(uid).setData([
                "uid": uid,
                "email": email,
                "createdAt": FieldValue.serverTimestamp()
            ])
        }
        var payload: [String: Any] = [
            "uid": uid,
            "name": String(name.prefix(120)),
            "email": email,
            "role": role.rawValue,
            "status": "ACTIVE",
            "createdAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["title"] = String(title.prefix(100))
        }
        if let branch, !branch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["branch"] = String(branch.prefix(120))
        }
        if let phone, !phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["phone"] = String(phone.prefix(40))
        }
        try await db.collection("users").document(uid).setData(payload)
    }

    func loadScopedClients(user: CrmUser) async throws -> [CrmClient] {
        let base = db.collection("clients")
        let snap: QuerySnapshot
        if user.role.isAdminOrHigher {
            snap = try await base.getDocuments()
        } else {
            snap = try await base.whereField("assignedSalespersonId", isEqualTo: user.uid).getDocuments()
        }
        return snap.documents.map { doc in
            let d = doc.data()
            return CrmClient(
                id: (d["id"] as? String) ?? doc.documentID,
                firstName: (d["firstName"] as? String) ?? "",
                lastName: (d["lastName"] as? String) ?? "",
                fullName: (d["fullName"] as? String) ?? "",
                email: (d["email"] as? String) ?? "",
                mobile: (d["mobile"] as? String) ?? "",
                altPhone: (d["alternativePhone"] as? String) ?? (d["altPhone"] as? String) ?? "",
                dateOfBirth: (d["dateOfBirth"] as? String) ?? "",
                birthdayReminderEnabled: (d["birthdayReminderEnabled"] as? Bool) ?? true,
                suburb: (d["suburb"] as? String) ?? "",
                state: (d["state"] as? String) ?? "QLD",
                postcode: (d["postcode"] as? String) ?? "",
                classification: (d["classification"] as? String) ?? "Buyer",
                status: (d["status"] as? String) ?? "Active",
                priority: (d["priority"] as? String) ?? "Medium",
                interestedProperty: (d["interestedProperty"] as? String) ?? "",
                budgetRange: (d["budgetRange"] as? String) ?? "",
                notes: (d["notes"] as? String) ?? "",
                assignedSalespersonId: (d["assignedSalespersonId"] as? String) ?? "",
                assignedSalespersonName: (d["assignedSalespersonName"] as? String) ?? "",
                marketingConsent: (d["marketingConsent"] as? Bool) ?? true,
                emailSubscriptionStatus: (d["emailSubscriptionStatus"] as? String) ?? "Subscribed"
            )
        }.sorted { $0.fullName.lowercased() < $1.fullName.lowercased() }
    }

    func upsertClient(_ client: CrmClient, actor: CrmUser) async throws -> CrmClient {
        let docId = client.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "cli_\(Int(Date().timeIntervalSince1970 * 1000))"
            : client.id
        let ownerId = (actor.role.isAdminOrHigher && !client.assignedSalespersonId.isEmpty)
            ? client.assignedSalespersonId
            : actor.uid
        let ownerName = (ownerId == actor.uid)
            ? actor.name
            : (client.assignedSalespersonName.isEmpty ? actor.name : client.assignedSalespersonName)

        let docRef = db.collection("clients").document(docId)
        let existing = try await docRef.getDocument()
        let first = client.firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Client" : client.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let last = client.lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Record" : client.lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        let full = client.fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "\(first) \(last)".trimmingCharacters(in: .whitespaces) : client.fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        let mobile = client.mobile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "+61 400 000 000" : client.mobile.trimmingCharacters(in: .whitespacesAndNewlines)

        var payload: [String: Any] = [
            "id": docId,
            "firstName": String(first.prefix(80)),
            "lastName": String(last.prefix(80)),
            "fullName": String(full.prefix(165)),
            "email": String(client.email.trimmingCharacters(in: .whitespacesAndNewlines).prefix(254)),
            "mobile": String(mobile.prefix(40)),
            "birthdayReminderEnabled": client.birthdayReminderEnabled,
            "classification": client.classification,
            "status": client.status,
            "priority": client.priority,
            "assignedSalespersonId": ownerId,
            "assignedSalespersonName": String(ownerName.prefix(120)),
            "marketingConsent": client.marketingConsent,
            "emailSubscriptionStatus": client.emailSubscriptionStatus,
            "createdBy": (existing.data()?["createdBy"] as? String) ?? actor.uid,
            "createdAt": existing.data()?["createdAt"] ?? FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if !client.altPhone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["alternativePhone"] = String(client.altPhone.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        }
        if !client.dateOfBirth.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["dateOfBirth"] = String(client.dateOfBirth.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        }
        if !client.suburb.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["suburb"] = String(client.suburb.prefix(80))
        }
        if !client.state.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["state"] = String(client.state.prefix(30))
        }
        if !client.postcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["postcode"] = String(client.postcode.prefix(20))
        }
        if !client.interestedProperty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["interestedProperty"] = String(client.interestedProperty.prefix(250))
        }
        if !client.budgetRange.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["budgetRange"] = String(client.budgetRange.prefix(100))
        }
        if !client.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["notes"] = String(client.notes.prefix(5000))
        }

        try await docRef.setData(payload)
        var updated = client
        updated.id = docId
        updated.assignedSalespersonId = ownerId
        updated.assignedSalespersonName = ownerName
        return updated
    }

    func loadEmailTemplates() async throws -> [EmailTemplate] {
        let snap = try await db.collection("emailTemplates")
            .whereField("status", in: ["Active", "Inactive"])
            .getDocuments()
        return snap.documents.map { doc in
            let d = doc.data()
            return EmailTemplate(
                id: (d["id"] as? String) ?? doc.documentID,
                name: (d["name"] as? String) ?? "Untitled Template",
                category: (d["category"] as? String) ?? "Custom Templates",
                subject: (d["subject"] as? String) ?? "",
                body: (d["body"] as? String) ?? "",
                imageUrl: (d["imageUrl"] as? String) ?? "",
                isMarketing: (d["isMarketing"] as? Bool) ?? true,
                status: (d["status"] as? String) ?? "Active"
            )
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    func upsertEmailTemplate(_ template: EmailTemplate, actor: CrmUser) async throws -> EmailTemplate {
        let rawId = template.id.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseId = rawId.isEmpty ? "tpl_\(Int(Date().timeIntervalSince1970 * 1000))" : rawId
        let docId = baseId.replacingOccurrences(of: #"[^a-zA-Z0-9_\-]"#, with: "_", options: .regularExpression)
        let cleanImage = template.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanImage.count > 250_000 {
            throw CRMServiceError.message("Image is too large for Firestore template storage. Use a smaller image or an HTTPS image URL.")
        }

        let docRef = db.collection("emailTemplates").document(docId)
        let existing = try await docRef.getDocument()
        let name = template.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled Template" : template.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = template.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Custom Templates" : template.category.trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = template.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Update from Silver Ray Realty" : template.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = template.body.isEmpty ? "<p>Hi {{firstName}},</p>" : template.body

        var payload: [String: Any] = [
            "id": docId,
            "name": String(name.prefix(160)),
            "category": String(category.prefix(80)),
            "subject": String(subject.prefix(250)),
            "body": String(body.prefix(100_000)),
            "isMarketing": template.isMarketing,
            "status": template.status == "Inactive" ? "Inactive" : "Active",
            "createdBy": (existing.data()?["createdBy"] as? String) ?? actor.uid,
            "createdByName": String(((existing.data()?["createdByName"] as? String) ?? actor.name).prefix(120)),
            "createdAt": existing.data()?["createdAt"] ?? FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if !cleanImage.isEmpty {
            payload["imageUrl"] = cleanImage
        }
        try await docRef.setData(payload)
        var saved = template
        saved.id = docId
        saved.imageUrl = cleanImage
        return saved
    }

    func deleteEmailTemplate(id: String) async throws {
        let clean = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            throw CRMServiceError.message("Template ID is missing.")
        }
        try await db.collection("emailTemplates").document(clean).delete()
    }

    func uploadEmailBannerImage(uid: String, imageData: Data) async throws -> String {
        guard let image = UIImage(data: imageData) else {
            throw CRMServiceError.message("Could not decode selected image.")
        }
        let scaledStorage = scaleImage(image, maxDimension: 1200)
        guard let storageJpeg = scaledStorage.jpegData(compressionQuality: 0.85) else {
            throw CRMServiceError.message("Could not compress selected image.")
        }

        let storageRef = Storage.storage().reference()
            .child("email-assets/\(uid)/img_\(Int(Date().timeIntervalSince1970 * 1000)).jpg")
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"

        do {
            _ = try await storageRef.putDataAsync(storageJpeg, metadata: metadata)
            let downloadUrl = try await storageRef.downloadURL()
            return downloadUrl.absoluteString
        } catch {
            let compact = scaleImage(image, maxDimension: 720)
            var quality: CGFloat = 0.78
            var compactData = compact.jpegData(compressionQuality: quality) ?? storageJpeg
            while compactData.count > 165_000 && quality >= 0.30 {
                quality -= 0.12
                if let next = compact.jpegData(compressionQuality: quality) {
                    compactData = next
                } else {
                    break
                }
            }
            if compactData.count <= 170_000 {
                return "data:image/jpeg;base64,\(compactData.base64EncodedString())"
            }
            throw error
        }
    }

    private func scaleImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let ratio = maxDimension / longest
        let targetSize = CGSize(width: max(1, floor(size.width * ratio)), height: max(1, floor(size.height * ratio)))
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    func loadSmsTemplatesForSuperAdmin() async throws -> [SmsTemplate] {
        let snap = try await db.collection("smsTemplates").getDocuments()
        return snap.documents.map { doc in
            let d = doc.data()
            return SmsTemplate(
                id: (d["id"] as? String) ?? doc.documentID,
                name: (d["name"] as? String) ?? "SMS Template",
                category: (d["category"] as? String) ?? "Custom Templates",
                message: (d["body"] as? String) ?? (d["message"] as? String) ?? "",
                isMarketing: (d["isMarketing"] as? Bool) ?? true,
                status: (d["status"] as? String) ?? "Active"
            )
        }
    }

    func loadBrevoSecretsForSuperAdmin() async throws -> StoredBrevoSecrets {
        let snap = try await db.collection("crmSecrets").document("brevo").getDocument()
        guard snap.exists, let d = snap.data() else {
            return StoredBrevoSecrets()
        }
        return StoredBrevoSecrets(
            brevoApiKey: ((d["brevoApiKey"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            smtpPassword: ((d["smtpPassword"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            apiBaseUrl: ((d["apiBaseUrl"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    func loadEmailSettingsForSuperAdmin() async throws -> CrmEmailSettings {
        let snap = try await db.collection("crmSettings").document("default").getDocument()
        let secrets = (try? await loadBrevoSecretsForSuperAdmin()) ?? StoredBrevoSecrets()
        let settingsBase = trimTrailingSlash(((snap.data()?["apiBaseUrl"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        let fsBase = settingsBase.isEmpty ? trimTrailingSlash(secrets.apiBaseUrl) : settingsBase
        if !fsBase.isEmpty {
            saveApiBaseUrl(fsBase)
        }
        let apiBase = fsBase.isEmpty ? getSavedApiBaseUrl() : fsBase
        let hasApiKey = secrets.brevoApiKey.lowercased().hasPrefix("xkeysib-")
        let hasSmtpPass = !secrets.smtpPassword.isEmpty
        let isConfigured = hasApiKey || hasSmtpPass

        guard snap.exists, let d = snap.data() else {
            return CrmEmailSettings(
                smtpConfigured: isConfigured,
                apiBaseUrl: apiBase,
                hasBrevoApiKey: hasApiKey,
                hasSmtpPassword: hasSmtpPass
            )
        }
        let senderRaw = ((d["senderEmail"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return CrmEmailSettings(
            companyName: nonEmpty(d["companyName"] as? String) ?? "Silver Ray Realty Pty Ltd",
            emailProvider: nonEmpty(d["emailProvider"] as? String) ?? "Brevo",
            senderName: nonEmpty(d["senderName"] as? String) ?? "Silver Ray Realty Australia",
            senderEmail: senderRaw.isEmpty ? "noreply@updates.silverray.com.au" : senderRaw,
            replyToEmail: nonEmpty(d["replyToEmail"] as? String) ?? "info@silverray.com.au",
            smtpHost: nonEmpty(d["smtpHost"] as? String) ?? "smtp-relay.brevo.com",
            smtpPort: (d["smtpPort"] as? Int) ?? (d["smtpPort"] as? NSNumber)?.intValue ?? 587,
            smtpSecure: (d["smtpSecure"] as? Bool) ?? false,
            smtpUser: nonEmpty(d["smtpUser"] as? String) ?? "c52c87001@smtp-brevo.com",
            smtpConfigured: isConfigured,
            enforceAustralianSpamAct: (d["enforceAustralianSpamAct"] as? Bool) ?? true,
            apiBaseUrl: apiBase,
            hasBrevoApiKey: hasApiKey,
            hasSmtpPassword: hasSmtpPass
        )
    }

    func applyEmailSmtpSettings(
        idToken: String,
        actorUid: String,
        settings: CrmEmailSettings,
        smtpPassword: String,
        existingSecrets: StoredBrevoSecrets = StoredBrevoSecrets()
    ) async throws -> String {
        let trimmedBase = trimTrailingSlash(settings.apiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines))
        let cleanBaseUrl = trimmedBase.isEmpty ? getSavedApiBaseUrl() : trimmedBase
        saveApiBaseUrl(cleanBaseUrl)

        let trimmedInput = smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        let mergedBrevoApiKey = trimmedInput.lowercased().hasPrefix("xkeysib-")
            ? String(trimmedInput.prefix(300))
            : String(existingSecrets.brevoApiKey.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        let mergedSmtpPassword = (!trimmedInput.isEmpty && !trimmedInput.lowercased().hasPrefix("xkeysib-"))
            ? String(trimmedInput.prefix(300))
            : String(existingSecrets.smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        let effectiveServerPassword = !trimmedInput.isEmpty
            ? trimmedInput
            : (!mergedSmtpPassword.isEmpty ? mergedSmtpPassword : mergedBrevoApiKey)

        let payload: [String: Any] = [
            "id": "default",
            "companyName": String((nonEmpty(settings.companyName) ?? "Silver Ray Realty Pty Ltd").prefix(160)),
            "emailProvider": nonEmpty(settings.emailProvider) ?? "Brevo",
            "senderName": String((nonEmpty(settings.senderName) ?? "Silver Ray Realty Australia").prefix(120)),
            "senderEmail": String((nonEmpty(settings.senderEmail) ?? "noreply@updates.silverray.com.au").prefix(254)),
            "replyToEmail": String(settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines).prefix(254)),
            "smtpHost": String(settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines).prefix(253)),
            "smtpPort": settings.smtpPort,
            "smtpSecure": settings.smtpSecure,
            "smtpUser": String(settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines).prefix(254)),
            "enforceAustralianSpamAct": settings.enforceAustralianSpamAct,
            "projectId": "silverrayrealtyweb",
            "databaseName": Self.defaultDatabaseId,
            "firestoreRegion": "asia-south1",
            "supportEmail": CanonicalRoster.superAdminEmail,
            "apiBaseUrl": String(cleanBaseUrl.prefix(300)),
            "updatedBy": actorUid,
            "updatedAt": FieldValue.serverTimestamp()
        ]
        try await db.collection("crmSettings").document("default").setData(payload)

        var secretPayload: [String: Any] = [
            "id": "brevo",
            "provider": nonEmpty(settings.emailProvider) ?? "Brevo",
            "apiBaseUrl": String(cleanBaseUrl.prefix(300)),
            "updatedBy": actorUid,
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if !mergedSmtpPassword.isEmpty {
            secretPayload["smtpPassword"] = mergedSmtpPassword
        }
        if !mergedBrevoApiKey.isEmpty {
            secretPayload["brevoApiKey"] = mergedBrevoApiKey
        }
        try await db.collection("crmSecrets").document("brevo").setData(secretPayload)

        do {
            var body: [String: Any] = [
                "emailProvider": settings.emailProvider,
                "smtpHost": settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines),
                "smtpPort": settings.smtpPort,
                "smtpSecure": settings.smtpSecure,
                "smtpUser": settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines),
                "senderName": settings.senderName.trimmingCharacters(in: .whitespacesAndNewlines),
                "senderEmail": settings.senderEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                "replyToEmail": settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            ]
            if !effectiveServerPassword.isEmpty {
                body["smtpPassword"] = effectiveServerPassword
            }
            _ = try await postJson(
                urlString: "\(cleanBaseUrl)/api/settings/smtp",
                bearerToken: idToken,
                jsonObject: body,
                timeout: 12
            )
            return "Saved settings & Brevo credential to Firebase and applied to CRM server (\(settings.smtpHost):\(settings.smtpPort))."
        } catch {
            if !mergedBrevoApiKey.isEmpty {
                return "Saved settings & Brevo API key to Firebase (silverraycrm). Direct Brevo SMTP REST API is ready."
            }
            if !mergedSmtpPassword.isEmpty {
                return "Saved settings & Brevo SMTP relay password (xsmtpsib-...) to Firebase (silverraycrm). CRM server at \(cleanBaseUrl) is currently unreachable."
            }
            return "Saved settings to Firebase (server at \(cleanBaseUrl) unreachable: \(error.localizedDescription))."
        }
    }

    func testSmtpConnection(
        idToken: String,
        settings: CrmEmailSettings,
        smtpPassword: String,
        testRecipient: String,
        storedBrevoApiKey: String = ""
    ) async throws -> String {
        let trimmedBase = trimTrailingSlash(settings.apiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines))
        let cleanBaseUrl = trimmedBase.isEmpty ? getSavedApiBaseUrl() : trimmedBase
        let trimmedInput = smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            var body: [String: Any] = [
                "smtpHost": settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines),
                "smtpPort": settings.smtpPort,
                "smtpSecure": settings.smtpSecure,
                "smtpUser": settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines),
                "senderName": settings.senderName.trimmingCharacters(in: .whitespacesAndNewlines),
                "senderEmail": settings.senderEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                "replyToEmail": settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                "testRecipient": testRecipient.trimmingCharacters(in: .whitespacesAndNewlines)
            ]
            if !trimmedInput.isEmpty {
                body["smtpPassword"] = trimmedInput
            }
            let parsed = try await postJson(
                urlString: "\(cleanBaseUrl)/api/settings/smtp/test",
                bearerToken: idToken,
                jsonObject: body,
                timeout: 18
            )
            if let message = parsed["message"] as? String, !message.isEmpty {
                return message
            }
            return "SMTP verified successfully via CRM server."
        } catch {
            let brevoKey = {
                let direct = resolveBrevoApiKey(sessionSecret: trimmedInput)
                return direct.isEmpty ? resolveBrevoApiKey(sessionSecret: storedBrevoApiKey) : direct
            }()
            if !brevoKey.isEmpty {
                try await sendSingleViaBrevoRestApi(
                    apiKey: brevoKey,
                    settings: settings,
                    recipientEmail: testRecipient.trimmingCharacters(in: .whitespacesAndNewlines),
                    recipientName: "CRM Test Recipient",
                    subject: "Silver Ray Realty SMTP API Verification",
                    htmlContent: "<p>Your Brevo Transactional SMTP API connection for <strong>\(settings.companyName)</strong> is active and verified.</p>"
                )
                return "Verified! Test email sent to \(testRecipient.trimmingCharacters(in: .whitespacesAndNewlines)) via Brevo SMTP API."
            }
            if trimmedInput.lowercased().hasPrefix("xsmtpsib-") || settings.hasSmtpPassword {
                throw CRMServiceError.message(
                    "Your Brevo SMTP relay password (xsmtpsib-...) is stored in Firebase for the CRM server, but \(cleanBaseUrl) could not be reached right now. Start your Silver Ray CRM - React server or save an xkeysib-... API key in Email SMTP for direct mobile sending."
                )
            }
            throw CRMServiceError.message(
                "CRM server at \(cleanBaseUrl) could not be reached and no Brevo API key (xkeysib-...) is saved in Firebase. Enter your Silver Ray CRM - React URL or save a Brevo key in Email SMTP settings."
            )
        }
    }

    func sendEmailViaServer(
        idToken: String,
        recipients: [CrmClient],
        subject: String,
        htmlBody: String,
        isMarketing: Bool,
        provider: String,
        settings: CrmEmailSettings,
        sessionSecret: String,
        hasSmtpPasswordFallback: Bool = false
    ) async throws -> String {
        let trimmedBase = trimTrailingSlash(settings.apiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines))
        let cleanBaseUrl = trimmedBase.isEmpty ? getSavedApiBaseUrl() : trimmedBase

        do {
            let payload: [String: Any] = [
                "name": "iOS Campaign (\(recipients.count))",
                "subject": subject,
                "body": htmlBody,
                "isMarketing": isMarketing,
                "provider": provider,
                "recipientClientIds": recipients.map { $0.id }
            ]
            _ = try await postJson(
                urlString: "\(cleanBaseUrl)/api/campaigns/send",
                bearerToken: idToken,
                jsonObject: payload,
                timeout: 25
            )
            return "Dispatched email to \(recipients.count) client(s) via Silver Ray CRM server (\(provider))."
        } catch {
            let brevoKey = resolveBrevoApiKey(sessionSecret: sessionSecret)
            if !brevoKey.isEmpty {
                var sentCount = 0
                for client in recipients {
                    let firstName = client.firstName.isEmpty
                        ? (client.fullName.split(separator: " ").first.map(String.init) ?? "Client")
                        : client.firstName
                    let fullName = client.fullName.isEmpty ? firstName : client.fullName
                    let suburb = client.suburb.isEmpty ? "your area" : client.suburb

                    let personalizedSubject = subject
                        .replacingOccurrences(of: "{{firstName}}", with: firstName)
                        .replacingOccurrences(of: "{{fullName}}", with: fullName)
                        .replacingOccurrences(of: "{{suburb}}", with: suburb)
                    let personalizedBody = htmlBody
                        .replacingOccurrences(of: "{{firstName}}", with: firstName)
                        .replacingOccurrences(of: "{{fullName}}", with: fullName)
                        .replacingOccurrences(of: "{{suburb}}", with: suburb)

                    try await sendSingleViaBrevoRestApi(
                        apiKey: brevoKey,
                        settings: settings,
                        recipientEmail: client.email.trimmingCharacters(in: .whitespacesAndNewlines),
                        recipientName: fullName,
                        subject: personalizedSubject,
                        htmlContent: personalizedBody
                    )
                    sentCount += 1
                }
                return "Sent \(sentCount) email(s) via Brevo SMTP API."
            }
            if hasSmtpPasswordFallback || settings.hasSmtpPassword {
                throw CRMServiceError.message(
                    "CRM server at \(cleanBaseUrl) is unreachable. Your Brevo SMTP relay password (xsmtpsib-...) is saved in Firebase for the server relay; add an xkeysib-... key in Email SMTP for direct mobile sending or switch to Device Mail App."
                )
            }
            throw CRMServiceError.message(
                "Could not send via \(cleanBaseUrl) and no Brevo API key (xkeysib-...) is saved in Firebase. Save a Brevo key or Silver Ray CRM - React URL in Email SMTP settings."
            )
        }
    }

    private func sendSingleViaBrevoRestApi(
        apiKey: String,
        settings: CrmEmailSettings,
        recipientEmail: String,
        recipientName: String,
        subject: String,
        htmlContent: String
    ) async throws {
        guard let url = URL(string: "https://api.brevo.com/v3/smtp/email") else {
            throw CRMServiceError.message("Invalid Brevo API URL.")
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let senderName = settings.senderName.isEmpty ? "Silver Ray Realty Australia" : settings.senderName
        let senderEmail = settings.senderEmail.isEmpty ? "noreply@updates.silverray.com.au" : settings.senderEmail
        var toObj: [String: Any] = ["email": recipientEmail]
        if !recipientName.isEmpty {
            toObj["name"] = recipientName
        }

        var body: [String: Any] = [
            "sender": ["name": senderName, "email": senderEmail],
            "to": [toObj],
            "subject": subject,
            "htmlContent": htmlContent
        ]
        if !settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            body["replyTo"] = [
                "email": settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                "name": senderName
            ]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        if !(200...299).contains(statusCode) {
            let text = String(data: data, encoding: .utf8) ?? ""
            let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let msg = (parsed?["message"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? summarizeHttpError(text)
            throw CRMServiceError.message("Brevo API error (\(statusCode)): \(msg)")
        }
    }

    private func postJson(
        urlString: String,
        bearerToken: String,
        jsonObject: [String: Any],
        timeout: TimeInterval
    ) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else {
            throw CRMServiceError.message("Invalid CRM server URL: \(urlString)")
        }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: jsonObject)

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        let text = String(data: data, encoding: .utf8) ?? ""
        let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        guard (200...299).contains(statusCode), let parsed else {
            let errMsg = (parsed?["error"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? "CRM server returned \(statusCode) (\(summarizeHttpError(text)))"
            throw CRMServiceError.message(errMsg)
        }
        return parsed
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private func trimTrailingSlash(_ value: String) -> String {
        var out = value
        while out.hasSuffix("/") { out.removeLast() }
        return out
    }

    private func summarizeHttpError(_ raw: String) -> String {
        let stripped = raw
            .replacingOccurrences(of: #"<[^>]*>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if stripped.isEmpty { return "Unexpected response" }
        return stripped.count > 140 ? "\(stripped.prefix(140))..." : stripped
    }
}
