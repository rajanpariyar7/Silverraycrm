import SwiftUI

struct LeadsListView: View {
    @EnvironmentObject private var vm: CRMViewModel

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Sales Pipeline / Leads (\(vm.leads.count))")
                        .font(.headline)
                        .foregroundColor(BrandTheme.slateInk)
                    Spacer()
                    Button {
                        Task { await vm.refreshAllData() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(BrandTheme.tealDeep)
                            .frame(width: 40, height: 40)
                    }
                    .accessibilityLabel("Refresh leads")
                }

                if vm.leads.isEmpty {
                    emptyCard(title: "No leads synced yet", subtitle: "Leads created in the Web CRM appear here automatically.")
                } else {
                    ForEach(vm.leads) { lead in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(lead.clientName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(BrandTheme.slateInk)
                                    .lineLimit(1)
                                Spacer()
                                statusPill(lead.stage, tint: BrandTheme.tealDeep, bg: BrandTheme.aquaLight)
                            }
                            if !lead.propertyInterest.isEmpty {
                                Text(lead.propertyInterest)
                                    .font(.caption)
                                    .foregroundColor(BrandTheme.slateMid)
                            }
                            HStack {
                                if !lead.assignedSalespersonName.isEmpty {
                                    Text("Agent: \(lead.assignedSalespersonName)")
                                        .font(.caption2)
                                        .foregroundColor(BrandTheme.slateMuted)
                                }
                                Spacer()
                                if !lead.estimatedValue.isEmpty {
                                    Text(lead.estimatedValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(BrandTheme.emeraldAccent)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard()
                    }
                }
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
    }
}

struct TasksListView: View {
    @EnvironmentObject private var vm: CRMViewModel

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("My Tasks (\(vm.tasks.count))")
                        .font(.headline)
                        .foregroundColor(BrandTheme.slateInk)
                    Spacer()
                    Button {
                        Task { await vm.refreshAllData() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(BrandTheme.tealDeep)
                            .frame(width: 40, height: 40)
                    }
                    .accessibilityLabel("Refresh tasks")
                }

                if vm.tasks.isEmpty {
                    emptyCard(title: "No tasks assigned", subtitle: "Follow-up tasks from the Web CRM sync automatically.")
                } else {
                    ForEach(vm.tasks) { task in
                        let done = task.status.lowercased() == "completed" || task.status.lowercased() == "done"
                        HStack(alignment: .top, spacing: 10) {
                            Button {
                                vm.toggleTaskCompletion(task)
                            } label: {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundColor(done ? BrandTheme.emeraldAccent : BrandTheme.tealDeep)
                                    .frame(width: 36, height: 36)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(done ? "Mark open" : "Mark completed")

                            VStack(alignment: .leading, spacing: 4) {
                                Text(task.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(done ? BrandTheme.slateMuted : BrandTheme.slateInk)
                                    .strikethrough(done)
                                if !task.clientName.isEmpty {
                                    Text("Client: \(task.clientName)")
                                        .font(.caption)
                                        .foregroundColor(BrandTheme.slateMid)
                                }
                                HStack(spacing: 8) {
                                    if !task.dueDate.isEmpty {
                                        Text("Due: \(task.dueDate)")
                                            .font(.caption2.weight(.medium))
                                            .foregroundColor(BrandTheme.tealDeep)
                                    }
                                    statusPill(task.priority, tint: BrandTheme.slateInk, bg: BrandTheme.windowBg)
                                }
                            }
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard()
                    }
                }
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
    }
}

struct BirthdaysListView: View {
    @EnvironmentObject private var vm: CRMViewModel

    private var birthdayClients: [CrmClient] {
        vm.clients.filter { !$0.dateOfBirth.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.dateOfBirth < $1.dateOfBirth }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Client Birthdays (\(birthdayClients.count))")
                    .font(.headline)
                    .foregroundColor(BrandTheme.slateInk)

                if birthdayClients.isEmpty {
                    emptyCard(title: "No birthdays recorded", subtitle: "Add client Date of Birth values to track birthday reminders.")
                } else {
                    ForEach(birthdayClients) { client in
                        HStack {
                            Image(systemName: "gift.fill")
                                .foregroundColor(BrandTheme.tealDeep)
                                .frame(width: 36, height: 36)
                                .background(BrandTheme.aquaLight)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(client.fullName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(BrandTheme.slateInk)
                                Text(client.email)
                                    .font(.caption)
                                    .foregroundColor(BrandTheme.slateMuted)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(client.dateOfBirth)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(BrandTheme.tealDeep)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard()
                    }
                }
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
    }
}

struct EmailHistoryCampaignsView: View {
    @EnvironmentObject private var vm: CRMViewModel
    let user: CrmUser
    let title: String

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("\(title) (\(vm.emailLogs.count))")
                        .font(.headline)
                        .foregroundColor(BrandTheme.slateInk)
                    Spacer()
                    Button {
                        Task { await vm.refreshAllData() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(BrandTheme.tealDeep)
                            .frame(width: 40, height: 40)
                    }
                    .accessibilityLabel("Refresh logs")
                }

                if !user.role.isAdminOrHigher {
                    emptyCard(title: "Admin access required", subtitle: "Full outbound email history is visible to Admin and Super Admin accounts.")
                } else if vm.emailLogs.isEmpty {
                    emptyCard(title: "No email logs yet", subtitle: "Dispatched emails and campaigns appear here in real time.")
                } else {
                    ForEach(vm.emailLogs) { log in
                        let sent = log.status.lowercased() == "sent"
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(log.subject)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(BrandTheme.slateInk)
                                    .lineLimit(1)
                                Spacer()
                                statusPill(
                                    log.status.capitalized,
                                    tint: sent ? BrandTheme.emeraldAccent : BrandTheme.errorCrimson,
                                    bg: sent ? BrandTheme.successContainer : BrandTheme.errorContainer
                                )
                            }
                            Text(log.recipientEmail)
                                .font(.caption)
                                .foregroundColor(BrandTheme.slateMid)
                                .lineLimit(1)
                            HStack {
                                Text(log.provider)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(BrandTheme.tealDeep)
                                Spacer()
                                Text(log.timestamp)
                                    .font(.caption2)
                                    .foregroundColor(BrandTheme.slateMuted)
                            }
                            if !log.error.isEmpty {
                                Text(log.error)
                                    .font(.caption2)
                                    .foregroundColor(BrandTheme.errorCrimson)
                                    .lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard()
                    }
                }
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
    }
}

struct ReportsView: View {
    @EnvironmentObject private var vm: CRMViewModel

    private var classificationCounts: [(String, Int)] {
        var counts: [String: Int] = [:]
        for c in vm.clients {
            counts[c.classification, default: 0] += 1
        }
        return counts.sorted { $0.value > $1.value }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Reports & Portfolio Breakdown")
                    .font(.headline)
                    .foregroundColor(BrandTheme.slateInk)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Totals")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(BrandTheme.slateInk)
                    reportRow("Total Clients", "\(vm.clients.count)")
                    reportRow("Active Leads", "\(vm.leads.count)")
                    reportRow("Follow-up Tasks", "\(vm.tasks.count)")
                    reportRow("Email Templates", "\(vm.emailTemplates.count)")
                    reportRow("Emails Logged", "\(vm.emailLogs.count)")
                }
                .brandCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Clients by Classification")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(BrandTheme.slateInk)
                    ForEach(classificationCounts, id: \.0) { item in
                        reportRow(item.0, "\(item.1)")
                    }
                }
                .brandCard()
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
    }

    private func reportRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundColor(BrandTheme.slateMid)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundColor(BrandTheme.slateInk)
        }
        .padding(.vertical, 3)
    }
}

struct BulkSmsView: View {
    @EnvironmentObject private var vm: CRMViewModel

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Bulk SMS & Offers")
                    .font(.headline)
                    .foregroundColor(BrandTheme.slateInk)

                Text("SMS Templates (\(vm.smsTemplates.count))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(BrandTheme.tealDeep)

                if vm.smsTemplates.isEmpty {
                    emptyCard(title: "No SMS templates yet", subtitle: "SMS templates managed in the Web CRM appear here.")
                } else {
                    ForEach(vm.smsTemplates) { sms in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(sms.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(BrandTheme.slateInk)
                            Text(sms.message)
                                .font(.caption)
                                .foregroundColor(BrandTheme.slateMid)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard()
                    }
                }

                Text("Campaigns (\(vm.smsCampaigns.count))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(BrandTheme.tealDeep)

                if vm.smsCampaigns.isEmpty {
                    emptyCard(title: "No SMS campaigns recorded", subtitle: "Completed bulk SMS broadcasts will sync here.")
                } else {
                    ForEach(vm.smsCampaigns) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(c.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(BrandTheme.slateInk)
                                Spacer()
                                statusPill(c.status, tint: BrandTheme.emeraldAccent, bg: BrandTheme.successContainer)
                            }
                            Text(c.message)
                                .font(.caption)
                                .foregroundColor(BrandTheme.slateMid)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard()
                    }
                }
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
    }
}

struct BirthdayEmailsView: View {
    @EnvironmentObject private var vm: CRMViewModel

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Automated Birthday Emails")
                    .font(.headline)
                    .foregroundColor(BrandTheme.slateInk)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Automation Status")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(BrandTheme.slateInk)
                        Spacer()
                        statusPill(
                            vm.birthdayEmailConfig.enabled ? "Enabled" : "Paused",
                            tint: vm.birthdayEmailConfig.enabled ? BrandTheme.emeraldAccent : BrandTheme.slateMuted,
                            bg: vm.birthdayEmailConfig.enabled ? BrandTheme.successContainer : BrandTheme.windowBg
                        )
                    }
                    Text("Subject: \(vm.birthdayEmailConfig.subject)")
                        .font(.caption)
                        .foregroundColor(BrandTheme.slateMid)
                    Text("Sender: \(vm.birthdayEmailConfig.senderName) <\(vm.birthdayEmailConfig.senderEmail)>")
                        .font(.caption)
                        .foregroundColor(BrandTheme.slateMuted)
                    Text("Delivery Engine: \(vm.birthdayEmailConfig.provider) (Cloud Synced)")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(BrandTheme.tealDeep)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .brandCard()
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
    }
}

struct SalespeopleView: View {
    @EnvironmentObject private var vm: CRMViewModel

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Salespeople & Staff (\(vm.staffMembers.count))")
                    .font(.headline)
                    .foregroundColor(BrandTheme.slateInk)

                if vm.staffMembers.isEmpty {
                    emptyCard(title: "No staff loaded", subtitle: "Pull down or refresh to sync staff records.")
                } else {
                    ForEach(vm.staffMembers) { member in
                        HStack(spacing: 12) {
                            Text(member.initials)
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(BrandTheme.slateInk)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(BrandTheme.slateInk)
                                    .lineLimit(1)
                                Text(member.email)
                                    .font(.caption)
                                    .foregroundColor(BrandTheme.slateMuted)
                                    .lineLimit(1)
                                Text(member.branch)
                                    .font(.caption2)
                                    .foregroundColor(BrandTheme.slateMid)
                            }
                            Spacer()
                            statusPill(member.role.displayLabel, tint: BrandTheme.tealDeep, bg: BrandTheme.aquaPill)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard()
                    }
                }
            }
            .padding(16)
        }
        .background(BrandTheme.windowBg)
    }
}

private func emptyCard(title: String, subtitle: String) -> some View {
    VStack(spacing: 6) {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundColor(BrandTheme.slateInk)
        Text(subtitle)
            .font(.caption)
            .foregroundColor(BrandTheme.slateMuted)
            .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 18)
    .brandCard()
}

private func statusPill(_ text: String, tint: Color, bg: Color) -> some View {
    Text(text)
        .font(.caption2.weight(.semibold))
        .foregroundColor(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
}
