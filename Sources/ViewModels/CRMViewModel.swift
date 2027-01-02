import Foundation
import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import UIKit

@MainActor
final class CRMViewModel: ObservableObject {
    @Published var currentUser: CrmUser? = nil
    @Published var clients: [CrmClient] = []
    @Published var leads: [CrmLead] = []
    @Published var tasks: [CrmTask] = []
    @Published var emailLogs: [CrmEmailLog] = []
    @Published var staffMembers: [CrmUser] = []
    @Published var smsCampaigns: [SmsCampaign] = []
    @Published var birthdayEmailConfig: BirthdayEmailConfig = BirthdayEmailConfig()
    @Published var emailTemplates: [EmailTemplate] = []
    @Published var smsTemplates: [SmsTemplate] = []
    @Published var emailSettings: CrmEmailSettings = CrmEmailSettings()
    @Published var isLoading: Bool = false
    @Published var isCheckingCloudSmtp: Bool = false
    @Published var isUploadingImage: Bool = false
    @Published var isSavingSignature: Bool = false
    @Published var errorMessage: String? = nil
    @Published var warningBanner: String? = nil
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
            errorMessage = "Missing Cloud Sync iOS client configuration."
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

            let leadsList = (try? await repository.loadScopedLeads(user: user)) ?? []
            let tasksList = (try? await repository.loadScopedTasks(user: user)) ?? []
            let logsList = (try? await repository.loadEmailSendLogs(user: user)) ?? []
            let staffList = user.role.isAdminOrHigher
                ? ((try? await repository.loadUsersForAdmin()) ?? [])
                : []

            var smsList: [SmsTemplate] = []
            var smsCampaignList: [SmsCampaign] = []
            var bdayConfig = BirthdayEmailConfig()
            var loadedSettings = CrmEmailSettings(
                smtpConfigured: !sessionBrevoApiKey.isEmpty || !sessionSmtpPassword.isEmpty,
                apiBaseUrl: repository.getSavedApiBaseUrl(),
                hasBrevoApiKey: sessionBrevoApiKey.lowercased().hasPrefix("xkeysib-"),
                hasSmtpPassword: !sessionSmtpPassword.isEmpty
            )
            let isSuper = user.role.isSuperAdmin
            if isSuper {
                smsList = (try? await repository.loadSmsTemplatesForSuperAdmin()) ?? []
                smsCampaignList = (try? await repository.loadSmsCampaignsForSuperAdmin()) ?? []
                if let cfg = try? await repository.loadBirthdayEmailConfigForSuperAdmin() {
                    bdayConfig = cfg
                }
            }
            if let secrets = try? await repository.loadBrevoSecretsForSuperAdmin(allowCollectionScan: isSuper) {
                if !secrets.brevoApiKey.isEmpty { sessionBrevoApiKey = secrets.brevoApiKey }
                if !secrets.smtpPassword.isEmpty { sessionSmtpPassword = secrets.smtpPassword }
            }
            if let fsSettings = try? await repository.loadEmailSettingsForSuperAdmin(allowCollectionScan: isSuper) {
                loadedSettings = fsSettings
            }
            let hasApiKey = sessionBrevoApiKey.lowercased().hasPrefix("xkeysib-") || loadedSettings.hasBrevoApiKey
            let hasSmtpPass = !sessionSmtpPassword.isEmpty || loadedSettings.hasSmtpPassword
            loadedSettings.hasBrevoApiKey = hasApiKey
            loadedSettings.hasSmtpPassword = hasSmtpPass
            loadedSettings.smtpConfigured = hasApiKey || hasSmtpPass || loadedSettings.smtpConfigured
            if loadedSettings.storedKeyMasked.isEmpty {
                if !sessionSmtpPassword.isEmpty {
                    loadedSettings.storedKeyMasked = CRMRepository.maskKey(sessionSmtpPassword)
                } else if !sessionBrevoApiKey.isEmpty {
                    loadedSettings.storedKeyMasked = CRMRepository.maskKey(sessionBrevoApiKey)
                }
            }

            clients = clientsList
            leads = leadsList
            tasks = tasksList
            emailLogs = logsList
            staffMembers = staffList
            emailTemplates = templatesList
            smsTemplates = smsList
            smsCampaigns = smsCampaignList
            birthdayEmailConfig = bdayConfig
            emailSettings = loadedSettings
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = "Cloud sync error: \(error.localizedDescription)"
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
                statusBanner = "Saved \(saved.fullName) to Cloud Database (silverraycrm)."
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
                let saved = try await repository.upsertEmailTemplate(template, actor: user)
                if !sessionBrevoApiKey.isEmpty {
                    try? await repository.syncTemplateToBrevo(
                        apiKey: sessionBrevoApiKey,
                        template: saved,
                        settings: emailSettings
                    )
                }
                await refreshAllData(for: user)
                statusBanner = "Email template saved and synced to Cloud Database."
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
        externalRecipients: [ExternalEmailRecipient] = [],
        subject: String,
        htmlBody: String,
        isMarketing: Bool,
        provider: String
    ) {
        guard let fbUser = Auth.auth().currentUser, let user = currentUser else { return }
        Task {
            isLoading = true
            errorMessage = nil
            warningBanner = nil
            statusBanner = nil
            do {
                let token = try await fbUser.getIDToken()
                var activeSettings = emailSettings
                if sessionBrevoApiKey.isEmpty || sessionSmtpPassword.isEmpty {
                    let isSuper = user.role.isSuperAdmin
                    if let secrets = try? await repository.loadBrevoSecretsForSuperAdmin(allowCollectionScan: isSuper) {
                        if !secrets.brevoApiKey.isEmpty { sessionBrevoApiKey = secrets.brevoApiKey }
                        if !secrets.smtpPassword.isEmpty { sessionSmtpPassword = secrets.smtpPassword }
                    }
                    if let refreshed = try? await repository.loadEmailSettingsForSuperAdmin(allowCollectionScan: isSuper) {
                        activeSettings = refreshed
                        emailSettings = refreshed
                    }
                }
                let outcome = try await repository.sendEmailViaServer(
                    idToken: token,
                    senderUser: user,
                    recipients: recipients,
                    externalRecipients: externalRecipients,
                    subject: subject,
                    htmlBody: htmlBody,
                    isMarketing: isMarketing,
                    provider: provider,
                    settings: activeSettings,
                    sessionSecret: sessionBrevoApiKey,
                    sessionSmtpPassword: sessionSmtpPassword
                )
                isLoading = false
                if outcome.isAllSkippedWarning {
                    warningBanner = outcome.message
                } else {
                    statusBanner = outcome.message
                    if outcome.skippedCount > 0 && !outcome.skipReasons.isEmpty {
                        let summary = outcome.skipReasons.prefix(2).joined(separator: "; ")
                        warningBanner = "Skipped \(outcome.skippedCount): \(summary)"
                    }
                }
                emailLogs = (try? await repository.loadEmailSendLogs(user: user)) ?? emailLogs
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func saveEmailSignature(html: String, enabled: Bool) {
        guard let user = currentUser else { return }
        guard user.role.isSuperAdmin else {
            errorMessage = "Only Super Admin can update the email signature."
            return
        }
        Task {
            isSavingSignature = true
            errorMessage = nil
            warningBanner = nil
            statusBanner = nil
            do {
                try await repository.saveEmailSignature(actor: user, html: html, enabled: enabled)
                emailSettings.emailSignatureHtml = html
                emailSettings.emailSignatureEnabled = enabled
                isSavingSignature = false
                statusBanner = "Email signature saved and synced to Cloud Database."
            } catch {
                isSavingSignature = false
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
        Task {
            isLoading = true
            errorMessage = nil
            statusBanner = nil
            do {
                if cleanSecret.isEmpty && (sessionBrevoApiKey.isEmpty || sessionSmtpPassword.isEmpty) {
                    if let secrets = try? await repository.loadBrevoSecretsForSuperAdmin() {
                        if !secrets.brevoApiKey.isEmpty { sessionBrevoApiKey = secrets.brevoApiKey }
                        if !secrets.smtpPassword.isEmpty { sessionSmtpPassword = secrets.smtpPassword }
                    }
                }
                let refreshedSecret = !cleanSecret.isEmpty ? cleanSecret : (!sessionSmtpPassword.isEmpty ? sessionSmtpPassword : sessionBrevoApiKey)
                let token = try await fbUser.getIDToken()
                let msg = try await repository.testSmtpConnection(
                    idToken: token,
                    settings: settings,
                    smtpPassword: refreshedSecret,
                    testRecipient: testRecipient,
                    storedBrevoApiKey: sessionBrevoApiKey,
                    storedSmtpPassword: sessionSmtpPassword
                )
                isLoading = false
                statusBanner = msg
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    func checkBrevoInCloud() {
        guard let user = currentUser, user.role.isSuperAdmin else { return }
        Task {
            isCheckingCloudSmtp = true
            errorMessage = nil
            statusBanner = nil
            do {
                let secrets = try await repository.loadBrevoSecretsForSuperAdmin()
                if !secrets.brevoApiKey.isEmpty { sessionBrevoApiKey = secrets.brevoApiKey }
                if !secrets.smtpPassword.isEmpty { sessionSmtpPassword = secrets.smtpPassword }
                let refreshed = try await repository.loadEmailSettingsForSuperAdmin()
                emailSettings = refreshed
                isCheckingCloudSmtp = false
                if refreshed.smtpConfigured {
                    let keyInfo = refreshed.storedKeyMasked.isEmpty ? "Configured" : refreshed.storedKeyMasked
                    let src = refreshed.storedKeySource.isEmpty ? "crmSettings/default" : refreshed.storedKeySource
                    statusBanner = "Cloud Sync Ready: \(keyInfo) found in \(src)."
                } else {
                    errorMessage = "No Brevo SMTP/API key found in silverraycrm (crmSettings/default or crmSecrets/brevo)."
                }
            } catch {
                isCheckingCloudSmtp = false
                errorMessage = "Cloud check failed: \(error.localizedDescription)"
            }
        }
    }

    func toggleTaskCompletion(_ task: CrmTask) {
        guard let user = currentUser else { return }
        Task {
            do {
                try await repository.toggleTaskCompletion(task)
                tasks = (try? await repository.loadScopedTasks(user: user)) ?? tasks
            } catch {
                errorMessage = "Could not update task: \(error.localizedDescription)"
            }
        }
    }

    func clearNotices() {
        errorMessage = nil
        warningBanner = nil
        statusBanner = nil
    }

    func signOut() {
        sessionBrevoApiKey = ""
        sessionSmtpPassword = ""
        try? Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
        currentUser = nil
        clients = []
        leads = []
        tasks = []
        emailLogs = []
        staffMembers = []
        smsCampaigns = []
        birthdayEmailConfig = BirthdayEmailConfig()
        emailTemplates = []
        smsTemplates = []
        emailSettings = CrmEmailSettings()
        errorMessage = nil
        warningBanner = nil
        statusBanner = nil
    }
}