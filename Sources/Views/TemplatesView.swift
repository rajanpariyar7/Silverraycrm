import PhotosUI
import SwiftUI

struct TemplatesView: View {
    @EnvironmentObject private var vm: CRMViewModel
    let user: CrmUser
    let onUseTemplateInCompose: (EmailTemplate) -> Void

    @State private var showSms: Bool = false
    @State private var editingTemplate: EmailTemplate? = nil

    private var canEdit: Bool { user.role.isAdminOrHigher }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Synced Firebase Templates (silverraycrm)")
                    .font(.headline)
                    .foregroundColor(BrandTheme.slateInk)

                Text(canEdit
                     ? "Tap any template to edit with easy text & images, or use it directly in Send Email."
                     : "Tap \"Use in Email\" on any template to compose a client message quickly.")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(BrandTheme.tealDeep)

                if user.role.isSuperAdmin {
                    HStack(spacing: 8) {
                        tabChip("Email Templates (\(vm.emailTemplates.count))", selected: !showSms) {
                            showSms = false
                        }
                        tabChip("SMS Templates (\(vm.smsTemplates.count))", selected: showSms) {
                            showSms = true
                        }
                    }
                }

                ScrollView {
                    LazyVStack(spacing: 10) {
                        if showSms && user.role.isSuperAdmin {
                            ForEach(vm.smsTemplates) { sms in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(sms.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(BrandTheme.slateInk)
                                    Text(sms.category)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(BrandTheme.tealDeep)
                                    Text(sms.message)
                                        .font(.footnote)
                                        .foregroundColor(BrandTheme.slateMid)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .brandCard()
                            }
                        } else {
                            ForEach(vm.emailTemplates) { tpl in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(tpl.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(BrandTheme.slateInk)
                                        Spacer()
                                        Text(tpl.category)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(BrandTheme.tealDeep)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(BrandTheme.aquaLight)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }

                                    Text(tpl.subject)
                                        .font(.footnote.weight(.medium))
                                        .foregroundColor(BrandTheme.slateMid)

                                    let preview = EmailContentFormatter.htmlToEasyText(tpl.body)
                                    if !preview.isEmpty {
                                        Text(preview)
                                            .font(.caption)
                                            .foregroundColor(BrandTheme.slateMuted)
                                            .lineLimit(2)
                                    }

                                    HStack {
                                        Button {
                                            onUseTemplateInCompose(tpl)
                                        } label: {
                                            Label("Use in Email", systemImage: "paperplane")
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(BrandTheme.tealDeep)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(BrandTheme.aquaLight)
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }

                                        if canEdit {
                                            Button {
                                                editingTemplate = tpl
                                            } label: {
                                                Label("Edit", systemImage: "pencil")
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundColor(BrandTheme.slateInk)
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 6)
                                                    .background(BrandTheme.windowBg)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            }
                                        }
                                        Spacer()
                                    }
                                }
                                .brandCard()
                            }
                        }
                    }
                    .padding(.bottom, 76)
                }
            }
            .padding(16)
            .background(BrandTheme.windowBg)

            if canEdit && !showSms {
                Button {
                    editingTemplate = EmailTemplate(
                        name: "",
                        category: "Custom Templates",
                        subject: "Property Update from Silver Ray Realty",
                        body: "<p>Hi {{firstName}},</p><p>We wanted to share our latest update with you.</p>",
                        isMarketing: true,
                        status: "Active"
                    )
                } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(width: 56, height: 56)
                        .background(BrandTheme.tealPrimary)
                        .clipShape(Circle())
                        .shadow(color: BrandTheme.tealDeep.opacity(0.25), radius: 8, y: 4)
                }
                .padding(20)
                .accessibilityLabel("New Email Template")
            }
        }
        .sheet(item: $editingTemplate) { target in
            EmailTemplateEditorSheet(
                initial: target,
                onSave: { updated in
                    vm.saveEmailTemplate(updated) {
                        editingTemplate = nil
                    }
                },
                onDelete: target.id.isEmpty ? nil : {
                    vm.deleteEmailTemplate(target.id) {
                        editingTemplate = nil
                    }
                },
                onCancel: { editingTemplate = nil }
            )
        }
    }

    private func tabChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundColor(selected ? BrandTheme.tealDeep : BrandTheme.slateInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? BrandTheme.aquaLight : BrandTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(selected ? BrandTheme.tealPrimary.opacity(0.4) : BrandTheme.mintBorder, lineWidth: 1)
                )
        }
    }
}

private struct EmailTemplateEditorSheet: View {
    @EnvironmentObject private var vm: CRMViewModel
    let initial: EmailTemplate
    let onSave: (EmailTemplate) -> Void
    let onDelete: (() -> Void)?
    let onCancel: () -> Void

    @State private var name: String
    @State private var category: String
    @State private var subject: String
    @State private var imageUrl: String
    @State private var isHtmlMode: Bool = false
    @State private var easyTextBody: String
    @State private var rawHtmlBody: String
    @State private var isMarketing: Bool
    @State private var status: String
    @State private var selectedPhotoItem: PhotosPickerItem? = nil

    init(
        initial: EmailTemplate,
        onSave: @escaping (EmailTemplate) -> Void,
        onDelete: (() -> Void)?,
        onCancel: @escaping () -> Void
    ) {
        self.initial = initial
        self.onSave = onSave
        self.onDelete = onDelete
        self.onCancel = onCancel
        _name = State(initialValue: initial.name)
        _category = State(initialValue: initial.category)
        _subject = State(initialValue: initial.subject)
        let extracted = initial.imageUrl.isEmpty ? EmailContentFormatter.extractBannerImageUrl(initial.body) : initial.imageUrl
        _imageUrl = State(initialValue: extracted)
        _easyTextBody = State(initialValue: EmailContentFormatter.htmlToEasyText(initial.body))
        _rawHtmlBody = State(initialValue: initial.body)
        _isMarketing = State(initialValue: initial.isMarketing)
        _status = State(initialValue: initial.status)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Template Details") {
                    TextField("Template Name *", text: $name)
                    TextField("Category", text: $category)
                    TextField("Email Subject *", text: $subject)
                    Toggle("Marketing Email", isOn: $isMarketing)
                    Picker("Status", selection: $status) {
                        Text("Active").tag("Active")
                        Text("Inactive").tag("Inactive")
                    }
                }

                Section("Banner Image") {
                    let uploadingImage = vm.isUploadingImage
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        HStack {
                            if uploadingImage {
                                ProgressView()
                            } else {
                                Image(systemName: "photo.badge.plus")
                                Text("Upload Banner Image")
                            }
                        }
                    }
                    .disabled(uploadingImage)
                    TextField("Image URL (https://...)", text: $imageUrl)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Content") {
                    Picker("Editor Mode", selection: $isHtmlMode) {
                        Text("Easy Text").tag(false)
                        Text("HTML Source").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: isHtmlMode) { nowHtml in
                        if nowHtml {
                            rawHtmlBody = EmailContentFormatter.easyTextToHtml(easyTextBody)
                        } else {
                            easyTextBody = EmailContentFormatter.htmlToEasyText(rawHtmlBody)
                        }
                    }

                    TextEditor(text: isHtmlMode ? $rawHtmlBody : $easyTextBody)
                        .font(isHtmlMode ? .system(.footnote, design: .monospaced) : .body)
                        .frame(minHeight: 160)
                }

                if let onDelete {
                    Section {
                        Button("Delete Template", role: .destructive, action: onDelete)
                    }
                }
            }
            .navigationTitle(initial.id.isEmpty ? "New Template" : "Edit Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let finalHtml = EmailContentFormatter.composeFinalEmailHtml(
                            content: isHtmlMode ? rawHtmlBody : easyTextBody,
                            isHtmlMode: isHtmlMode,
                            imageUrl: imageUrl
                        )
                        var updated = initial
                        updated.name = name
                        updated.category = category
                        updated.subject = subject
                        updated.imageUrl = imageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.body = finalHtml
                        updated.isMarketing = isMarketing
                        updated.status = status
                        onSave(updated)
                    }
                    .fontWeight(.semibold)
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
        }
    }
}