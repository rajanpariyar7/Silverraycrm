import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var vm: CRMViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Branded Portfolio Header Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image("SilverRayLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(height: 36)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            Spacer()
                            Text(vm.currentUser.role.rawValue)
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(SilverRayTheme.aquaMint)
                                .foregroundStyle(SilverRayTheme.inkBlack)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        Text("Welcome, \(vm.currentUser.name)")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(vm.currentUser.role.isAdminOrHigher ? "Executive Portfolio · All Queensland Clients" : "Salesperson Portfolio · Assigned Clients Only")
                            .font(.caption)
                            .foregroundStyle(SilverRayTheme.aquaMint)
                    }
                    .padding(18)
                    .background(SilverRayTheme.inkBlack)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    if !vm.statusMessage.isEmpty {
                        Text(vm.statusMessage)
                            .font(.footnote)
                            .foregroundStyle(SilverRayTheme.deepTeal)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SilverRayTheme.aquaSoft)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(SilverRayTheme.aquaMint, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    // KPI Grid
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        KPICard(title: "Visible Clients", value: "\(vm.visibleClients.count)", subtitle: "\(vm.visibleClients.filter { $0.marketingConsent }.count) subscribed")
                        KPICard(title: "Active Leads", value: "\(vm.visibleLeads.count)", subtitle: "Pipeline active")
                        KPICard(title: "Open Tasks", value: "\(vm.visibleTasks.filter { !$0.completed }.count)", subtitle: "Due follow-ups")
                        KPICard(title: "Birthdays (30d)", value: "\(vm.upcomingBirthdays.count)", subtitle: "Upcoming wishes")
                    }

                    // Upcoming Birthdays Quick Wishes
                    if !vm.upcomingBirthdays.isEmpty {
                        Text("Upcoming Client Birthdays")
                            .font(.headline)
                            .foregroundStyle(SilverRayTheme.inkBlack)

                        ForEach(vm.upcomingBirthdays.prefix(3)) { b in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(b.client.fullName)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(SilverRayTheme.inkBlack)
                                    Text("\(b.nextBirthdayDisplay) · Turning \(b.turningAge) · \(b.daysUntil == 0 ? "Today!" : "In \(b.daysUntil)d")")
                                        .font(.caption)
                                        .foregroundStyle(SilverRayTheme.deepTeal)
                                }
                                Spacer()
                                Button {
                                    vm.sendBirthdayWishes(client: b.client)
                                } label: {
                                    Label("Wish", systemImage: "gift.fill")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(SilverRayTheme.aquaMint)
                                        .foregroundStyle(SilverRayTheme.inkBlack)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                            .padding(14)
                            .background(Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(SilverRayTheme.borderMint, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }

                    // Recent Activity Timeline
                    if !vm.communicationLogs.isEmpty {
                        Text("Recent Communication History")
                            .font(.headline)
                            .foregroundStyle(SilverRayTheme.inkBlack)

                        ForEach(vm.communicationLogs.prefix(4)) { log in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("\(log.channel) · \(log.clientName)")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(SilverRayTheme.inkBlack)
                                    Spacer()
                                    Text(log.timestamp)
                                        .font(.caption2)
                                        .foregroundStyle(SilverRayTheme.textMuted)
                                }
                                Text(log.subject)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(SilverRayTheme.deepTeal)
                                Text(log.summary)
                                    .font(.caption)
                                    .foregroundStyle(SilverRayTheme.textMuted)
                                    .lineLimit(2)
                            }
                            .padding(14)
                            .background(Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(SilverRayTheme.borderMint, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding()
            }
            .background(SilverRayTheme.surfaceMint)
            .navigationTitle("Silver Ray CRM")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await vm.syncFromFirestore() }
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        vm.signOut()
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .foregroundStyle(.red)
                    }
                }
            }
        }
    }
}

private struct KPICard: View {
    let title: String
    let value: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(SilverRayTheme.textMuted)
            Text(value)
                .font(.title2.bold())
                .foregroundStyle(SilverRayTheme.inkBlack)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(SilverRayTheme.deepTeal)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.white)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(SilverRayTheme.borderMint, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
