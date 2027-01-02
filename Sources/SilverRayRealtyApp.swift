import SwiftUI
import UIKit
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

        // Enforce crisp light navigation surfaces even when iOS is in Dark Mode.
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = .white
        navAppearance.titleTextAttributes = [.foregroundColor: UIColor(red: 15/255, green: 23/255, blue: 42/255, alpha: 1)]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = .white
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
    }

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(viewModel)
                .preferredColorScheme(.light)
                .onOpenURL { url in
                    GIDSignIn.sharedInstance.handle(url)
                }
        }
    }
}

private struct RootContainerView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @State private var activeDestination: CRMMenuDestination = .dashboard
    @State private var preselectedTemplate: EmailTemplate? = nil

    var body: some View {
        Group {
            if let user = vm.currentUser {
                MainWorkspaceShellView(
                    user: user,
                    activeDestination: $activeDestination,
                    preselectedTemplate: $preselectedTemplate
                )
            } else {
                LoginView()
            }
        }
        .tint(BrandTheme.tealPrimary)
        .preferredColorScheme(.light)
    }
}

private struct MainWorkspaceShellView: View {
    @EnvironmentObject private var vm: CRMViewModel
    let user: CrmUser
    @Binding var activeDestination: CRMMenuDestination
    @Binding var preselectedTemplate: EmailTemplate?
    @State private var drawerOpen: Bool = false

    var body: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                TopBrandBar(
                    user: user,
                    clientCount: vm.clients.count,
                    onOpenMenu: {
                        withAnimation(.easeOut(duration: 0.22)) {
                            drawerOpen = true
                        }
                    },
                    onSignOut: { vm.signOut() }
                )

                if let banner = vm.errorMessage ?? vm.warningBanner ?? vm.statusBanner, !banner.isEmpty {
                    let isErr = vm.errorMessage != nil
                    let isWarn = !isErr && vm.warningBanner != nil
                    let accentColor: Color = isErr
                        ? BrandTheme.errorCrimson
                        : (isWarn ? Color(red: 0.71, green: 0.33, blue: 0.04) : BrandTheme.emeraldAccent)
                    let bgColor: Color = isErr
                        ? BrandTheme.errorContainer
                        : (isWarn ? Color(red: 1.0, green: 0.95, blue: 0.78) : BrandTheme.successContainer)
                    HStack(spacing: 8) {
                        if isWarn {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .foregroundColor(accentColor)
                        }
                        Text(banner)
                            .font(.footnote.weight(.medium))
                            .foregroundColor(accentColor)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("OK") {
                            vm.clearNotices()
                        }
                        .font(.footnote.weight(.bold))
                        .foregroundColor(isErr ? BrandTheme.errorCrimson : (isWarn ? accentColor : BrandTheme.tealDeep))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(bgColor)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(accentColor.opacity(0.3), lineWidth: 1)
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(BrandTheme.windowBg)
                }

                activeContentView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                WebCrmBottomBar(
                    activeDestination: activeDestination,
                    onSelect: { dest in
                        activeDestination = dest
                    }
                )
            }
            .background(BrandTheme.windowBg.ignoresSafeArea())

            if drawerOpen {
                Color.black.opacity(0.38)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeIn(duration: 0.2)) {
                            drawerOpen = false
                        }
                    }

                SidebarDrawerView(
                    user: user,
                    activeDestination: activeDestination,
                    onSelect: { dest in
                        activeDestination = dest
                        withAnimation(.easeIn(duration: 0.2)) {
                            drawerOpen = false
                        }
                    },
                    onClose: {
                        withAnimation(.easeIn(duration: 0.2)) {
                            drawerOpen = false
                        }
                    },
                    onSignOut: {
                        drawerOpen = false
                        vm.signOut()
                    }
                )
                .transition(.move(edge: .leading))
                .zIndex(2)
            }
        }
        .animation(.easeOut(duration: 0.22), value: drawerOpen)
    }

    @ViewBuilder
    private var activeContentView: some View {
        switch activeDestination {
        case .dashboard:
            DashboardView(user: user, onNavigate: { activeDestination = $0 })
        case .clients:
            ClientsView(user: user)
        case .leads:
            LeadsListView()
        case .tasks:
            TasksListView()
        case .birthdays:
            BirthdaysListView()
        case .sendEmail:
            EmailComposeView(
                user: user,
                preselectedTemplate: $preselectedTemplate,
                onOpenSmtpSettings: user.role.isSuperAdmin ? { activeDestination = .emailSettings } : nil
            )
        case .emailTemplates:
            TemplatesView(
                user: user,
                onUseTemplateInCompose: { tpl in
                    preselectedTemplate = tpl
                    activeDestination = .sendEmail
                }
            )
        case .emailCampaigns:
            EmailHistoryCampaignsView(user: user, title: "Email Campaigns")
        case .history:
            EmailHistoryCampaignsView(user: user, title: "Communication History")
        case .reports:
            ReportsView()
        case .bulkSms:
            BulkSmsView()
        case .birthdayEmails:
            BirthdayEmailsView()
        case .salespeople:
            SalespeopleView()
        case .emailSettings:
            EmailSettingsSmtpView(superAdminEmail: user.email)
        }
    }
}

private struct TopBrandBar: View {
    let user: CrmUser
    let clientCount: Int
    let onOpenMenu: () -> Void
    let onSignOut: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onOpenMenu) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(BrandTheme.slateInk)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Open navigation menu")

                Image("SilverRayLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 32, alignment: .leading)
                    .accessibilityLabel("Silver Ray Realty")

                Text(user.role.isAdminOrHigher ? "All Clients (\(clientCount))" : "My Clients (\(clientCount))")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(BrandTheme.tealDeep)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(BrandTheme.aquaLight)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .layoutPriority(-1)

                Spacer(minLength: 4)

                Text(user.role.isSuperAdmin ? "Super Admin" : (user.role == .admin ? "Admin" : "Sales"))
                    .font(.caption2.weight(.bold))
                    .foregroundColor(BrandTheme.tealDeep)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(BrandTheme.aquaPill)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Button(action: onSignOut) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(BrandTheme.slateInk)
                        .frame(width: 40, height: 44)
                }
                .accessibilityLabel("Sign Out")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(BrandTheme.surface)

            Divider()
                .overlay(BrandTheme.mintBorder)
        }
    }
}

private struct WebCrmBottomBar: View {
    let activeDestination: CRMMenuDestination
    let onSelect: (CRMMenuDestination) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(BrandTheme.mintBorder)

            HStack(spacing: 4) {
                ForEach(CRMMenuDestination.bottomBarTabs) { tab in
                    let isSelected = activeDestination == tab
                    Button {
                        onSelect(tab)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 17, weight: isSelected ? .semibold : .regular))
                            Text(tab.bottomBarTitle)
                                .font(.caption2.weight(isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundColor(isSelected ? BrandTheme.tealDeep : BrandTheme.slateMid)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(isSelected ? BrandTheme.aquaLight : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 6)
            .background(BrandTheme.surface)
        }
    }
}
