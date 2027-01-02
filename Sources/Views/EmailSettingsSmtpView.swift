import SwiftUI

struct EmailSettingsSmtpView: View {
    @EnvironmentObject private var vm: CRMViewModel
    let superAdminEmail: String

    @State private var form: CrmEmailSettings = CrmEmailSettings()
    @State private var smtpPortText: String = "587"
    @State private var smtpPassword: String = ""
    @State private var testRecipient: String = ""

    var body: some View {
        GeometryReader { geo in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 12) {
                    cloudSyncStatusCard

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text("Default Provider: Brevo")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(BrandTheme.slateInk)
                                .lineLimit(1)
                            Spacer()
                            Button("Load Brevo Defaults") {
                                form.emailProvider = "Brevo"
                                form.smtpHost = "smtp-relay.brevo.com"
                                form.smtpPort = 587
                                form.smtpSecure = false
                                form.smtpUser = "c52c87001@smtp-brevo.com"
                                form.senderName = EmailContentFormatter.enforcedSenderName
                                form.senderEmail = EmailContentFormatter.enforcedSenderEmail
                                form.replyToEmail = EmailContentFormatter.defaultCompanyEmail
                                form.companyPhone = EmailContentFormatter.defaultCompanyPhone
                                form.companyEmail = EmailContentFormatter.defaultCompanyEmail
                                form.companyAddress = EmailContentFormatter.defaultCompanyAddress
                                smtpPortText = "587"
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundColor(BrandTheme.tealDeep)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(BrandTheme.aquaLight)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }

                        labeledField("Silver Ray CRM Server URL", text: $form.apiBaseUrl, keyboard: .URL)
                        labeledField("SMTP Server", text: $form.smtpHost, keyboard: .URL)

                        HStack(spacing: 8) {
                            labeledField("Port (587 / 465)", text: $smtpPortText, keyboard: .numberPad)
                                .onChange(of: smtpPortText) { raw in
                                    let digits = raw.filter { $0.isNumber }
                                    if digits != raw { smtpPortText = digits }
                                    let port = Int(digits) ?? 587
                                    form.smtpPort = port
                                    form.smtpSecure = (port == 465)
                                }
                                .frame(width: 118)
                            labeledField("SMTP Login", text: $form.smtpUser, keyboard: .emailAddress)
                        }

                        Toggle(isOn: $form.smtpSecure) {
                            Text(form.smtpSecure ? "SSL / Implicit TLS (Port 465)" : "STARTTLS (Port 587 Recommended)")
                                .font(.subheadline)
                                .foregroundColor(BrandTheme.tealDeep)
                        }
                        .tint(BrandTheme.tealPrimary)
                        .onChange(of: form.smtpSecure) { sec in
                            let port = sec ? 465 : 587
                            form.smtpPort = port
                            smtpPortText = String(port)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Brevo SMTP Key (xsmtpsib-) or API Key (xkeysib-)")
                                .font(.caption.weight(.medium))
                                .foregroundColor(BrandTheme.slateMuted)
                            SecureField(
                                "",
                                text: $smtpPassword,
                                prompt: Text(
                                    vm.emailSettings.smtpConfigured
                                        ? "Saved in Cloud Sync & active (leave blank to keep)"
                                        : "xsmtpsib-... or xkeysib-..."
                                ).foregroundColor(BrandTheme.slateMuted)
                            )
                            .foregroundColor(BrandTheme.slateInk)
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
                            Text("Brevo v3 REST API key (xkeysib-...) active in Cloud Sync.")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(BrandTheme.emeraldAccent)
                        }
                        if vm.emailSettings.hasSmtpPassword {
                            Text("Brevo SMTP relay key (xsmtpsib-...) active in Cloud Sync.")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(BrandTheme.emeraldAccent)
                        }

                        readOnlyField("Enforced Sender Display Name", value: EmailContentFormatter.enforcedSenderName)
                        readOnlyField("Enforced From Email Address", value: EmailContentFormatter.enforcedSenderEmail)
                        labeledField("Reply-To Email Address", text: $form.replyToEmail, keyboard: .emailAddress)
                        HStack(spacing: 8) {
                            labeledField("Default Phone", text: $form.companyPhone, keyboard: .phonePad)
                            labeledField("Default Email", text: $form.companyEmail, keyboard: .emailAddress)
                        }
                        labeledField("Default Agency Address", text: $form.companyAddress)

                        Button {
                            var enforcedForm = form
                            enforcedForm.senderName = EmailContentFormatter.enforcedSenderName
                            enforcedForm.senderEmail = EmailContentFormatter.enforcedSenderEmail
                            enforcedForm.hideRemainingEmailQuota = true
                            vm.applyEmailSmtpSettings(enforcedForm, smtpPassword: smtpPassword)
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
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .brandCard()

                    emailSignatureCard

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Verify & Send Test Email")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(BrandTheme.slateInk)

                        labeledField("Test SMTP Recipient Email", text: $testRecipient, keyboard: .emailAddress)

                        Button {
                            vm.testSmtpConnection(form, smtpPassword: smtpPassword, testRecipient: testRecipient)
                        } label: {
                            Text("Test SMTP Connection & Send Test Email")
                                .fontWeight(.semibold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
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
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .brandCard()
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 28)
                .frame(width: max(0, geo.size.width), alignment: .leading)
            }
            .clipped()
            .background(BrandTheme.windowBg)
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

    private var cloudSyncStatusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "server.rack")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(BrandTheme.tealDeep)
                    .frame(width: 36, height: 36)
                    .background(BrandTheme.aquaLight)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Super Admin Default Brevo SMTP Configuration")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(BrandTheme.slateInk)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(vm.emailSettings.smtpConfigured ? "Saved in Cloud Sync · Ready" : "Cloud Sync Not Detected")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(vm.emailSettings.smtpConfigured ? BrandTheme.emeraldAccent : BrandTheme.errorCrimson)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(vm.emailSettings.smtpConfigured ? BrandTheme.successContainer : BrandTheme.errorContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }

            Text("All CRM, campaign, and automatic birthday emails route through Brevo (smtp-relay.brevo.com · Port 587 STARTTLS). Settings sync automatically across Web, iOS, and Android.")
                .font(.caption)
                .foregroundColor(BrandTheme.slateMid)
                .fixedSize(horizontal: false, vertical: true)

            Text("Web Brevo Relay Active: Both xsmtpsib- SMTP keys (via PHP relay on port 587) and xkeysib- v3 API keys (over HTTPS) are supported directly on silverray.com.au/crm.")
                .font(.caption)
                .foregroundColor(BrandTheme.tealDeep)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandTheme.aquaLight.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandTheme.tealPrimary.opacity(0.25), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("silverrayrealtyweb / silverraycrm / crmSettings/default")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(BrandTheme.slateInk)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(BrandTheme.windowBg)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Spacer(minLength: 4)
                }

                HStack(spacing: 8) {
                    Text(vm.emailSettings.smtpConfigured ? "Key Saved in Cloud" : "No Key Detected")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(vm.emailSettings.smtpConfigured ? BrandTheme.emeraldAccent : BrandTheme.errorCrimson)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(vm.emailSettings.smtpConfigured ? BrandTheme.successContainer : BrandTheme.errorContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Spacer()

                    Button {
                        vm.checkBrevoInCloud()
                    } label: {
                        HStack(spacing: 5) {
                            if vm.isCheckingCloudSmtp {
                                ProgressView()
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.caption.weight(.semibold))
                            }
                            Text("Check Brevo in Cloud")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundColor(BrandTheme.slateInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(BrandTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(BrandTheme.mintBorder, lineWidth: 1)
                        )
                    }
                    .disabled(vm.isCheckingCloudSmtp || vm.isLoading)
                }

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    statusRow(
                        label: "Stored Key",
                        value: vm.emailSettings.storedKeyMasked.isEmpty
                            ? (vm.emailSettings.smtpConfigured ? "Configured in Cloud" : "Not configured")
                            : vm.emailSettings.storedKeyMasked
                    )
                    statusRow(label: "Server", value: "\(vm.emailSettings.smtpHost):\(vm.emailSettings.smtpPort)")
                    statusRow(label: "From", value: vm.emailSettings.senderEmail)
                    if !vm.emailSettings.storedKeySource.isEmpty {
                        statusRow(label: "Sync Source", value: vm.emailSettings.storedKeySource)
                    }
                    if !vm.emailSettings.lastSyncedAt.isEmpty {
                        statusRow(label: "Last Synced", value: vm.emailSettings.lastSyncedAt)
                    }
                }
            }
            .padding(10)
            .background(BrandTheme.windowBg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(BrandTheme.mintBorder, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private func statusRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("\(label):")
                .font(.caption.weight(.medium))
                .foregroundColor(BrandTheme.slateMuted)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundColor(BrandTheme.slateInk)
                .lineLimit(2)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }

    private var emailSignatureCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Email Signature (Cloud Synced)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(BrandTheme.slateInk)
                Spacer()
                Button("Load Default") {
                    form.emailSignatureHtml = EmailContentFormatter.defaultProfessionalSignatureHtml(
                        companyName: form.companyName,
                        companyAddress: form.companyAddress,
                        companyPhone: form.companyPhone,
                        companyEmail: form.companyEmail
                    )
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(BrandTheme.tealDeep)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(BrandTheme.aquaLight)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            Toggle(isOn: $form.emailSignatureEnabled) {
                Text("Include Signature by Default in Send Email")
                    .font(.subheadline)
                    .foregroundColor(BrandTheme.slateInk)
            }
            .tint(BrandTheme.tealPrimary)

            Text("Supports {{salespersonName}} for dynamic agent name in the signature body.")
                .font(.caption2)
                .foregroundColor(BrandTheme.slateMuted)

            TextEditor(text: $form.emailSignatureHtml)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(BrandTheme.slateInk)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 110)
                .padding(8)
                .background(BrandTheme.windowBg)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandTheme.mintBorder, lineWidth: 1)
                )

            Button {
                vm.saveEmailSignature(
                    html: form.emailSignatureHtml,
                    enabled: form.emailSignatureEnabled
                )
            } label: {
                Text(vm.isSavingSignature ? "Saving Signature..." : "Save Email Signature")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(vm.isSavingSignature ? BrandTheme.tealMuted : BrandTheme.slateInk)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .disabled(vm.isSavingSignature)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private func readOnlyField(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundColor(BrandTheme.slateMuted)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundColor(BrandTheme.slateMid)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandTheme.windowBg.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandTheme.mintBorder, lineWidth: 1)
                )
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
                .lineLimit(1)
            TextField(
                "",
                text: text,
                prompt: Text(title).foregroundColor(BrandTheme.slateMuted)
            )
            .foregroundColor(BrandTheme.slateInk)
            .keyboardType(keyboard)
            .textInputAutocapitalization(keyboard == .default ? .words : .never)
            .autocorrectionDisabled(keyboard != .default)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BrandTheme.windowBg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(BrandTheme.mintBorder, lineWidth: 1)
            )
        }
    }
}
