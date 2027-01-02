import SwiftUI

struct ClientsView: View {
    @EnvironmentObject private var vm: CRMViewModel
    let user: CrmUser

    @State private var searchText: String = ""
    @State private var selectedClassification: String = "All"
    @State private var editingClient: CrmClient? = nil

    private let classifications = ["All", "Buyer", "Seller", "Tenant", "Landlord", "Investor", "Property Developer"]

    private var filteredClients: [CrmClient] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return vm.clients.filter { client in
            let matchesClass: Bool
            if selectedClassification == "All" {
                matchesClass = true
            } else if selectedClassification == "Property Developer" {
                matchesClass = client.classification.caseInsensitiveCompare("Property Developer") == .orderedSame
                    || client.classification.caseInsensitiveCompare("Developer") == .orderedSame
            } else {
                matchesClass = client.classification.caseInsensitiveCompare(selectedClassification) == .orderedSame
            }

            let matchesSearch = q.isEmpty
                || client.fullName.lowercased().contains(q)
                || client.email.lowercased().contains(q)
                || client.suburb.lowercased().contains(q)
                || client.mobile.lowercased().contains(q)
            return matchesClass && matchesSearch
        }
    }

    private var csvExportText: String {
        var lines = ["First Name,Last Name,Email,Mobile,Suburb,Classification,Status,Assigned Salesperson,Marketing Consent"]
        for c in filteredClients {
            lines.append("\"\(c.firstName)\",\"\(c.lastName)\",\"\(c.email)\",\"\(c.mobile)\",\"\(c.suburb)\",\"\(c.classification)\",\"\(c.status)\",\"\(c.assignedSalespersonName)\",\(c.marketingConsent)")
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.role.isAdminOrHigher
                             ? "All CRM Clients (\(filteredClients.count))"
                             : "My Assigned Clients (\(filteredClients.count))")
                            .font(.headline)
                            .foregroundColor(BrandTheme.slateInk)
                        Text("\(user.name) · \(user.role.displayLabel)")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(BrandTheme.tealDeep)
                    }
                    Spacer()
                    ShareLink(item: csvExportText, subject: Text("Silver Ray CRM Clients CSV")) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundColor(BrandTheme.tealDeep)
                            .frame(width: 40, height: 40)
                    }
                    .accessibilityLabel("Export CSV")

                    Button {
                        Task { await vm.refreshAllData() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(BrandTheme.tealDeep)
                            .frame(width: 40, height: 40)
                    }
                    .accessibilityLabel("Refresh clients")
                }

                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(BrandTheme.tealDeep)
                    TextField("", text: $searchText, prompt: Text("Search name, email, phone, suburb...").foregroundColor(BrandTheme.slateMuted))
                        .foregroundColor(BrandTheme.slateInk)
                        .textInputAutocapitalization(.never)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(BrandTheme.slateMuted)
                        }
                    }
                }
                .padding(10)
                .background(BrandTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BrandTheme.mintBorder, lineWidth: 1)
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(classifications, id: \.self) { cls in
                            let isSelected = selectedClassification == cls
                            Button {
                                selectedClassification = cls
                            } label: {
                                Text(cls == "Property Developer" ? "Developer" : cls)
                                    .font(.caption.weight(isSelected ? .semibold : .regular))
                                    .foregroundColor(isSelected ? BrandTheme.tealDeep : BrandTheme.slateInk)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(isSelected ? BrandTheme.aquaLight : BrandTheme.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(isSelected ? BrandTheme.tealPrimary.opacity(0.4) : BrandTheme.mintBorder, lineWidth: 1)
                                    )
                            }
                        }
                    }
                }

                if filteredClients.isEmpty {
                    Spacer()
                    VStack(spacing: 6) {
                        Text("No clients match this filter")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(BrandTheme.slateInk)
                        Text("Tap + to add a client or adjust your search.")
                            .font(.caption)
                            .foregroundColor(BrandTheme.slateMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .brandCard()
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(filteredClients) { client in
                                Button {
                                    editingClient = client
                                } label: {
                                    ClientRowCard(client: client, isAdmin: user.role.isAdminOrHigher)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 76)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .background(BrandTheme.windowBg)

            Button {
                editingClient = CrmClient(
                    assignedSalespersonId: user.uid,
                    assignedSalespersonName: user.name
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
            .accessibilityLabel("Add Client")
        }
        .sheet(item: $editingClient) { target in
            ClientFormSheet(
                initial: target,
                isAdmin: user.role.isAdminOrHigher,
                onSave: { updated in
                    vm.saveClient(updated)
                    editingClient = nil
                },
                onCancel: { editingClient = nil }
            )
        }
    }
}

private struct ClientRowCard: View {
    let client: CrmClient
    let isAdmin: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(client.fullName.isEmpty ? "\(client.firstName) \(client.lastName)".trimmingCharacters(in: .whitespaces) : client.fullName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(BrandTheme.slateInk)
                Spacer()
                Text(client.classification == "Property Developer" ? "Developer" : client.classification)
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(BrandTheme.tealDeep)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BrandTheme.aquaLight)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if !client.email.isEmpty {
                Text(client.email)
                    .font(.caption)
                    .foregroundColor(BrandTheme.slateMid)
            }

            HStack {
                Text([client.mobile, client.suburb].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundColor(BrandTheme.slateMuted)
                Spacer()
                Text(client.status)
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(BrandTheme.emeraldAccent)
            }

            if isAdmin && !client.assignedSalespersonName.isEmpty {
                Text("Agent: \(client.assignedSalespersonName)")
                    .font(.caption2)
                    .foregroundColor(BrandTheme.tealDeep)
            }
        }
        .brandCard()
    }
}

private struct ClientFormSheet: View {
    let initial: CrmClient
    let isAdmin: Bool
    let onSave: (CrmClient) -> Void
    let onCancel: () -> Void

    @State private var firstName: String
    @State private var lastName: String
    @State private var fullName: String
    @State private var email: String
    @State private var mobile: String
    @State private var altPhone: String
    @State private var dateOfBirth: String
    @State private var birthdayReminderEnabled: Bool
    @State private var suburb: String
    @State private var classification: String
    @State private var status: String
    @State private var notes: String
    @State private var marketingConsent: Bool

    private let classOptions = ["Buyer", "Seller", "Tenant", "Landlord", "Investor", "Property Developer"]
    private let statusOptions = ["Active", "Prospect", "Lead", "VIP", "Past Client"]

    init(initial: CrmClient, isAdmin: Bool, onSave: @escaping (CrmClient) -> Void, onCancel: @escaping () -> Void) {
        self.initial = initial
        self.isAdmin = isAdmin
        self.onSave = onSave
        self.onCancel = onCancel
        _firstName = State(initialValue: initial.firstName)
        _lastName = State(initialValue: initial.lastName)
        _fullName = State(initialValue: initial.fullName)
        _email = State(initialValue: initial.email)
        _mobile = State(initialValue: initial.mobile)
        _altPhone = State(initialValue: initial.altPhone)
        _dateOfBirth = State(initialValue: initial.dateOfBirth)
        _birthdayReminderEnabled = State(initialValue: initial.birthdayReminderEnabled)
        _suburb = State(initialValue: initial.suburb)
        _classification = State(initialValue: initial.classification)
        _status = State(initialValue: initial.status)
        _notes = State(initialValue: initial.notes)
        _marketingConsent = State(initialValue: initial.marketingConsent)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Client Details") {
                    TextField("First Name *", text: $firstName)
                    TextField("Last Name", text: $lastName)
                    TextField("Full Name (Auto if blank)", text: $fullName)
                    TextField("Email", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    TextField("Mobile", text: $mobile)
                        .keyboardType(.phonePad)
                    TextField("Alt Phone", text: $altPhone)
                        .keyboardType(.phonePad)
                    TextField("Date of Birth (YYYY-MM-DD or MM-DD)", text: $dateOfBirth)
                    Toggle("Birthday Reminder Enabled", isOn: $birthdayReminderEnabled)
                }

                Section("Classification & Status") {
                    Picker("Classification", selection: $classification) {
                        ForEach(classOptions, id: \.self) { cls in
                            Text(cls == "Property Developer" ? "Developer" : cls).tag(cls)
                        }
                    }
                    Picker("Status", selection: $status) {
                        ForEach(statusOptions, id: \.self) { st in
                            Text(st).tag(st)
                        }
                    }
                    TextField("Suburb", text: $suburb)
                }

                Section("Notes & Consent") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 80)
                    Toggle("Marketing Email Consent", isOn: $marketingConsent)
                    if isAdmin && !initial.assignedSalespersonName.isEmpty {
                        Text("Assigned Salesperson: \(initial.assignedSalespersonName)")
                            .font(.caption)
                            .foregroundColor(BrandTheme.tealDeep)
                    }
                }
            }
            .navigationTitle(initial.id.isEmpty ? "New Client" : "Edit Client")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save Client") {
                        let cleanFirst = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let resolvedFirst = cleanFirst.isEmpty ? "Client" : cleanFirst
                        let resolvedLast = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleanFull = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let resolvedFull = cleanFull.isEmpty
                            ? [resolvedFirst, resolvedLast].filter { !$0.isEmpty }.joined(separator: " ")
                            : cleanFull

                        var updated = initial
                        updated.firstName = resolvedFirst
                        updated.lastName = resolvedLast
                        updated.fullName = resolvedFull
                        updated.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.mobile = mobile.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.altPhone = altPhone.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.dateOfBirth = dateOfBirth.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.birthdayReminderEnabled = birthdayReminderEnabled
                        updated.suburb = suburb.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.classification = classification
                        updated.status = status
                        updated.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.marketingConsent = marketingConsent
                        onSave(updated)
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
