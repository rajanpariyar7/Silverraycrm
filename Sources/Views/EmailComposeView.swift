import PhotosUI
import SwiftUI

struct EmailComposeView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @Environment(\.openURL) private var openURL

    let user: CrmUser
    @Binding var preselectedTemplate: EmailTemplate?
    let onOpenSmtpSettings: (() -> Void)?

    @State private var recipientFilter: RecipientFilter = .all
    @State private var recipientSearch: String = ""
    @State private var selectedIds: Set<String> = []
    @State private var useMailApp: Bool = false
    @State private var selectedTemplateName: String = "Custom Message"
    @State private var subject: String = "Property Update from Silver Ray Realty"
    @State private var isHtmlMode: Bool = false
    @State private var easyTextBody: String = ""
    @State private var rawHtmlBody: String = ""
    @State private var imageUrl: String = ""
    @State private var isMarketing: Bool = true
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var askMailConfirm: Bool = false

    private enum RecipientFilter: String, CaseIterable {
        case all = "All"
        case unsent = "Unsent"
        case sent = "Sent"
    }

    private var sentClientIds: Set<String> {
        var ids = Set<String>()
        for log in vm.emailLogs where log.status.lowercased() == "sent" {
            if !log.clientId.isEmpty { ids.insert(log.clientId) }
            if !log.recipientEmail.isEmpty { ids.insert(log.recipientEmail.lowercased()) }
        }
        return ids
    }

    private func isClientSent(_ client: CrmClient) -> Bool {
        sentClientIds.contains(client.id) || sentClientIds.contains(client.email.lowercased())
    }

    private var eligibleClients: [CrmClient] {
        vm.clients.filter { $0.email.contains("@") }
    }

    private var unsentCount: Int {
        eligibleClients.filter { !isClientSent($0) }.count
    }

    private var sentCount: Int {
        eligibleClients.filter { isClientSent($0) }.count
    }

    private var filteredClients: [CrmClient] {
        let byTab = eligibleClients.filter { client in
            switch recipientFilter {
            case .all: return true
            case .unsent: return !isClientSent(client)
            case .sent: return isClientSent(client)
            }
        }
        let q = recipientSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return byTab }
        return byTab.filter { c in
            c.fullName.lowercased().contains(q)
                || c.email.lowercased().contains(q)
                || c.mobile.lowercased().contains(q)
                || c.suburb.lowercased().contains(q)
                || c.classification.lowercased().contains(q)
        }
    }

    private var selectedRecipients: [CrmClient] {
        eligibleClients.filter { c in
            selectedIds.contains(c.id) && (!isMarketing || (c.marketingConsent && c.emailSubscriptionStatus != "Unsubscribed"))
        }
    }

    private var finalHtmlForSend: String {
        EmailContentFormatter.composeFinalEmailHtml(
            content: isHtmlMode ? rawHtmlBody : easyTextBody,
            isHtmlMode: isHtmlMode,
            imageUrl: imageUrl
        )
    }

    private var previewSampleClient: CrmClient? {
        selectedRecipients.first ?? filteredClients.first ?? eligibleClients.first
    }

    private var previewBodyText: String {
        let base = isHtmlMode ? EmailContentFormatter.htmlToEasyText(rawHtmlBody) : easyTextBody
        return EmailContentFormatter.resolveMergeTags(base, sampleClient: previewSampleClient)
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Send Email to Clients")
                        .font(.headline)
                        .foregroundColor(BrandTheme.slateInk)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    recipientsCard
                    deliveryCard
                    composerCard
                    previewCard

                    Button {
                        if useMailApp {
                            askMailConfirm = true
                        } else {
                            let provider = vm.emailSettings.emailProvider.isEmpty ? "Brevo" : vm.emailSettings.emailProvider
                            vm.sendEmail(
                                recipients: selectedRecipients,
                                subject: subject,
                                htmlBody: finalHtmlForSend,
                                isMarketing: isMarketing,
                                provider: provider
                            )
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "paperplane.fill")
                            Text(useMailApp
                                 ? "Open Mail App (\(selectedRecipients.count))"
                                 : "Send via Brevo SMTP (\(selectedRecipients.count))")
                                .fontWeight(.semibold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(selectedRecipients.isEmpty || vm.isLoading ? BrandTheme.tealMuted : BrandTheme.tealPrimary)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(selectedRecipients.isEmpty || vm.isLoading)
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
            if easyTextBody.isEmpty {
                easyTextBody = "Hi {{firstName}},\n\nWe have an exciting new property update matched to your goals in {{suburb}}.\n\nRegards,\n\(user.name)"
                rawHtmlBody = EmailContentFormatter.easyTextToHtml(easyTextBody)
            }
            if let tpl = preselectedTemplate {
                applyTemplate(tpl)
                preselectedTemplate = nil
            }
        }
        .onChange(of: preselectedTemplate?.id) { _ in
            if let tpl = preselectedTemplate {
                applyTemplate(tpl)
                preselectedTemplate = nil
            }
        }
        .onChange(of: selectedPhotoItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    vm.uploadEmailImage(data) { url in
                        imageUrl = url
                    }
                }
            }
        }
        .alert("Open Device Mail App?", isPresented: $askMailConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Open Mail") {
                launchMailApp()
            }
        } message: {
            Text("Compose draft for \(selectedRecipients.count) recipient(s) using your device Mail app instead of Brevo SMTP?")
        }
    }

    private var recipientsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("1. Select Clients (\(selectedRecipients.count))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(BrandTheme.slateInk)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button("Unsent") {
                    let unsentIds = Set(eligibleClients.filter { !isClientSent($0) }.map { $0.id })
                    selectedIds.formUnion(unsentIds)
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(BrandTheme.emeraldAccent)
                Text("|")
                    .font(.caption)
                    .foregroundColor(BrandTheme.mintBorder)
                Button(allFilteredSelected ? "Clear" : "Select Shown") {
                    let visibleIds = Set(filteredClients.map { $0.id })
                    if allFilteredSelected {
                        selectedIds.subtract(visibleIds)
                    } else {
                        selectedIds.formUnion(visibleIds)
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(BrandTheme.tealDeep)
            }

            HStack(spacing: 6) {
                ForEach(RecipientFilter.allCases, id: \.self) { tab in
                    let isSelected = recipientFilter == tab
                    let count: Int = {
                        switch tab {
                        case .all: return eligibleClients.count
                        case .unsent: return unsentCount
                        case .sent: return sentCount
                        }
                    }()
                    Button {
                        recipientFilter = tab
                    } label: {
                        Text("\(tab.rawValue) (\(count))")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundColor(isSelected ? .white : BrandTheme.slateMid)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(isSelected ? BrandTheme.slateInk : BrandTheme.windowBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(BrandTheme.windowBg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(BrandTheme.mintBorder, lineWidth: 1)
            )

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(BrandTheme.tealDeep)
                TextField(
                    "",
                    text: $recipientSearch,
                    prompt: Text("Search client name, email, or suburb...").foregroundColor(BrandTheme.slateMuted)
                )
                .foregroundColor(BrandTheme.slateInk)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                if !recipientSearch.isEmpty {
                    Button { recipientSearch = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(BrandTheme.slateMuted)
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

            if filteredClients.isEmpty {
                Text("No clients match \"\(recipientSearch)\".")
                    .font(.caption)
                    .foregroundColor(BrandTheme.slateMuted)
                    .padding(.vertical, 4)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredClients) { client in
                            let checked = selectedIds.contains(client.id)
                            let wasSent = isClientSent(client)
                            Button {
                                if checked {
                                    selectedIds.remove(client.id)
                                } else {
                                    selectedIds.insert(client.id)
                                }
                            } label: {
                                HStack(alignment: .center, spacing: 10) {
                                    Image(systemName: checked ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 18))
                                        .foregroundColor(checked ? BrandTheme.tealPrimary : BrandTheme.slateMuted)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(client.fullName.isEmpty ? client.email : client.fullName)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(BrandTheme.slateInk)
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                        Text(client.email)
                                            .font(.caption)
                                            .foregroundColor(BrandTheme.slateMuted)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        if !client.assignedSalespersonName.isEmpty {
                                            Text("Agent: \(client.assignedSalespersonName)")
                                                .font(.caption2)
                                                .foregroundColor(BrandTheme.slateMuted)
                                                .lineLimit(1)
                                                .truncationMode(.tail)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    VStack(alignment: .trailing, spacing: 4) {
                                        Text(wasSent ? "Sent" : "Unsent")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(wasSent ? BrandTheme.emeraldAccent : Color(hex: 0x0369A1))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(wasSent ? BrandTheme.successContainer : Color(hex: 0xE0F2FE))
                                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        Text(client.classification)
                                            .font(.caption2)
                                            .foregroundColor(BrandTheme.slateMid)
                                            .lineLimit(1)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(BrandTheme.windowBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    }
                                }
                                .padding(.vertical, 5)
                                .padding(.horizontal, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 200)
                .clipped()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private var deliveryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Delivery Method")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(BrandTheme.slateInk)
                    Text(useMailApp
                         ? "Device Mail App (opens native Mail composer)"
                         : {
                             let host = vm.emailSettings.smtpHost.isEmpty ? "smtp-relay.brevo.com" : vm.emailSettings.smtpHost
                             let port = (1...65535).contains(vm.emailSettings.smtpPort) ? vm.emailSettings.smtpPort : 587
                             let sender = vm.emailSettings.senderEmail.isEmpty ? "noreply@updates.silverray.com.au" : vm.emailSettings.senderEmail
                             return vm.emailSettings.smtpConfigured
                                ? "Brevo Cloud Sync Ready (\(host):\(port) · \(sender))"
                                : "Brevo SMTP (\(host):\(port) · \(sender))"
                         }())
                        .font(.caption)
                        .foregroundColor(vm.emailSettings.smtpConfigured && !useMailApp ? BrandTheme.emeraldAccent : BrandTheme.tealDeep)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Toggle("", isOn: $useMailApp)
                    .labelsHidden()
                    .tint(BrandTheme.tealPrimary)
            }

            if !useMailApp, let onOpenSmtpSettings {
                Button("Configure Brevo Server URL / API Key →", action: onOpenSmtpSettings)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(BrandTheme.tealDeep)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Toggle(isOn: $isMarketing) {
                Text("Marketing Email (Spam Act Consent Filter)")
                    .font(.subheadline)
                    .foregroundColor(BrandTheme.slateInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .tint(BrandTheme.tealPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private var composerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Menu {
                Button("Custom Message") {
                    selectedTemplateName = "Custom Message"
                }
                ForEach(vm.emailTemplates) { tpl in
                    Button("\(tpl.name) (\(tpl.category))") {
                        applyTemplate(tpl)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text("Template: \(selectedTemplateName)")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(BrandTheme.slateInk)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(BrandTheme.tealDeep)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandTheme.windowBg)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandTheme.mintBorder, lineWidth: 1)
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TextField(
                "",
                text: $subject,
                prompt: Text("Email Subject").foregroundColor(BrandTheme.slateMuted)
            )
            .foregroundColor(BrandTheme.slateInk)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BrandTheme.windowBg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(BrandTheme.mintBorder, lineWidth: 1)
            )

            HStack(spacing: 8) {
                modeChip("Easy Text", selected: !isHtmlMode) {
                    if isHtmlMode {
                        easyTextBody = EmailContentFormatter.htmlToEasyText(rawHtmlBody)
                        isHtmlMode = false
                    }
                }
                modeChip("HTML Source", selected: isHtmlMode) {
                    if !isHtmlMode {
                        rawHtmlBody = EmailContentFormatter.easyTextToHtml(easyTextBody)
                        isHtmlMode = true
                    }
                }
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["{{firstName}}", "{{fullName}}", "{{suburb}}"], id: \.self) { tag in
                        Button("+ \(tag)") {
                            if isHtmlMode {
                                rawHtmlBody += " \(tag)"
                            } else {
                                easyTextBody += " \(tag)"
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(BrandTheme.tealDeep)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(BrandTheme.aquaLight)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TextEditor(text: isHtmlMode ? $rawHtmlBody : $easyTextBody)
                .font(isHtmlMode ? .system(.footnote, design: .monospaced) : .body)
                .foregroundColor(BrandTheme.slateInk)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 150)
                .padding(8)
                .background(BrandTheme.windowBg)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandTheme.mintBorder, lineWidth: 1)
                )

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Banner Image (Optional)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(BrandTheme.slateInk)

                HStack(spacing: 8) {
                    let uploadingImage = vm.isUploadingImage
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        HStack(spacing: 6) {
                            if uploadingImage {
                                ProgressView()
                            } else {
                                Image(systemName: "photo.badge.plus")
                                Text("Upload Image")
                                    .fontWeight(.semibold)
                            }
                        }
                        .font(.caption)
                        .foregroundColor(BrandTheme.tealDeep)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(BrandTheme.aquaLight)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .disabled(uploadingImage)

                    if !imageUrl.isEmpty {
                        Button("Remove") {
                            imageUrl = ""
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(BrandTheme.errorCrimson)
                    }
                    Spacer()
                }

                TextField(
                    "",
                    text: $imageUrl,
                    prompt: Text("Or paste Image URL (https://...)").foregroundColor(BrandTheme.slateMuted)
                )
                .foregroundColor(BrandTheme.slateInk)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandTheme.windowBg)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandTheme.mintBorder, lineWidth: 1)
                )

                if let url = URL(string: imageUrl), imageUrl.lowercased().hasPrefix("http") {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 140)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        default:
                            EmptyView()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Live Preview (\(previewSampleClient?.firstName ?? "Sarah"))")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(BrandTheme.tealDeep)
            Text("Subject: \(EmailContentFormatter.resolveMergeTags(subject, sampleClient: previewSampleClient))")
                .font(.footnote.weight(.semibold))
                .foregroundColor(BrandTheme.slateInk)
                .fixedSize(horizontal: false, vertical: true)
            Text(previewBodyText)
                .font(.footnote)
                .foregroundColor(BrandTheme.slateMid)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private var allFilteredSelected: Bool {
        let visibleIds = Set(filteredClients.map { $0.id })
        return !filteredClients.isEmpty && visibleIds.isSubset(of: selectedIds)
    }

    private func applyTemplate(_ tpl: EmailTemplate) {
        selectedTemplateName = tpl.name
        subject = tpl.subject
        isMarketing = tpl.isMarketing
        imageUrl = tpl.imageUrl.isEmpty ? EmailContentFormatter.extractBannerImageUrl(tpl.body) : tpl.imageUrl
        rawHtmlBody = tpl.body
        easyTextBody = EmailContentFormatter.htmlToEasyText(tpl.body)
        isHtmlMode = false
    }

    private func launchMailApp() {
        let emails = selectedRecipients.map { $0.email }.joined(separator: ",")
        let resolvedSubject = EmailContentFormatter.resolveMergeTags(subject, sampleClient: previewSampleClient)
        let resolvedBody = EmailContentFormatter.resolveMergeTags(previewBodyText, sampleClient: previewSampleClient)
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = emails
        components.queryItems = [
            URLQueryItem(name: "subject", value: resolvedSubject),
            URLQueryItem(name: "body", value: resolvedBody)
        ]
        if let url = components.url {
            openURL(url)
        }
    }

    private func modeChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundColor(selected ? BrandTheme.tealDeep : BrandTheme.slateInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(selected ? BrandTheme.aquaLight : BrandTheme.windowBg)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(selected ? BrandTheme.tealPrimary.opacity(0.4) : BrandTheme.mintBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
