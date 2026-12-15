import SwiftUI
import FirebaseCore
import GoogleSignIn

@main
struct SilverRayRealtyApp: App {
    @StateObject private var viewModel = CRMViewModel()

    init() {
        if FirebaseApp.app() == nil,
           Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(viewModel)
                .onOpenURL { url in
                    GIDSignIn.sharedInstance.handle(url)
                }
        }
    }
}

private struct RootContainerView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @State private var activeTab: Int = 0
    @State private var preselectedTemplate: EmailTemplate? = nil

    var body: some View {
        Group {
            if let user = vm.currentUser {
                MainTabShellView(
                    user: user,
                    activeTab: $activeTab,
                    preselectedTemplate: $preselectedTemplate
                )
            } else {
                LoginView()
            }
        }
        .tint(BrandTheme.tealPrimary)
    }
}

private struct MainTabShellView: View {
    @EnvironmentObject private var vm: CRMViewModel
    let user: CrmUser
    @Binding var activeTab: Int
    @Binding var preselectedTemplate: EmailTemplate?

    var body: some View {
        VStack(spacing: 0) {
            TopBrandBar(user: user, onSignOut: { vm.signOut() })

            if let banner = vm.errorMessage ?? vm.statusBanner, !banner.isEmpty {
                let isErr = vm.errorMessage != nil
                HStack(spacing: 8) {
                    Text(banner)
                        .font(.footnote.weight(.medium))
                        .foregroundColor(isErr ? BrandTheme.errorCrimson : BrandTheme.emeraldAccent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("OK") {
                        vm.clearNotices()
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundColor(isErr ? BrandTheme.errorCrimson : BrandTheme.tealDeep)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(isErr ? BrandTheme.errorContainer : BrandTheme.successContainer)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke((isErr ? BrandTheme.errorCrimson : BrandTheme.emeraldAccent).opacity(0.25), lineWidth: 1)
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(BrandTheme.windowBg)
            }

            TabView(selection: $activeTab) {
                ClientsView(user: user)
                    .tabItem {
                        Label("Clients", systemImage: "person.2.fill")
                    }
                    .tag(0)

                EmailComposeView(
                    user: user,
                    preselectedTemplate: $preselectedTemplate,
                    onOpenSmtpSettings: user.role.isSuperAdmin ? { activeTab = 3 } : nil
                )
                .tabItem {
                    Label("Send Email", systemImage: "envelope.fill")
                }
                .tag(1)

                TemplatesView(
                    user: user,
                    onUseTemplateInCompose: { tpl in
                        preselectedTemplate = tpl
                        activeTab = 1
                    }
                )
                .tabItem {
                    Label("Templates", systemImage: "doc.text.fill")
                }
                .tag(2)

                if user.role.isSuperAdmin {
                    EmailSettingsSmtpView(superAdminEmail: user.email)
                        .tabItem {
                            Label("Email SMTP", systemImage: "gearshape.fill")
                        }
                        .tag(3)
                }
            }
        }
        .background(BrandTheme.windowBg.ignoresSafeArea())
    }
}

private struct TopBrandBar: View {
    let user: CrmUser
    let onSignOut: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image("SilverRayLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 128, height: 36, alignment: .leading)
                    .accessibilityLabel("Silver Ray Realty")

                Spacer()

                HStack(spacing: 8) {
                    Text(user.role.displayLabel)
                        .font(.caption2.weight(.bold))
                        .tracking(0.6)
                        .foregroundColor(BrandTheme.tealDeep)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(BrandTheme.aquaPill)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Button(action: onSignOut) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(BrandTheme.slateInk)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Sign Out")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(BrandTheme.surface)

            Divider()
                .overlay(BrandTheme.mintBorder)
        }
    }
}
