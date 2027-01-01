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

    func loadBrevoSecretsForSuperAdmin(allowCollectionScan: Bool = true) async throws -> StoredBrevoSecrets {
        var sources: [String] = []
        var brevoApi = ""
        var smtpPass = ""
        var apiBase = ""

        func ingest(_ label: String, _ data: [String: Any]?) {
            guard let data, !data.isEmpty else { return }
            let extracted = Self.extractSecretsFromDict(data)
            var matched = false
            if brevoApi.isEmpty && !extracted.brevoApiKey.isEmpty {
                brevoApi = extracted.brevoApiKey
                matched = true
            }
            if smtpPass.isEmpty && !extracted.smtpPassword.isEmpty {
                smtpPass = extracted.smtpPassword
                matched = true
            }
            if apiBase.isEmpty && !extracted.apiBaseUrl.isEmpty {
                apiBase = extracted.apiBaseUrl
            }
            if matched && !sources.contains(label) { sources.append(label) }
        }

        let secretSnap = try? await db.collection("crmSecrets").document("brevo").getDocument()
        ingest("crmSecrets/brevo", secretSnap?.data())

        let settingsSnap = try? await db.collection("crmSettings").document("default").getDocument()
        ingest("crmSettings/default", settingsSnap?.data())

        if allowCollectionScan {
            if brevoApi.isEmpty || smtpPass.isEmpty {
                if let allSecrets = try? await db.collection("crmSecrets").getDocuments() {
                    for doc in allSecrets.documents where doc.documentID != "brevo" {
                        ingest("crmSecrets/\(doc.documentID)", doc.data())
                    }
                }
            }
            if brevoApi.isEmpty && smtpPass.isEmpty {
                if let allSettings = try? await db.collection("crmSettings").getDocuments() {
                    for doc in allSettings.documents where doc.documentID != "default" {
                        ingest("crmSettings/\(doc.documentID)", doc.data())
                    }
                }
            }
        }

        if brevoApi.isEmpty && smtpPass.lowercased().hasPrefix("xkeysib-") {
            brevoApi = smtpPass
        } else if smtpPass.isEmpty && brevoApi.lowercased().hasPrefix("xsmtpsib-") {
            smtpPass = brevoApi
        }

        return StoredBrevoSecrets(
            brevoApiKey: brevoApi,
            smtpPassword: smtpPass,
            apiBaseUrl: apiBase,
            sourceDoc: sources.joined(separator: " + ")
        )
    }

    private static func extractSecretsFromDict(_ root: [String: Any]) -> StoredBrevoSecrets {
        let apiKeys = [
            "brevoApiKey", "brevo_api_key", "brevoKey", "brevo_key",
            "apiKey", "api_key", "transactionalApiKey", "emailApiKey"
        ]
        let smtpKeys = [
            "smtpPassword", "smtp_password", "smtpPass", "smtp_pass",
            "smtpKey", "smtp_key", "mailPassword", "mail_password", "password", "pass"
        ]
        let baseKeys = ["apiBaseUrl", "api_base_url"]

        var foundApi = ""
        var foundPass = ""
        var foundBase = ""

        func scan(_ dict: [String: Any], depth: Int) {
            guard depth <= 2 else { return }
            for k in apiKeys {
                if let val = dict[k] as? String {
                    let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && !trimmed.contains("••••") && !trimmed.contains("***") {
                        if trimmed.lowercased().hasPrefix("xsmtpsib-") && foundPass.isEmpty { foundPass = trimmed }
                        else if foundApi.isEmpty { foundApi = trimmed }
                    }
                }
            }
            for k in smtpKeys {
                if let val = dict[k] as? String {
                    let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && !trimmed.contains("••••") && !trimmed.contains("***") {
                        if trimmed.lowercased().hasPrefix("xkeysib-") && foundApi.isEmpty { foundApi = trimmed }
                        else if foundPass.isEmpty { foundPass = trimmed }
                    }
                }
            }
            for k in baseKeys {
                if let val = dict[k] as? String {
                    let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && foundBase.isEmpty { foundBase = trimmed }
                }
            }
            for (_, rawVal) in dict {
                if let str = rawVal as? String {
                    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.count > 20 && !trimmed.contains("••••") && !trimmed.contains("***") {
                        if trimmed.lowercased().hasPrefix("xkeysib-") && foundApi.isEmpty {
                            foundApi = trimmed
                        } else if trimmed.lowercased().hasPrefix("xsmtpsib-") && foundPass.isEmpty {
                            foundPass = trimmed
                        }
                    }
                } else if let nested = rawVal as? [String: Any] {
                    scan(nested, depth: depth + 1)
                }
            }
        }

        scan(root, depth: 0)
        return StoredBrevoSecrets(brevoApiKey: foundApi, smtpPassword: foundPass, apiBaseUrl: foundBase)
    }

    static func maskKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let typeSuffix = trimmed.lowercased().hasPrefix("xkeysib-") ? " (API)" : " (SMTP)"
        if let dashIdx = trimmed.firstIndex(of: "-"), trimmed.count > 14 {
            let prefixEnd = trimmed.index(after: dashIdx)
            let prefix = String(trimmed[..<prefixEnd])
            let tail = String(trimmed.suffix(4))
            return "\(prefix)•••••••\(tail)\(typeSuffix)"
        }
        if trimmed.count > 8 {
            return "\(trimmed.prefix(4))•••••••\(trimmed.suffix(4))\(typeSuffix)"
        }
        return "••••••••\(typeSuffix)"
    }

    private func formatFirestoreDate(_ value: Any?) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.timeZone = TimeZone(identifier: "Australia/Brisbane") ?? .current
        if let ts = value as? Timestamp {
            return formatter.string(from: ts.dateValue())
        }
        if let date = value as? Date {
            return formatter.string(from: date)
        }
        if let str = value as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }

    func loadEmailSettingsForSuperAdmin(allowCollectionScan: Bool = true) async throws -> CrmEmailSettings {
        let snap = try await db.collection("crmSettings").document("default").getDocument()
        let settingsData = snap.data()
        let secrets = try await loadBrevoSecretsForSuperAdmin(allowCollectionScan: allowCollectionScan)

        let settingsBase = trimTrailingSlash(((settingsData?["apiBaseUrl"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        let fsBase = settingsBase.isEmpty ? trimTrailingSlash(secrets.apiBaseUrl) : settingsBase
        if !fsBase.isEmpty {
            saveApiBaseUrl(fsBase)
        }
        let apiBase = fsBase.isEmpty ? getSavedApiBaseUrl() : fsBase
        let hasApiKey = secrets.brevoApiKey.lowercased().hasPrefix("xkeysib-")
        let hasSmtpPass = !secrets.smtpPassword.isEmpty
        let explicitConfigured = (settingsData?["smtpConfigured"] as? Bool) ?? false
        let docSmtpMasked = ((settingsData?["smtpKeyMasked"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let docBrevoMasked = ((settingsData?["brevoKeyMasked"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let docKeyType = ((settingsData?["smtpKeyType"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let isConfigured = hasApiKey || hasSmtpPass || explicitConfigured || !docSmtpMasked.isEmpty || !docBrevoMasked.isEmpty
        let maskedPreview: String = {
            if !secrets.smtpPassword.isEmpty { return Self.maskKey(secrets.smtpPassword) }
            if !secrets.brevoApiKey.isEmpty { return Self.maskKey(secrets.brevoApiKey) }
            if !docSmtpMasked.isEmpty {
                return docKeyType.isEmpty ? docSmtpMasked : "\(docSmtpMasked) (\(docKeyType))"
            }
            if !docBrevoMasked.isEmpty { return "\(docBrevoMasked) (API)" }
            return ""
        }()
        let lastSynced = formatFirestoreDate(settingsData?["lastSyncedAt"] ?? settingsData?["updatedAt"])
        let sourceLabel = !secrets.sourceDoc.isEmpty
            ? secrets.sourceDoc
            : (isConfigured ? "crmSettings/default" : "")

        guard snap.exists, let d = settingsData else {
            return CrmEmailSettings(
                smtpConfigured: isConfigured,
                apiBaseUrl: apiBase,
                hasBrevoApiKey: hasApiKey,
                hasSmtpPassword: hasSmtpPass,
                storedKeyMasked: maskedPreview,
                storedKeyType: hasApiKey ? "API" : (hasSmtpPass ? "SMTP" : docKeyType),
                storedKeySource: sourceLabel,
                lastSyncedAt: lastSynced
            )
        }
        let senderRaw = ((d["senderEmail"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return CrmEmailSettings(
            companyName: nonEmpty(d["companyName"] as? String) ?? "Silver Ray Realty Pty Ltd",
            companyPhone: nonEmpty(d["companyPhone"] as? String) ?? "+61 7 3544 6165",
            companyEmail: nonEmpty(d["companyEmail"] as? String) ?? "info@silverray.com.au",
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
            hasSmtpPassword: hasSmtpPass || (!docSmtpMasked.isEmpty && docKeyType.uppercased() != "API"),
            storedKeyMasked: maskedPreview,
            storedKeyType: hasApiKey ? "API" : (hasSmtpPass ? "SMTP" : docKeyType),
            storedKeySource: sourceLabel,
            lastSyncedAt: lastSynced,
            hideRemainingEmailQuota: (d["hideRemainingEmailQuota"] as? Bool) ?? true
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

        let hasAnyKey = !mergedSmtpPassword.isEmpty || !mergedBrevoApiKey.isEmpty || settings.smtpConfigured
        var payload: [String: Any] = [
            "id": "default",
            "companyName": String((nonEmpty(settings.companyName) ?? "Silver Ray Realty Pty Ltd").prefix(160)),
            "companyPhone": String((nonEmpty(settings.companyPhone) ?? "+61 7 3544 6165").prefix(40)),
            "companyEmail": String((nonEmpty(settings.companyEmail) ?? "info@silverray.com.au").prefix(254)),
            "emailProvider": nonEmpty(settings.emailProvider) ?? "Brevo",
            "senderName": String((nonEmpty(settings.senderName) ?? "Silver Ray Realty Australia").prefix(120)),
            "senderEmail": String((nonEmpty(settings.senderEmail) ?? "noreply@updates.silverray.com.au").prefix(254)),
            "replyToEmail": String((nonEmpty(settings.replyToEmail) ?? "info@silverray.com.au").prefix(254)),
            "smtpHost": String(settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines).prefix(253)),
            "smtpPort": settings.smtpPort,
            "smtpSecure": settings.smtpSecure,
            "smtpUser": String(settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines).prefix(254)),
            "smtpConfigured": hasAnyKey,
            "enforceAustralianSpamAct": settings.enforceAustralianSpamAct,
            "hideRemainingEmailQuota": settings.hideRemainingEmailQuota,
            "projectId": "silverrayrealtyweb",
            "databaseName": Self.defaultDatabaseId,
            "firestoreRegion": "asia-south1",
            "supportEmail": CanonicalRoster.superAdminEmail,
            "apiBaseUrl": String(cleanBaseUrl.prefix(300)),
            "lastSyncedAt": FieldValue.serverTimestamp(),
            "updatedBy": actorUid,
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if !mergedSmtpPassword.isEmpty {
            payload["smtpPassword"] = mergedSmtpPassword
            payload["smtpKeyMasked"] = Self.maskKey(mergedSmtpPassword)
            payload["smtpKeyType"] = "SMTP"
        }
        if !mergedBrevoApiKey.isEmpty {
            payload["brevoApiKey"] = mergedBrevoApiKey
            payload["brevoKeyMasked"] = Self.maskKey(mergedBrevoApiKey)
            if mergedSmtpPassword.isEmpty {
                payload["smtpKeyType"] = "API"
            }
        }
        try await db.collection("crmSettings").document("default").setData(payload, merge: true)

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
        try await db.collection("crmSecrets").document("brevo").setData(secretPayload, merge: true)

        do {
            var body: [String: Any] = [
                "emailProvider": settings.emailProvider,
                "smtpHost": settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines),
                "smtpPort": settings.smtpPort,
                "smtpSecure": settings.smtpSecure,
                "smtpUser": settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines),
                "senderName": settings.senderName.trimmingCharacters(in: .whitespacesAndNewlines),
                "senderEmail": settings.senderEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                "replyToEmail": settings.replyToEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                "hideRemainingEmailQuota": settings.hideRemainingEmailQuota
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
            return "Saved settings & Brevo credential to Cloud Sync (Web/iOS/Android) and applied to \(cleanBaseUrl)."
        } catch {
            if !mergedBrevoApiKey.isEmpty {
                return "Saved settings & Brevo API key to Cloud Sync. Direct Brevo API ready. (Server note: \(error.localizedDescription))"
            }
            if !mergedSmtpPassword.isEmpty {
                return "Saved settings & Brevo SMTP key to Cloud Sync (Web/iOS/Android). Note: \(cleanBaseUrl) replied: \(error.localizedDescription)"
            }
            return "Saved settings to Cloud Sync. Note: \(cleanBaseUrl) replied: \(error.localizedDescription)"
        }
    }

    func testSmtpConnection(
        idToken: String,
        settings: CrmEmailSettings,
        smtpPassword: String,
        testRecipient: String,
        storedBrevoApiKey: String = "",
        storedSmtpPassword: String = ""
    ) async throws -> String {
        let trimmedBase = trimTrailingSlash(settings.apiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines))
        let cleanBaseUrl = trimmedBase.isEmpty ? getSavedApiBaseUrl() : trimmedBase
        let trimmedInput = smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        let recipient = testRecipient.trimmingCharacters(in: .whitespacesAndNewlines)
        let brevoKey = {
            let direct = resolveBrevoApiKey(sessionSecret: trimmedInput)
            return direct.isEmpty ? resolveBrevoApiKey(sessionSecret: storedBrevoApiKey) : direct
        }()
        let smtpKey: String = {
            if !trimmedInput.isEmpty && !trimmedInput.lowercased().hasPrefix("xkeysib-") { return trimmedInput }
            return storedSmtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        }()
        let companyPhone = nonEmpty(settings.companyPhone) ?? "+61 7 3544 6165"
        let companyEmail = nonEmpty(settings.companyEmail) ?? "info@silverray.com.au"
        let html = "<p>Your Brevo Transactional email connection for <strong>\(settings.companyName)</strong> is active and verified.</p><p>Phone: \(companyPhone) &nbsp;|&nbsp; Email: \(companyEmail)</p>"

        if !brevoKey.isEmpty {
            try await sendSingleViaBrevoRestApi(
                apiKey: brevoKey,
                settings: settings,
                recipientEmail: recipient,
                recipientName: "CRM Test Recipient",
                subject: "Silver Ray Realty SMTP API Verification",
                htmlContent: html
            )
            return "Verified! Test email sent to \(recipient) via Brevo v3 API."
        }

        do {
            var body: [String: Any] = [
                "smtpHost": settings.smtpHost.trimmingCharacters(in: .whitespacesAndNewlines),
                "smtpPort": settings.smtpPort,
                "smtpSecure": settings.smtpSecure,
                "smtpUser": settings.smtpUser.trimmingCharacters(in: .whitespacesAndNewlines),
                "senderName": settings.senderName.trimmingCharacters(in: .whitespacesAndNewlines),
                "senderEmail": settings.senderEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                "replyToEmail": nonEmpty(settings.replyToEmail) ?? "info@silverray.com.au",
                "testRecipient": recipient
            ]
            if !smtpKey.isEmpty { body["smtpPassword"] = smtpKey }
            let parsed = try await postJson(
                urlString: "\(cleanBaseUrl)/api/settings/smtp/test",
                bearerToken: idToken,
                jsonObject: body,
                timeout: 14
            )
            if let message = parsed["message"] as? String, !message.isEmpty {
                let cleaned = stripRemainingQuotaText(message, settings: settings)
                return cleaned.isEmpty ? "SMTP verified successfully via CRM server." : cleaned
            }
            return "SMTP verified successfully via CRM server."
        } catch {
            let serverDetail = error.localizedDescription
            if !smtpKey.isEmpty {
                try await DirectSmtpClient.sendHtml(
                    DirectSmtpClient.SmtpMessage(
                        host: nonEmpty(settings.smtpHost) ?? "smtp-relay.brevo.com",
                        port: (1...65535).contains(settings.smtpPort) ? settings.smtpPort : 587,
                        useImplicitTls: settings.smtpSecure || settings.smtpPort == 465,
                        username: nonEmpty(settings.smtpUser) ?? "c52c87001@smtp-brevo.com",
                        password: smtpKey,
                        fromEmail: nonEmpty(settings.senderEmail) ?? "noreply@updates.silverray.com.au",
                        fromName: nonEmpty(settings.senderName) ?? "Silver Ray Realty Australia",
                        replyToEmail: nonEmpty(settings.replyToEmail) ?? "info@silverray.com.au",
                        toEmail: recipient,
                        toName: "CRM Test Recipient",
                        subject: "Silver Ray Realty SMTP Verification",
                        htmlBody: html
                    )
                )
                return "Verified! Test email sent to \(recipient) directly via Brevo SMTP (\(settings.smtpHost):\(settings.smtpPort))."
            }
            throw CRMServiceError.message(
                "No Brevo API/SMTP key found in database (\(settings.storedKeySource.isEmpty ? "crmSettings/default" : settings.storedKeySource)), and \(cleanBaseUrl) replied: \(serverDetail)."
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
        sessionSmtpPassword: String = ""
    ) async throws -> String {
        let trimmedBase = trimTrailingSlash(settings.apiBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines))
        let cleanBaseUrl = trimmedBase.isEmpty ? getSavedApiBaseUrl() : trimmedBase
        let brevoKey = resolveBrevoApiKey(sessionSecret: sessionSecret)
        let smtpKey = sessionSmtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        let companyPhone = nonEmpty(settings.companyPhone) ?? "+61 7 3544 6165"
        let companyEmail = nonEmpty(settings.companyEmail) ?? "info@silverray.com.au"
        let companyName = nonEmpty(settings.companyName) ?? "Silver Ray Realty Pty Ltd"

        func personalize(_ text: String, _ client: CrmClient) -> String {
            let firstName = client.firstName.isEmpty
                ? (client.fullName.split(separator: " ").first.map(String.init) ?? "Client")
                : client.firstName
            let fullName = client.fullName.isEmpty ? firstName : client.fullName
            let suburb = client.suburb.isEmpty ? "your area" : client.suburb
            return text
                .replacingOccurrences(of: "{{firstName}}", with: firstName)
                .replacingOccurrences(of: "{{fullName}}", with: fullName)
                .replacingOccurrences(of: "{{suburb}}", with: suburb)
                .replacingOccurrences(of: "{{companyName}}", with: companyName)
                .replacingOccurrences(of: "{{companyPhone}}", with: companyPhone)
                .replacingOccurrences(of: "{{companyEmail}}", with: companyEmail)
        }

        if !brevoKey.isEmpty {
            var sentCount = 0
            for client in recipients {
                let fullName = client.fullName.isEmpty ? client.firstName : client.fullName
                try await sendSingleViaBrevoRestApi(
                    apiKey: brevoKey,
                    settings: settings,
                    recipientEmail: client.email.trimmingCharacters(in: .whitespacesAndNewlines),
                    recipientName: fullName,
                    subject: personalize(subject, client),
                    htmlContent: personalize(htmlBody, client)
                )
                sentCount += 1
            }
            return "Sent \(sentCount) email(s) via Brevo v3 API."
        }

        do {
            let payload: [String: Any] = [
                "name": "iOS Campaign (\(recipients.count))",
                "subject": subject,
                "body": htmlBody,
                "isMarketing": isMarketing,
                "provider": provider,
                "recipientClientIds": recipients.map { $0.id }
            ]
            let parsed = try await postJson(
                urlString: "\(cleanBaseUrl)/api/campaigns/send",
                bearerToken: idToken,
                jsonObject: payload,
                timeout: 18
            )
            let fallback = "Dispatched email to \(recipients.count) client(s) via Silver Ray CRM server (\(provider))."
            if let message = parsed["message"] as? String, !message.isEmpty {
                let cleaned = stripRemainingQuotaText(message, settings: settings)
                return cleaned.isEmpty ? fallback : cleaned
            }
            return fallback
        } catch {
            let serverDetail = error.localizedDescription
            if !smtpKey.isEmpty && !smtpKey.lowercased().hasPrefix("xkeysib-") {
                var sentCount = 0
                for client in recipients {
                    let fullName = client.fullName.isEmpty ? client.firstName : client.fullName
                    try await DirectSmtpClient.sendHtml(
                        DirectSmtpClient.SmtpMessage(
                            host: nonEmpty(settings.smtpHost) ?? "smtp-relay.brevo.com",
                            port: (1...65535).contains(settings.smtpPort) ? settings.smtpPort : 587,
                            useImplicitTls: settings.smtpSecure || settings.smtpPort == 465,
                            username: nonEmpty(settings.smtpUser) ?? "c52c87001@smtp-brevo.com",
                            password: smtpKey,
                            fromEmail: nonEmpty(settings.senderEmail) ?? "noreply@updates.silverray.com.au",
                            fromName: nonEmpty(settings.senderName) ?? "Silver Ray Realty Australia",
                            replyToEmail: nonEmpty(settings.replyToEmail) ?? "info@silverray.com.au",
                            toEmail: client.email.trimmingCharacters(in: .whitespacesAndNewlines),
                            toName: fullName,
                            subject: personalize(subject, client),
                            htmlBody: personalize(htmlBody, client)
                        )
                    )
                    sentCount += 1
                }
                return "Sent \(sentCount) email(s) directly via Brevo SMTP (\(settings.smtpHost):\(settings.smtpPort))."
            }
            throw CRMServiceError.message(
                "Send failed via \(cleanBaseUrl): \(serverDetail). Save a Brevo API/SMTP key in Email & SMTP Settings or switch to Device Mail App."
            )
        }
    }

    // MARK: - Web CRM Parity Loaders

    func loadScopedLeads(user: CrmUser) async throws -> [CrmLead] {
        let base = db.collection("leads")
        let snap: QuerySnapshot = user.role.isAdminOrHigher
            ? try await base.getDocuments()
            : try await base.whereField("assignedSalespersonId", isEqualTo: user.uid).getDocuments()
        return snap.documents.map { doc in
            let d = doc.data()
            return CrmLead(
                id: (d["id"] as? String) ?? doc.documentID,
                clientId: (d["clientId"] as? String) ?? "",
                clientName: (d["clientName"] as? String) ?? (d["title"] as? String) ?? "Lead",
                title: (d["title"] as? String) ?? (d["propertyInterest"] as? String) ?? "",
                stage: (d["stage"] as? String) ?? (d["status"] as? String) ?? "New",
                status: (d["status"] as? String) ?? "Active",
                propertyInterest: (d["propertyInterest"] as? String) ?? "",
                estimatedValue: (d["estimatedValue"] as? String) ?? (d["budget"] as? String) ?? "",
                assignedSalespersonId: (d["assignedSalespersonId"] as? String) ?? "",
                assignedSalespersonName: (d["assignedSalespersonName"] as? String) ?? "",
                updatedAt: formatFirestoreDate(d["updatedAt"] ?? d["createdAt"])
            )
        }
    }

    func loadScopedTasks(user: CrmUser) async throws -> [CrmTask] {
        let base = db.collection("tasks")
        let snap: QuerySnapshot = user.role.isAdminOrHigher
            ? try await base.getDocuments()
            : try await base.whereField("assignedSalespersonId", isEqualTo: user.uid).getDocuments()
        return snap.documents.map { doc in
            let d = doc.data()
            return CrmTask(
                id: (d["id"] as? String) ?? doc.documentID,
                title: (d["title"] as? String) ?? "Follow-up Task",
                description: (d["description"] as? String) ?? (d["notes"] as? String) ?? "",
                clientId: (d["clientId"] as? String) ?? "",
                clientName: (d["clientName"] as? String) ?? "",
                dueDate: (d["dueDate"] as? String) ?? "",
                priority: (d["priority"] as? String) ?? "Medium",
                status: (d["status"] as? String) ?? "Open",
                assignedSalespersonId: (d["assignedSalespersonId"] as? String) ?? "",
                assignedSalespersonName: (d["assignedSalespersonName"] as? String) ?? ""
            )
        }.sorted { $0.dueDate < $1.dueDate }
    }

    func toggleTaskCompletion(_ task: CrmTask) async throws {
        let nextStatus = (task.status.lowercased() == "completed" || task.status.lowercased() == "done") ? "Open" : "Completed"
        try await db.collection("tasks").document(task.id).setData([
            "status": nextStatus,
            "updatedAt": FieldValue.serverTimestamp()
        ], merge: true)
    }

    func loadEmailSendLogs(user: CrmUser) async throws -> [CrmEmailLog] {
        guard user.role.isAdminOrHigher else { return [] }
        let snap = try await db.collection("emailSendLogs").getDocuments()
        return snap.documents.map { doc in
            let d = doc.data()
            let ts = d["timestamp"] ?? d["sentAt"] ?? d["createdAt"]
            let epochMs: TimeInterval = {
                if let t = ts as? Timestamp { return t.dateValue().timeIntervalSince1970 * 1000 }
                if let n = ts as? NSNumber { return n.doubleValue }
                return 0
            }()
            return CrmEmailLog(
                id: (d["id"] as? String) ?? doc.documentID,
                clientId: (d["clientId"] as? String) ?? "",
                clientName: (d["clientName"] as? String) ?? "",
                recipientEmail: (d["recipientEmail"] as? String) ?? (d["email"] as? String) ?? "",
                subject: (d["subject"] as? String) ?? "(No Subject)",
                provider: (d["provider"] as? String) ?? "Brevo",
                status: (d["status"] as? String) ?? "sent",
                senderName: (d["senderName"] as? String) ?? "",
                error: (d["error"] as? String) ?? (d["reason"] as? String) ?? "",
                timestamp: formatFirestoreDate(ts),
                timestampEpochMs: epochMs
            )
        }.sorted { $0.timestampEpochMs > $1.timestampEpochMs }
    }

    func loadUsersForAdmin() async throws -> [CrmUser] {
        let snap = try await db.collection("users").getDocuments()
        return snap.documents.compactMap { doc in
            let d = doc.data()
            let role = UserRole.fromRaw(d["role"] as? String) ?? .salesperson
            return CrmUser(
                uid: (d["uid"] as? String) ?? doc.documentID,
                name: (d["name"] as? String) ?? (d["email"] as? String) ?? "Staff",
                email: (d["email"] as? String) ?? "",
                role: role,
                status: (d["status"] as? String) ?? "ACTIVE",
                title: (d["title"] as? String) ?? "",
                branch: (d["branch"] as? String) ?? "Geebung HQ, QLD",
                phone: (d["phone"] as? String) ?? ""
            )
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    func loadSmsCampaignsForSuperAdmin() async throws -> [SmsCampaign] {
        let snap = try await db.collection("smsCampaigns").getDocuments()
        return snap.documents.map { doc in
            let d = doc.data()
            return SmsCampaign(
                id: (d["id"] as? String) ?? doc.documentID,
                name: (d["name"] as? String) ?? "SMS Campaign",
                message: (d["message"] as? String) ?? "",
                status: (d["status"] as? String) ?? "Completed",
                createdAt: formatFirestoreDate(d["createdAt"])
            )
        }
    }

    func loadBirthdayEmailConfigForSuperAdmin() async throws -> BirthdayEmailConfig {
        let snap = try await db.collection("birthdayEmailSettings").document("default").getDocument()
        guard let d = snap.data() else { return BirthdayEmailConfig() }
        return BirthdayEmailConfig(
            enabled: (d["enabled"] as? Bool) ?? false,
            subject: (d["subject"] as? String) ?? "Happy Birthday from Silver Ray Realty!",
            senderName: (d["senderName"] as? String) ?? "Silver Ray Realty Australia",
            senderEmail: (d["senderEmail"] as? String) ?? "noreply@updates.silverray.com.au",
            provider: (d["provider"] as? String) ?? "Brevo"
        )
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
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: jsonObject)

        let session = URLSession(configuration: .default, delegate: PostRedirectPreservingDelegate(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        let httpResp = response as? HTTPURLResponse
        let statusCode = httpResp?.statusCode ?? 0
        let contentType = (httpResp?.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        let text = String(data: data, encoding: .utf8) ?? ""
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if contentType.contains("text/html") ||
            trimmedText.hasPrefix("<!") ||
            trimmedText.hasPrefix("<html") ||
            trimmedText.hasPrefix("<script") ||
            trimmedText.hasPrefix("(function") {
            throw CRMServiceError.message("CRM web URL returned an HTML web page instead of a JSON API response.")
        }
        let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        guard (200...299).contains(statusCode), let parsed else {
            let errMsg = (parsed?["error"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? (parsed?["message"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? "HTTP \(statusCode) (\(summarizeHttpError(text)))"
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

    private func stripRemainingQuotaText(_ raw: String, settings: CrmEmailSettings) -> String {
        let usesUpdatesDomain = settings.senderEmail
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .hasSuffix("@updates.silverray.com.au")
        guard settings.hideRemainingEmailQuota || usesUpdatesDomain else { return raw }
        var out = raw
        let patterns = [
            #"(?i)\b\d+\s*/\s*\d+\s*sent\b"#,
            #"(?i)\b\d+\s*(?:emails?\s+)?remaining(?:\s+today)?\b"#,
            #"\(\s*\)"#,
            #"\s*[·|•\-–—]\s*(?=[·|•\-–—]|$)"#,
            #"^\s*[·|•\-–—]\s*"#,
            #"\s{2,}"#
        ]
        for (idx, pattern) in patterns.enumerated() {
            let replacement = idx == patterns.count - 1 ? " " : ""
            out = out.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        let trimSet = CharacterSet(charactersIn: " .·|-")
        let cleaned = out.trimmingCharacters(in: trimSet)
        if cleaned.isEmpty { return "" }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(".") ? "\(cleaned)." : cleaned
    }

    private func summarizeHttpError(_ raw: String) -> String {
        let stripped = raw
            .replacingOccurrences(of: #"<[^>]*>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if stripped.isEmpty { return "Empty or unreachable response" }
        return stripped.count > 120 ? "\(stripped.prefix(120))..." : stripped
    }
}

private final class PostRedirectPreservingDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let original = task.originalRequest,
              original.httpMethod == "POST",
              (301...308).contains(response.statusCode),
              let targetUrl = request.url else {
            completionHandler(request)
            return
        }
        var redirected = original
        redirected.url = targetUrl
        if targetUrl.host?.lowercased() != original.url?.host?.lowercased() {
            redirected.setValue(nil, forHTTPHeaderField: "Authorization")
        }
        completionHandler(redirected)
    }
}
