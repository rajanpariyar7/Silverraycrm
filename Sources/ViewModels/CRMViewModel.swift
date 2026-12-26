import Foundation
import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import UIKit

@MainActor
final class CRMViewModel: ObservableObject {
    @Published var currentUser: CrmUser? = nil
    @Published var clients: [CrmClient] = []
    @Published var emailTemplates: [EmailTemplate] = []
    @Published var smsTemplates: [SmsTemplate] = []
    @Published var emailSettings: CrmEmailSettings = CrmEmailSettings()
    @Published var isLoading: Bool = false
    @Published var isUploadingImage: Bool = false
    @Published var errorMessage: String? = nil
    @Published var statusBanner: String? = nil

    private let repository = CRMRepository()
    private var sessionBrevoApiKey: String = ""
    private var sessionSmtpPassword: String = ""

    init() {
        Task {
            await bootstrapSessionIfNeeded()
        }
    }

    func bootstrapSessionIfNeeded() async {
        guard let fbUser = Auth.auth().currentUser else { return }
        await authenticateFirebaseUser(fbUser, isFreshLogin: false)
    }

    func signInWithEmail(_ email: String, _ password: String) {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanEmail.isEmpty, !password.isEmpty else {
            errorMessage = "Please enter both email and password."
            return
        }
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                let authResult = try await Auth.auth().signIn(withEmail: cleanEmail, password: password)
                await authenticateFirebaseUser(authResult.user, isFreshLogin: true)
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func sendPasswordReset(_ email: String) {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanEmail.contains("@") else {
            errorMessage = "Enter your staff email address first to receive a password reset link."
            return
        }
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                try await Auth.auth().sendPasswordReset(withEmail: cleanEmail)
                isLoading = false
                statusBanner = "Password reset link sent to \(cleanEmail)."
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func signInWithGoogle() {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = "Missing Firebase iOS GoogleService-Info.plist clientID."
            return
        }
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootVC = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            errorMessage = "Unable to find active iOS window for Google Sign-In."
            return
        }

        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                let config = GIDConfiguration(clientID: clientID)
                GIDSignIn.sharedInstance.configuration = config
                let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootVC)
                guard let idToken = result.user.idToken?.tokenString else {
                    throw CRMServiceError.message("Google Sign-In did not return an ID token.")
                }
                let credential = GoogleAuthProvider.credential(
                    withIDToken: idToken,
                    accessToken: result.user.accessToken.tokenString
                )
                let authResult = try await Auth.auth().signIn(with: credential)
                await authenticateFirebaseUser(authResult.user, isFreshLogin: true)
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func authenticateFirebaseUser(_ fbUser: User, isFreshLogin: Bool) async {
        isLoading = true
        do {
            let resolved = try await repository.resolveApprovedUser(firebaseUser: fbUser)
            currentUser = resolved
            await refreshAllData(for: resolved)
            if isFreshLogin {
                statusBanner = "Welcome, \(resolved.name) (\(resolved.role.displayLabel))."
            }
        } catch {
            try? Auth.auth().signOut()
            currentUser = nil
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func refreshAllData(for overrideUser: CrmUser? = nil) async {
        guard let user = overrideUser ?? currentUser else { return }
        isLoading = true
        errorMessage = nil
        do {
            async let loadedClients = repository.loadScopedClients(user: user)
            async let loadedTemplates = repository.loadEmailTemplates()
            let (clientsList, templatesList) = try await (loadedClients, loadedTemplates)

            var smsList: [SmsTemplate] = []
            var loadedSettings = CrmEmailSettings(
                smtpConfigured: !sessionBrevoApiKey.isEmpty || !sessionSmtpPassword.isEmpty,
                apiBaseUrl: repository.getSavedApiBaseUrl(),
                hasBrevoApiKey: sessionBrevoApiKey.lowercased().hasPrefix("xkeysib-"),
                hasSmtpPassword: !sessionSmtpPassword.isEmpty
            )
            if user.role.isSuperAdmin {
                smsList = (try? await repository.loadSmsTemplatesForSuperAdmin()) ?? []
                if let secrets = try? await repository.loadBrevoSecretsForSuperAdmin() {
                    if !secrets.brevoApiKey.isEmpty { sessionBrevoApiKey = secrets.brevoApiKey }
                    if !secrets.smtpPassword.isEmpty { sessionSmtpPassword = secrets.smtpPassword }
                }
                if let fsSettings = try? await repository.loadEmailSettingsForSuperAdmin() {
                    loadedSettings = fsSettings
                }
                let hasApiKey = sessionBrevoApiKey.lowercased().hasPrefix("xkeysib-") || loadedSettings.hasBrevoApiKey
                let hasSmtpPass = !sessionSmtpPassword.isEmpty || loadedSettings.hasSmtpPassword
                loadedSettings.hasBrevoApiKey = hasApiKey
                loadedSettings.hasSmtpPassword = hasSmtpPass
                loadedSettings.smtpConfigured = hasApiKey || hasSmtpPass || loadedSettings.smtpConfigured
            }

            clients = clientsList
            emailTemplates = templatesList
            smsTemplates = smsList
            emailSettings = loadedSettings
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = "Firestore sync error: \(error.localizedDescription)"
        }
    }

    func saveClient(_ client: CrmClient) {
        guard let user = currentUser else { return }
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                let saved = try await repository.upsertClient(client, actor: user)
                await refreshAllData(for: user)
                statusBanner = "Saved \(saved.fullName) to Firestore (silverraycrm)."
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func uploadEmailImage(_ data: Data, onUploaded: @escaping (String) -> Void) {
        guard let user = currentUser else { return }
        Task {
            isUploadingImage = true
            errorMessage = nil
            statusBanner = nil
            do {
                let url = try await repository.uploadEmailBannerImage(uid: user.uid, imageData: data)
                isUploadingImage = false
                statusBanner = "Image attached to email."
                onUploaded(url)
            } catch {
                isUploadingImage = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func saveEmailTemplate(_ template: EmailTemplate, onSaved: @escaping () -> Void = {}) {
        guard let user = currentUser else { return }
        guard user.role.isAdminOrHigher else {
            errorMessage = "Only Admin or Super Admin can save email templates."
            return
        }
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                _ = try await repository.upsertEmailTemplate(template, actor: user)
                await refreshAllData(for: user)
                statusBanner = "Email template saved and synced to Firestore."
                onSaved()
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func deleteEmailTemplate(_ templateId: String, onDeleted: @escaping () -> Void = {}) {
        guard let user = currentUser else { return }
        guard user.role.isAdminOrHigher else {
            errorMessage = "Only Admin or Super Admin can delete email templates."
            return
        }
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                try await repository.deleteEmailTemplate(id: templateId)
                await refreshAllData(for: user)
                statusBanner = "Email template removed."
                onDeleted()
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func sendEmail(
        recipients: [CrmClient],
        subject: String,
        htmlBody: String,
        isMarketing: Bool,
        provider: String
    ) {
        guard let fbUser = Auth.auth().currentUser else { return }
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                let token = try await fbUser.getIDToken()
                let msg = try await repository.sendEmailViaServer(
                    idToken: token,
                    recipients: recipients,
                    subject: subject,
                    htmlBody: htmlBody,
                    isMarketing: isMarketing,
                    provider: provider,
                    settings: emailSettings,
                    sessionSecret: sessionBrevoApiKey,
                    hasSmtpPasswordFallback: !sessionSmtpPassword.isEmpty
                )
                isLoading = false
                statusBanner = msg
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func applyEmailSmtpSettings(_ settings: CrmEmailSettings, smtpPassword: String) {
        guard let user = currentUser, let fbUser = Auth.auth().currentUser else { return }
        guard user.role.isSuperAdmin else {
            errorMessage = "Only Super Admin can update Email & SMTP settings."
            return
        }
        let cleanSecret = smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanSecret.lowercased().hasPrefix("xkeysib-") {
            sessionBrevoApiKey = cleanSecret
        } else if !cleanSecret.isEmpty {
            sessionSmtpPassword = cleanSecret
        }
        let existingSecrets = StoredBrevoSecrets(
            brevoApiKey: sessionBrevoApiKey,
            smtpPassword: sessionSmtpPassword,
            apiBaseUrl: settings.apiBaseUrl
        )
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                let token = try await fbUser.getIDToken()
                let msg = try await repository.applyEmailSmtpSettings(
                    idToken: token,
                    actorUid: user.uid,
                    settings: settings,
                    smtpPassword: smtpPassword,
                    existingSecrets: existingSecrets
                )
                var updated = settings
                let hasApiKey = sessionBrevoApiKey.lowercased().hasPrefix("xkeysib-") || settings.hasBrevoApiKey
                let hasSmtpPass = !sessionSmtpPassword.isEmpty || settings.hasSmtpPassword
                updated.hasBrevoApiKey = hasApiKey
                updated.hasSmtpPassword = hasSmtpPass
                updated.smtpConfigured = hasApiKey || hasSmtpPass || settings.smtpConfigured
                emailSettings = updated
                isLoading = false
                statusBanner = msg
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func testSmtpConnection(_ settings: CrmEmailSettings, smtpPassword: String, testRecipient: String) {
        guard let user = currentUser, let fbUser = Auth.auth().currentUser else { return }
        guard user.role.isSuperAdmin else { return }
        let cleanSecret = smtpPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanSecret.lowercased().hasPrefix("xkeysib-") {
            sessionBrevoApiKey = cleanSecret
        } else if !cleanSecret.isEmpty {
            sessionSmtpPassword = cleanSecret
        }
        let effectiveSecret = !cleanSecret.isEmpty ? cleanSecret : (!sessionSmtpPassword.isEmpty ? sessionSmtpPassword : sessionBrevoApiKey)
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                let token = try await fbUser.getIDToken()
                let msg = try await repository.testSmtpConnection(
                    idToken: token,
                    settings: settings,
                    smtpPassword: effectiveSecret,
                    testRecipient: testRecipient,
                    storedBrevoApiKey: sessionBrevoApiKey
                )
                isLoading = false
                statusBanner = msg
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func clearNotices() {
        errorMessage = nil
        statusBanner = nil
    }

    func signOut() {
        sessionBrevoApiKey = ""
        sessionSmtpPassword = ""
        try? Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
        currentUser = nil
        clients = []
        emailTemplates = []
        smsTemplates = []
        emailSettings = CrmEmailSettings()
        errorMessage = nil
        statusBanner = nil
    }
}