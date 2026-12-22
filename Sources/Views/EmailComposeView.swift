import PhotosUI
import SwiftUI

struct EmailComposeView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @Environment(\.openURL) private var openURL

    let user: CrmUser
    @Binding var preselectedTemplate: EmailTemplate?
    let onOpenSmtpSettings: (() -> Void)?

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

    private var eligibleClients: [CrmClient] {
        vm.clients.filter { $0.email.contains("@") }
    }

    private var filteredClients: [CrmClient] {
        let q = recipientSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return eligibleClients }
        return eligibleClients.filter { c in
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
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Send Email to Clients")
                    .font(.headline)
                    .foregroundColor(BrandTheme.slateInk)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Select Recipients (\(selectedRecipients.count) selected)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(BrandTheme.slateInk)
                        Spacer()
                        Button(selectedRecipients.count == filteredClients.count && !filteredClients.isEmpty ? "Clear" : "Select All") {
                            let visibleIds = Set(filteredClients.map { $0.id })
                            if !filteredClients.isEmpty && visibleIds.isSubset(of: selectedIds) {
                                selectedIds.subtract(visibleIds)
                            } else {
                                selectedIds.formUnion(visibleIds)
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(BrandTheme.tealDeep)
                    }

                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(BrandTheme.tealDeep)
                        TextField("Search clients by name, email, suburb...", text: $recipientSearch)
                            .textInputAutocapitalization(.never)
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
                        ScrollView {
                            LazyVStack(spacing: 6) {
                                ForEach(filteredClients) { client in
                                    let checked = selectedIds.contains(client.id)
                                    Button {
                                        if checked {
                                            selectedIds.remove(client.id)
                                        } else {
                                            selectedIds.insert(client.id)
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: checked ? "checkmark.square.fill" : "square")
                                                .foregroundColor(checked ? BrandTheme.tealPrimary : BrandTheme.slateMuted)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(client.fullName)
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundColor(BrandTheme.slateInk)
                                                Text("\(client.email) · \(client.classification)")
                                                    .font(.caption)
                                                    .foregroundColor(BrandTheme.slateMuted)
                                            }
                                            Spacer()
                                        }
                                        .padding(.vertical, 4)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .frame(maxHeight: 165)
                    }
                }
                .brandCard()

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Delivery Method")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(BrandTheme.slateInk)
                            Text(useMailApp
                                 ? "Device Mail App (opens native Mail composer)"
                                 : "Default: Brevo SMTP API")
                                .font(.caption)
                                .foregroundColor(BrandTheme.tealDeep)
                        }
                        Spacer()
                        Toggle("", isOn: $useMailApp)
                            .labelsHidden()
                    }

                    if !useMailApp, let onOpenSmtpSettings {
                        Button("Configure Brevo Server URL / API Key →", action: onOpenSmtpSettings)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(BrandTheme.tealDeep)
                    }

                    Toggle("Marketing Email (Spam Act Consent Filter)", isOn: $isMarketing)
                        .font(.subheadline)
                }
                .brandCard()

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
                        HStack {
                            Text("Template: \(selectedTemplateName)")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(BrandTheme.slateInk)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .foregroundColor(BrandTheme.tealDeep)
                        }
                        .padding(12)
                        .background(BrandTheme.windowBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(BrandTheme.mintBorder, lineWidth: 1)
                        )
                    }

                    TextField("Email Subject", text: $subject)
                        .padding(10)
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
                                .padding(.vertical, 6)
                                .background(BrandTheme.aquaLight)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }

                    TextEditor(text: isHtmlMode ? $rawHtmlBody : $easyTextBody)
                        .font(isHtmlMode ? .system(.footnote, design: .monospaced) : .body)
                        .frame(minHeight: 140)
                        .padding(6)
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
                                HStack {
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
                        }

                        TextField("Or paste Image URL (https://...)", text: $imageUrl)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(10)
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
                .brandCard()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Live Preview (\(previewSampleClient?.firstName ?? "Sarah"))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(BrandTheme.tealDeep)
                    Text("Subject: \(EmailContentFormatter.resolveMergeTags(subject, sampleClient: previewSampleClient))")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(BrandTheme.slateInk)
                    Text(previewBodyText)
                        .font(.footnote)
                        .foregroundColor(BrandTheme.slateMid)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .brandCard()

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
                    HStack {
                        Image(systemName: "paperplane.fill")
                        Text(useMailApp
                             ? "Open Mail App (\(selectedRecipients.count))"
                             : "Send via Brevo SMTP (\(selectedRecipients.count))")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(selectedRecipients.isEmpty || vm.isLoading ? BrandTheme.tealMuted : BrandTheme.tealPrimary)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .disabled(selectedRecipients.isEmpty || vm.isLoading)
            }
            .padding(16)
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
                .padding(.vertical, 7)
                .background(selected ? BrandTheme.aquaLight : BrandTheme.windowBg)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(selected ? BrandTheme.tealPrimary.opacity(0.4) : BrandTheme.mintBorder, lineWidth: 1)
                )
        }
    }
}
