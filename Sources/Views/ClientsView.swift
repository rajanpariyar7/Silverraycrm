import SwiftUI

struct ClientsView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @State private var searchText = ""
    @State private var selectedCategory = "All"
    @State private var showingAddSheet = false
    @State private var activeDetailClient: ClientRecord? = nil

    private let categories = ["All", "Buyer", "Seller", "Investor", "Landlord", "Developer"]

    var filtered: [ClientRecord] {
        vm.visibleClients.filter { client in
            let catOk = selectedCategory == "All" || client.classification.caseInsensitiveCompare(selectedCategory) == .orderedSame
            let searchOk = searchText.isEmpty ||
                client.fullName.localizedCaseInsensitiveContains(searchText) ||
                client.suburb.localizedCaseInsensitiveContains(searchText) ||
                client.email.localizedCaseInsensitiveContains(searchText) ||
                client.mobile.localizedCaseInsensitiveContains(searchText)
            return catOk && searchOk
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.self) { cat in
                            Button {
                                selectedCategory = cat
                            } label: {
                                Text(cat)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(selectedCategory == cat ? SilverRayTheme.aquaMint : Color.white)
                                    .foregroundStyle(selectedCategory == cat ? SilverRayTheme.inkBlack : SilverRayTheme.textMuted)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(SilverRayTheme.borderMint, lineWidth: 1)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }
                .background(SilverRayTheme.surfaceMint)

                List(filtered) { client in
                    Button {
                        activeDetailClient = client
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(client.fullName)
                                    .font(.headline)
                                    .foregroundStyle(SilverRayTheme.inkBlack)
                                Spacer()
                                Text(client.classification)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(SilverRayTheme.aquaSoft)
                                    .foregroundStyle(SilverRayTheme.deepTeal)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            Text("\(client.interestedProperty) · \(client.budgetRange)")
                                .font(.caption)
                                .foregroundStyle(SilverRayTheme.inkBlack.opacity(0.8))
                            Text("\(client.suburb) \(client.state) \(client.postcode) · \(client.mobile)")
                                .font(.caption2)
                                .foregroundStyle(SilverRayTheme.textMuted)
                            Text("Agent: \(client.assignedSalespersonName)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(SilverRayTheme.deepTeal)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.plain)
            }
            .searchable(text: $searchText, prompt: "Search name, suburb, email, mobile")
            .navigationTitle("Clients (\(filtered.count))")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                }
            }
            .sheet(isPresented: $showingAddSheet) {
                ClientFormSheet(initial: nil) { newClient in
                    vm.upsertClient(newClient, isNew: true)
                    showingAddSheet = false
                }
            }
            .sheet(item: $activeDetailClient) { client in
                ClientDetailSheet(client: client)
                    .environmentObject(vm)
            }
        }
    }
}

private struct ClientDetailSheet: View {
    @EnvironmentObject private var vm: CRMViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let client: ClientRecord
    @State private var showEdit = false

    private var liveClient: ClientRecord {
        vm.visibleClients.first(where: { $0.id == client.id }) ?? client
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Client Profile") {
                    LabeledContent("Name", value: liveClient.fullName)
                    LabeledContent("Classification", value: liveClient.classification)
                    LabeledContent("Suburb", value: "\(liveClient.suburb) \(liveClient.state) \(liveClient.postcode)")
                    LabeledContent("Property", value: liveClient.interestedProperty)
                    LabeledContent("Budget", value: liveClient.budgetRange)
                    LabeledContent("Date of Birth", value: liveClient.dateOfBirth)
                    LabeledContent("Agent", value: liveClient.assignedSalespersonName)
                    if !liveClient.notes.isEmpty {
                        Text(liveClient.notes)
                            .font(.caption)
                            .foregroundStyle(SilverRayTheme.textMuted)
                    }
                }

                Section("Quick Actions") {
                    if let telUrl = URL(string: "tel:\(liveClient.mobile.replacingOccurrences(of: " ", with: ""))") {
                        Button {
                            openURL(telUrl)
                            vm.logCommunication(clientId: liveClient.id, clientName: liveClient.fullName, channel: "Phone Call", subject: "Direct Dial", summary: "Called \(liveClient.mobile)")
                        } label: {
                            Label("Call \(liveClient.mobile)", systemImage: "phone.fill")
                        }
                    }
                    if let mailUrl = URL(string: "mailto:\(liveClient.email)") {
                        Button {
                            openURL(mailUrl)
                        } label: {
                            Label("Email \(liveClient.email)", systemImage: "envelope.fill")
                        }
                    }
                }

                Section("Compliance") {
                    Toggle("Marketing Consent (Spam Act 2003)", isOn: Binding(
                        get: { liveClient.marketingConsent },
                        set: { _ in vm.toggleMarketingConsent(clientId: liveClient.id) }
                    ))
                }
            }
            .navigationTitle(liveClient.fullName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { showEdit = true }
                }
            }
            .sheet(isPresented: $showEdit) {
                ClientFormSheet(initial: liveClient) { updated in
                    vm.upsertClient(updated, isNew: false)
                    showEdit = false
                }
            }
        }
    }
}

private struct ClientFormSheet: View {
    @EnvironmentObject private var vm: CRMViewModel
    @Environment(\.dismiss) private var dismiss
    let initial: ClientRecord?
    let onSave: (ClientRecord) -> Void

    @State private var firstName: String
    @State private var lastName: String
    @State private var email: String
    @State private var mobile: String
    @State private var suburb: String
    @State private var classification: String
    @State private var property: String
    @State private var budget: String
    @State private var dob: String
    @State private var notes: String

    init(initial: ClientRecord?, onSave: @escaping (ClientRecord) -> Void) {
        self.initial = initial
        self.onSave = onSave
        _firstName = State(initialValue: initial?.firstName ?? "")
        _lastName = State(initialValue: initial?.lastName ?? "")
        _email = State(initialValue: initial?.email ?? "")
        _mobile = State(initialValue: initial?.mobile ?? "+61 4")
        _suburb = State(initialValue: initial?.suburb ?? "Geebung")
        _classification = State(initialValue: initial?.classification ?? "Buyer")
        _property = State(initialValue: initial?.interestedProperty ?? "")
        _budget = State(initialValue: initial?.budgetRange ?? "$850,000 - $1,050,000")
        _dob = State(initialValue: initial?.dateOfBirth ?? "1990-01-01")
        _notes = State(initialValue: initial?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Identity") {
                    TextField("First Name", text: $firstName)
                    TextField("Last Name", text: $lastName)
                    TextField("Email", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    TextField("Mobile", text: $mobile)
                        .keyboardType(.phonePad)
                    TextField("Date of Birth (YYYY-MM-DD)", text: $dob)
                }
                Section("Property Details") {
                    TextField("Classification (Buyer / Seller / Investor / Landlord)", text: $classification)
                    TextField("Suburb", text: $suburb)
                    TextField("Interested Property", text: $property)
                    TextField("Budget Range", text: $budget)
                    TextField("Notes", text: $notes, axis: .vertical)
                }
            }
            .navigationTitle(initial == nil ? "Register Client" : "Edit Client")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        let record = ClientRecord(
                            id: initial?.id ?? "",
                            firstName: firstName.isEmpty ? "Client" : firstName,
                            lastName: lastName,
                            email: email,
                            mobile: mobile,
                            suburb: suburb.isEmpty ? "Geebung" : suburb,
                            state: initial?.state ?? "QLD",
                            postcode: initial?.postcode ?? "4034",
                            classification: classification.isEmpty ? "Buyer" : classification,
                            interestedProperty: property.isEmpty ? "North Brisbane QLD" : property,
                            budgetRange: budget,
                            assignedSalespersonId: initial?.assignedSalespersonId ?? vm.currentUser.id,
                            assignedSalespersonName: initial?.assignedSalespersonName ?? vm.currentUser.name,
                            marketingConsent: initial?.marketingConsent ?? true,
                            dateOfBirth: dob.isEmpty ? "1990-01-01" : dob,
                            notes: notes
                        )
                        onSave(record)
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
