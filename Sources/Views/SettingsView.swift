import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: CRMViewModel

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
                        Text(vm.currentUser.role.rawValue)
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
        }
    }
}
