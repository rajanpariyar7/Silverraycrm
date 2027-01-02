import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @State private var smtpForm = CrmEmailSettings()
    @State private var smtpPassword = ""
    @State private var testRecipient = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Signed-In Account") {
                    HStack {
                        Image("SilverRayLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 36)
                        Spacer()
                        Text(vm.currentUser.role.displayLabel.uppercased())
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(SilverRayTheme.aquaMint)
                            .foregroundStyle(SilverRayTheme.inkBlack)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    LabeledContent("Staff", value: vm.currentUser.name)
                    LabeledContent("Title", value: vm.currentUser.title)
                    LabeledContent("Email", value: vm.currentUser.email)
                    LabeledContent("Branch", value: vm.currentUser.branch)
                    LabeledContent("Database", value: "silverraycrm (silverrayrealtyweb)")
                }

                if vm.currentUser.role.isSuperAdmin {
                    Section("Brevo SMTP Settings (Auto-Synced with Web & Android)") {
                        TextField("CRM API Base URL", text: $vm.crmApiBaseUrl)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("SMTP Host", text: $smtpForm.smtpHost)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Toggle("SSL / TLS (Port 465 instead of 587)", isOn: Binding(
                            get: { smtpForm.smtpSecure },
                            set: { sec in
                                smtpForm.smtpSecure = sec
                                smtpForm.smtpPort = sec ? 465 : 587
                            }
                        ))
                        LabeledContent("SMTP Port", value: "\(smtpForm.smtpPort)")
                        TextField("SMTP Login", text: $smtpForm.smtpUser)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField(
                            vm.emailSettings.smtpConfigured
                                ? "Brevo Key Saved in Firestore (leave blank to keep)"
                                : "Brevo API / SMTP Key (xkeysib- or xsmtpsib-)",
                            text: $smtpPassword
                        )
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Text(
                            vm.emailSettings.smtpConfigured
                                ? "Brevo API/SMTP key synced in Firestore (used by Web, Android & iOS)."
                                : "Paste a Brevo v3 API key (xkeysib-...) for direct HTTPS delivery or an SMTP key (xsmtpsib-...)."
                        )
                        .font(.caption)
                        .foregroundStyle(vm.emailSettings.smtpConfigured ? SilverRayTheme.deepTeal : .secondary)
                        TextField("Sender Name", text: $smtpForm.senderName)
                        TextField("From Email", text: $smtpForm.senderEmail)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                        TextField("Reply-To Email", text: $smtpForm.replyToEmail)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)

                        Button {
                            Task {
                                await vm.applyBrevoSmtpSettings(smtpForm, smtpPassword: smtpPassword)
                                smtpPassword = ""
                            }
                        } label: {
                            Label("Apply & Sync Brevo Settings", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(SilverRayTheme.deepTeal)
                        .disabled(vm.isLoading)

                        TextField("Test Recipient Email", text: $testRecipient)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)

                        Button {
                            let target = testRecipient.isEmpty ? vm.currentUser.email : testRecipient
                            Task {
                                await vm.testBrevoSmtpConnection(smtpForm, smtpPassword: smtpPassword, testRecipient: target)
                            }
                        } label: {
                            Label("Test Brevo SMTP Connection", systemImage: "paperplane.fill")
                        }
                        .foregroundStyle(SilverRayTheme.inkBlack)
                        .disabled(vm.isLoading)
                    }
                }

                Section("Google Sheets Two-Way Sync") {
                    TextField("Google Sheet URL / ID", text: $vm.googleSheetUrl)
                        .textInputAutocapitalization(.never)
                    TextField("Tab Name", text: $vm.sheetTabName)
                    Button {
                        Task { await vm.pushToGoogleSheets() }
                    } label: {
                        Label("Push CRM → Google Sheet", systemImage: "arrow.up.doc.fill")
                    }
                    .foregroundStyle(SilverRayTheme.deepTeal)
                }

                Section("Session") {
                    Button(role: .destructive) {
                        vm.signOut()
                    } label: {
                        Label("Logout of Silver Ray CRM", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                smtpForm = vm.emailSettings
                if testRecipient.isEmpty {
                    testRecipient = vm.currentUser.email
                }
            }
            .onChange(of: vm.emailSettings) { synced in
                smtpForm = synced
            }
        }
    }
}
