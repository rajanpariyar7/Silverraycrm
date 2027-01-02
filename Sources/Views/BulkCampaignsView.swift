import SwiftUI

struct BulkCampaignsView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @State private var mode = 0
    @State private var selectedEmailIdx = 0
    @State private var selectedSmsIdx = 0

    private var eligibleCount: Int {
        vm.visibleClients.filter { $0.marketingConsent }.count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Channel", selection: $mode) {
                        Text("Bulk Email (Brevo / OAuth)").tag(0)
                        Text("Bulk SMS & Offers").tag(1)
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text("Spam Act 2003 Eligible Recipients")
                            .font(.caption)
                            .foregroundStyle(SilverRayTheme.textMuted)
                        Spacer()
                        Text("\(eligibleCount) subscribed")
                            .font(.caption.bold())
                            .foregroundStyle(SilverRayTheme.deepTeal)
                    }
                }

                if mode == 0 && vm.emailTemplates.indices.contains(selectedEmailIdx) {
                    Section("Email Template & Provider") {
                        Picker("Template", selection: $selectedEmailIdx) {
                            ForEach(vm.emailTemplates.indices, id: \.self) { idx in
                                Text("\(vm.emailTemplates[idx].category): \(vm.emailTemplates[idx].name)").tag(idx)
                            }
                        }
                        Picker("Gateway", selection: $vm.selectedEmailProvider) {
                            ForEach(BulkEmailProvider.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        if vm.selectedEmailProvider == .brevo {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Synced Brevo Sender: \(vm.emailSettings.senderName) <\(vm.emailSettings.senderEmail)>")
                                    .font(.caption2.bold())
                                    .foregroundStyle(SilverRayTheme.deepTeal)
                                Text("Relay: \(vm.emailSettings.smtpHost):\(vm.emailSettings.smtpPort) · Login: \(vm.emailSettings.smtpUser)")
                                    .font(.caption2)
                                    .foregroundStyle(SilverRayTheme.textMuted)
                            }
                        }
                    }

                    Section("Linked Offer Banner & Copy") {
                        TextField("Banner Image URL", text: $vm.emailTemplates[selectedEmailIdx].imageUrl)
                            .textInputAutocapitalization(.never)
                        TextField("Clickable Offer Link", text: $vm.emailTemplates[selectedEmailIdx].imageLinkUrl)
                            .textInputAutocapitalization(.never)
                        TextField("Subject", text: $vm.emailTemplates[selectedEmailIdx].subject)
                        TextEditor(text: $vm.emailTemplates[selectedEmailIdx].bodyHtml)
                            .frame(minHeight: 110)

                        Button {
                            let tpl = vm.emailTemplates[selectedEmailIdx]
                            Task { await vm.sendBulkGmailOrAPI(template: tpl) }
                        } label: {
                            HStack {
                                Spacer()
                                Label(
                                    vm.selectedEmailProvider == .brevo
                                        ? "Send via Brevo SMTP (\(eligibleCount))"
                                        : "Send Bulk Email (\(eligibleCount))",
                                    systemImage: "paperplane.fill"
                                )
                                .fontWeight(.semibold)
                                Spacer()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(SilverRayTheme.inkBlack)
                    }
                } else if vm.smsTemplates.indices.contains(selectedSmsIdx) {
                    Section("SMS Gateway & Template") {
                        Picker("SMS Provider", selection: $vm.selectedSMSProvider) {
                            ForEach(BulkSMSProvider.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        Picker("Template", selection: $selectedSmsIdx) {
                            ForEach(vm.smsTemplates.indices, id: \.self) { idx in
                                Text("\(vm.smsTemplates[idx].category): \(vm.smsTemplates[idx].name)").tag(idx)
                            }
                        }
                        TextEditor(text: $vm.smsTemplates[selectedSmsIdx].messageBody)
                            .frame(minHeight: 100)
                        Button {
                            vm.sendBulkSMS(template: vm.smsTemplates[selectedSmsIdx])
                        } label: {
                            HStack {
                                Spacer()
                                Label("Send Bulk SMS Blast (\(eligibleCount))", systemImage: "message.fill")
                                    .fontWeight(.semibold)
                                Spacer()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(SilverRayTheme.deepTeal)
                    }
                }
            }
            .navigationTitle("Bulk Campaigns")
        }
    }
}
