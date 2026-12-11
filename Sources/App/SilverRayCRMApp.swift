import SwiftUI
import FirebaseCore

@main
struct SilverRayCRMApp: App {
    @StateObject private var vm = CRMViewModel()

    init() {
        if let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: path),
           let googleAppId = dict["GOOGLE_APP_ID"] as? String, !googleAppId.isEmpty,
           let apiKey = dict["API_KEY"] as? String, !apiKey.isEmpty {
            FirebaseApp.configure()
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if vm.isAuthenticated {
                    MainTabView()
                        .environmentObject(vm)
                } else {
                    LoginView()
                        .environmentObject(vm)
                }
            }
            .tint(SilverRayTheme.deepTeal)
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject private var vm: CRMViewModel

    var body: some View {
        TabView {
            DashboardView()
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }

            ClientsView()
                .tabItem {
                    Label("Clients", systemImage: "person.2.fill")
                }

            PipelineView()
                .tabItem {
                    Label("Pipeline", systemImage: "chart.bar.doc.horizontal.fill")
                }

            BulkCampaignsView()
                .tabItem {
                    Label("Campaigns", systemImage: "envelope.badge.fill")
                }

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
        }
        .tint(SilverRayTheme.deepTeal)
    }
}
