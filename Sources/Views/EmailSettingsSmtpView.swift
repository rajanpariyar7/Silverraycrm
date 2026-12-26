import SwiftUI

struct EmailSettingsSmtpView: View {
    @EnvironmentObject private var vm: CRMViewModel
    let superAdminEmail: String

    @State private var form: CrmEmailSettings = CrmEmailSettings()
    @State private var smtpPortText: String = "587"
    @State private var smtpPassword: String = ""
    @State private var testRecipient: String = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Super Admin Email & SMTP Settings")
                    .font(.headline)
                    .foregroundColor(BrandTheme.slateInk)

                Text("Stores email settings and Brevo credentials securely in Firebase (crmSettings & crmSecrets) and syncs with the CRM server — zero API keys in the IPA.")
                    .font(.caption)
                    .foregroundColor(BrandTheme.slateMuted)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Default Provider: Brevo")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(BrandTheme.slateInk)
                        Spacer()
                        Button("Load Brevo Defaults") {
                            form.emailProvider = "Brevo"
                            form.smtpHost = "smtp-relay.brevo.com"
                            form.smtpPort = 587
                            form.smtpSecure = false
                            form.smtpUser = "c52c87001@smtp-brevo.com"
                            form.senderName = "Silver Ray Realty Australia"
                            form.senderEmail = "noreply@updates.silverray.com.au"
                            form.replyToEmail = "info@silverray.com.au"
                            smtpPortText = "587"
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(BrandTheme.tealDeep)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(BrandTheme.aquaLight)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    labeledField("Silver Ray CRM - React Server URL", text: $form.apiBaseUrl, keyboard: .URL)
                    labeledField("SMTP Host (smtp-relay.brevo.com)", text: $form.smtpHost, keyboard: .URL)

                    HStack(spacing: 8) {
                        labeledField("Port (587 / 465)", text: $smtpPortText, keyboard: .numberPad)
                            .onChange(of: smtpPortText) { raw in
                                let digits = raw.filter { $0.isNumber }
                                if digits != raw { smtpPortText = digits }
                                let port = Int(digits) ?? 587
                                form.smtpPort = port
                                form.smtpSecure = (port == 465)
                            }
                            .frame(maxWidth: 130)
                        labeledField("SMTP Username", text: $form.smtpUser, keyboard: .emailAddress)
                    }

                    Toggle(form.smtpSecure ? "SSL / Implicit TLS (Port 465)" : "STARTTLS (Port 587 Recommended)", isOn: $form.smtpSecure)
                        .font(.subheadline)
                        .foregroundColor(BrandTheme.tealDeep)
                        .onChange(of: form.smtpSecure) { sec in
                            let port = sec ? 465 : 587
                            form.smtpPort = port
                            smtpPortText = String(port)
                        }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Brevo SMTP Password (xsmtpsib-...) or API Key (xkeysib-...)")
                            .font(.caption.weight(.medium))
                            .foregroundColor(BrandTheme.slateMuted)
                        SecureField(
                            vm.emailSettings.smtpConfigured ? "Saved in Firebase (leave blank to keep)" : "xsmtpsib-... or xkeysib-...",
                            text: $smtpPassword
                        )
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(10)
                            .background(BrandTheme.windowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(BrandTheme.mintBorder, lineWidth: 1)
                            )
                    }

                    if vm.emailSettings.hasBrevoApiKey {
                        Text("Brevo REST API key (xkeysib-...) saved in Firebase.")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(BrandTheme.emeraldAccent)
                    }
                    if vm.emailSettings.hasSmtpPassword {
                        Text("Brevo SMTP relay password (xsmtpsib-...) saved in Firebase.")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(BrandTheme.emeraldAccent)
                    }

                    labeledField("Sender Display Name", text: $form.senderName)
                    labeledField("From Email Address", text: $form.senderEmail, keyboard: .emailAddress)
                    labeledField("Reply-To Email Address", text: $form.replyToEmail, keyboard: .emailAddress)

                    Button {
                        vm.applyEmailSmtpSettings(form, smtpPassword: smtpPassword)
                    } label: {
                        Text("Apply Email & SMTP Settings")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(vm.isLoading ? BrandTheme.tealMuted : BrandTheme.tealPrimary)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(vm.isLoading)
                }
                .brandCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Verify & Send Test Email")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(BrandTheme.slateInk)

                    labeledField("Test Recipient Email", text: $testRecipient, keyboard: .emailAddress)

                    Button {
                        vm.testSmtpConnection(form, smtpPassword: smtpPassword, testRecipient: testRecipient)
                    } label: {
                        Text("Test SMTP Connection & Send Test Email")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .foregroundColor(BrandTheme.tealDeep)
                            .background(BrandTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(BrandTheme.tealPrimary, lineWidth: 1)
                            )
                    }
                    .disabled(vm.isLoading || !testRecipient.contains("@"))
                }
                .brandCard()
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
        .onAppear {
            form = vm.emailSettings
            smtpPortText = String(vm.emailSettings.smtpPort)
            if testRecipient.isEmpty {
                testRecipient = superAdminEmail
            }
        }
        .onChange(of: vm.emailSettings) { updated in
            form = updated
            smtpPortText = String(updated.smtpPort)
        }
    }

    private func labeledField(
        _ title: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundColor(BrandTheme.slateMuted)
            TextField(title, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(keyboard == .default ? .words : .never)
                .autocorrectionDisabled(keyboard != .default)
                .padding(10)
                .background(BrandTheme.windowBg)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandTheme.mintBorder, lineWidth: 1)
                )
        }
    }
}
