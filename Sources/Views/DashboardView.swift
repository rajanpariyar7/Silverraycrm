import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var vm: CRMViewModel
    let user: CrmUser
    let onNavigate: (CRMMenuDestination) -> Void

    @State private var showRegisterClient: Bool = false

    private var activeLeadsCount: Int {
        vm.leads.filter {
            let s = $0.status.lowercased()
            return s != "closed" && s != "converted" && s != "lost"
        }.count
    }

    private var convertedLeadsCount: Int {
        vm.leads.filter { $0.stage.lowercased() == "converted" || $0.status.lowercased() == "converted" }.count
    }

    private var openTasksCount: Int {
        vm.tasks.filter {
            let s = $0.status.lowercased()
            return s != "completed" && s != "done"
        }.count
    }

    private var birthdaysThisMonthCount: Int {
        let month = Calendar.current.component(.month, from: Date())
        let monthStr = String(format: "%02d", month)
        return vm.clients.filter { c in
            let dob = c.dateOfBirth
            if dob.count >= 7, dob.contains("-") {
                let parts = dob.split(separator: "-")
                if parts.count >= 2 && String(parts[1]) == monthStr {
                    return true
                }
            }
            return false
        }.count
    }

    private var emailsSentCount: Int {
        vm.emailLogs.filter { $0.status.lowercased() == "sent" }.count
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(user.role.isAdminOrHigher
                         ? "Executive CRM Overview — All Queensland Portfolios"
                         : "My CRM Overview — \(user.name)")
                        .font(.title3.weight(.bold))
                        .foregroundColor(BrandTheme.slateInk)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Real-time visibility across Geebung HQ salespeople, active listings, compliance campaigns, and client birthdays.")
                        .font(.caption)
                        .foregroundColor(BrandTheme.slateMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button {
                        onNavigate(.clients)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.caption.weight(.bold))
                            Text("Register Client")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(BrandTheme.slateInk)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Button {
                        onNavigate(.birthdays)
                    } label: {
                        Text("Birthday Reminders (\(birthdaysThisMonthCount))")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .foregroundColor(BrandTheme.slateInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(BrandTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(BrandTheme.mintBorder, lineWidth: 1)
                            )
                    }
                    Spacer(minLength: 0)
                }

                Divider()
                    .overlay(BrandTheme.mintBorder)

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    spacing: 12
                ) {
                    kpiCard(
                        title: "Total Clients",
                        value: "\(vm.clients.count)",
                        subtitle: "Synced Portfolios",
                        icon: "person.2",
                        iconColor: BrandTheme.tealDeep,
                        action: { onNavigate(.clients) }
                    )
                    kpiCard(
                        title: "Total Active Leads",
                        value: "\(activeLeadsCount)",
                        subtitle: "\(convertedLeadsCount) converted",
                        icon: "briefcase",
                        iconColor: BrandTheme.tealDeep,
                        action: { onNavigate(.leads) }
                    )
                    kpiCard(
                        title: "Follow-ups Due",
                        value: "\(openTasksCount)",
                        subtitle: "Open tasks",
                        icon: "clock",
                        iconColor: Color(hex: 0xD97706),
                        action: { onNavigate(.tasks) }
                    )
                    kpiCard(
                        title: "Emails Sent",
                        value: "\(emailsSentCount)",
                        subtitle: user.role.isAdminOrHigher ? "Logged dispatches" : "Admin log view",
                        icon: "envelope",
                        iconColor: BrandTheme.emeraldAccent,
                        action: { onNavigate(.sendEmail) }
                    )
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Quick Actions")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(BrandTheme.slateInk)

                    quickRow(title: "Send Email Campaign", subtitle: "Brevo SMTP & template dispatch", icon: "envelope.fill") {
                        onNavigate(.sendEmail)
                    }
                    quickRow(title: "Email Templates", subtitle: "\(vm.emailTemplates.count) synced templates", icon: "doc.text.fill") {
                        onNavigate(.emailTemplates)
                    }
                    if user.role.isSuperAdmin {
                        quickRow(
                            title: "Email & SMTP Settings",
                            subtitle: vm.emailSettings.smtpConfigured
                                ? "Cloud Sync Ready · \(vm.emailSettings.smtpHost)"
                                : "Configure Brevo Cloud Sync",
                            icon: "gearshape.fill"
                        ) {
                            onNavigate(.emailSettings)
                        }
                    }
                }
                .brandCard()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 28)
        }
        .background(BrandTheme.windowBg)
    }

    private func kpiCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        iconColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(title)
                        .font(.caption.weight(.medium))
                        .foregroundColor(BrandTheme.slateMuted)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(iconColor)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(value)
                        .font(.title.weight(.bold))
                        .foregroundColor(BrandTheme.slateInk)
                    Spacer()
                    Text(subtitle)
                        .font(.caption2.weight(.medium))
                        .foregroundColor(BrandTheme.tealDeep)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .brandCard()
        }
        .buttonStyle(.plain)
    }

    private func quickRow(title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(BrandTheme.tealDeep)
                    .frame(width: 36, height: 36)
                    .background(BrandTheme.aquaLight)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(BrandTheme.slateInk)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(BrandTheme.slateMuted)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(BrandTheme.slateMuted)
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}
