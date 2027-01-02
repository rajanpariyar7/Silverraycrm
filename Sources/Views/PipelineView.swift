import SwiftUI

struct PipelineView: View {
    @EnvironmentObject private var vm: CRMViewModel
    @State private var segment = 0
    @State private var showingNewLead = false
    @State private var showingNewTask = false

    @State private var newLeadTitle = ""
    @State private var newLeadAddress = ""
    @State private var newLeadValue = "950000"

    @State private var newTaskTitle = ""
    @State private var newTaskClient = ""
    @State private var newTaskTime = "02:00 PM"

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $segment) {
                    Text("Leads (\(vm.visibleLeads.count))").tag(0)
                    Text("Tasks (\(vm.visibleTasks.filter { !$0.completed }.count))").tag(1)
                    Text("Birthdays (\(vm.upcomingBirthdays.count))").tag(2)
                }
                .pickerStyle(.segmented)
                .padding()
                .background(SilverRayTheme.surfaceMint)

                if segment == 0 {
                    List(vm.visibleLeads) { lead in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(lead.title)
                                    .font(.headline)
                                    .foregroundStyle(SilverRayTheme.inkBlack)
                                Spacer()
                                Text(lead.stage.label)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(SilverRayTheme.aquaSoft)
                                    .foregroundStyle(SilverRayTheme.deepTeal)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            Text("\(lead.clientName) · \(lead.propertyAddress)")
                                .font(.caption)
                                .foregroundStyle(SilverRayTheme.textMuted)
                            HStack {
                                Text("$\(lead.estimatedValueAud.formatted()) AUD")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(SilverRayTheme.inkBlack)
                                Spacer()
                                if lead.stage != .settled {
                                    Button("Advance Stage") {
                                        vm.advanceLeadStage(leadId: lead.id)
                                    }
                                    .font(.caption.bold())
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listStyle(.plain)
                } else if segment == 1 {
                    List(vm.visibleTasks) { task in
                        HStack {
                            Button {
                                vm.toggleTaskCompleted(taskId: task.id)
                            } label: {
                                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(task.completed ? SilverRayTheme.deepTeal : SilverRayTheme.textMuted)
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(task.title)
                                    .font(.subheadline.weight(.semibold))
                                    .strikethrough(task.completed)
                                Text("\(task.clientName) · \(task.dueDate) at \(task.dueTime)")
                                    .font(.caption)
                                    .foregroundStyle(SilverRayTheme.textMuted)
                            }
                            Spacer()
                            Text(task.priority.label)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(task.priority == .high ? Color.red.opacity(0.12) : SilverRayTheme.aquaSoft)
                                .foregroundStyle(task.priority == .high ? Color.red : SilverRayTheme.deepTeal)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .padding(.vertical, 4)
                    }
                    .listStyle(.plain)
                } else {
                    List(vm.upcomingBirthdays) { b in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(b.client.fullName)
                                    .font(.headline)
                                Text("\(b.nextBirthdayDisplay) · Turning \(b.turningAge)")
                                    .font(.caption)
                                    .foregroundStyle(SilverRayTheme.deepTeal)
                                Text("\(b.daysUntil == 0 ? "Birthday Today!" : "In \(b.daysUntil) days") · \(b.client.mobile)")
                                    .font(.caption2)
                                    .foregroundStyle(SilverRayTheme.textMuted)
                            }
                            Spacer()
                            Button("Send Wishes") {
                                vm.sendBirthdayWishes(client: b.client)
                            }
                            .font(.caption.bold())
                            .buttonStyle(.borderedProminent)
                            .tint(SilverRayTheme.inkBlack)
                        }
                        .padding(.vertical, 4)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Pipeline & Tasks")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if segment == 0 {
                        Button { showingNewLead = true } label: { Image(systemName: "plus.circle.fill") }
                    } else if segment == 1 {
                        Button { showingNewTask = true } label: { Image(systemName: "plus.circle.fill") }
                    }
                }
            }
            .alert("Create Real Estate Lead", isPresented: $showingNewLead) {
                TextField("Lead Title", text: $newLeadTitle)
                TextField("Property Address", text: $newLeadAddress)
                TextField("Estimated Value (AUD)", text: $newLeadValue)
                    .keyboardType(.numberPad)
                Button("Create") {
                    vm.addLead(
                        title: newLeadTitle.isEmpty ? "Property Inquiry" : newLeadTitle,
                        propertyAddress: newLeadAddress.isEmpty ? "Geebung QLD 4034" : newLeadAddress,
                        estimatedValueAud: Int(newLeadValue) ?? 950_000
                    )
                    newLeadTitle = ""
                    newLeadAddress = ""
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Schedule Follow-Up Task", isPresented: $showingNewTask) {
                TextField("Task Title", text: $newTaskTitle)
                TextField("Client Name", text: $newTaskClient)
                TextField("Due Time (e.g. 02:00 PM)", text: $newTaskTime)
                Button("Save") {
                    vm.addTask(
                        title: newTaskTitle.isEmpty ? "Client follow-up call" : newTaskTitle,
                        clientName: newTaskClient,
                        dueTime: newTaskTime,
                        priority: .high
                    )
                    newTaskTitle = ""
                    newTaskClient = ""
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}
