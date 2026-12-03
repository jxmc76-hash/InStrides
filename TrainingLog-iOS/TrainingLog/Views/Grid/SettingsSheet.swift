import SwiftUI
import UserNotifications

struct SettingsSheet: View {
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                syncSection
                Section("Energy Reminder") {
                    DatePicker("Reminder time",
                               selection: $userStore.reminderTime,
                               displayedComponents: .hourAndMinute)
                    .onChange(of: userStore.reminderTime) { _, _ in
                        userStore.persist()
                        Task { await rescheduleReminder() }
                    }
                }

                Section {
                    Toggle("Remind me of planned sessions", isOn: $userStore.sessionReminderEnabled)
                        .onChange(of: userStore.sessionReminderEnabled) { _, _ in userStore.persist() }
                    if userStore.sessionReminderEnabled {
                        DatePicker("Reminder time",
                                   selection: $userStore.sessionReminderTime,
                                   displayedComponents: .hourAndMinute)
                            .onChange(of: userStore.sessionReminderTime) { _, _ in userStore.persist() }
                    }
                } header: {
                    Text("Session Reminder")
                } footer: {
                    Text("A morning notification on days with a planned session you haven't completed.")
                }

                Section {
                    Stepper("Weekly target: \(userStore.weeklySessionTarget) sessions",
                            value: $userStore.weeklySessionTarget, in: 1...14)
                        .onChange(of: userStore.weeklySessionTarget) { _, _ in userStore.persist() }
                } header: {
                    Text("Fitness Score")
                } footer: {
                    Text("Training this many sessions a week scores full marks for consistency.")
                }

                Section {
                    NavigationLink("Advanced") { AdvancedSettings().environmentObject(userStore) }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .full; return f
    }()

    private var syncSection: some View {
        let monitor = SyncMonitor.shared
        return Section {
            if let problem = monitor.problem {
                Label(problem, systemImage: "exclamationmark.icloud.fill")
                    .foregroundStyle(.orange)
            } else if let last = monitor.lastSuccess {
                Label("Synced \(Self.relative.localizedString(for: last, relativeTo: .now))",
                      systemImage: "checkmark.icloud.fill")
                    .foregroundStyle(.green)
            } else {
                Label("Waiting for iCloud…", systemImage: "icloud")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("iCloud Sync")
        } footer: {
            Text("Plans and injuries sync between your iPhone, iPad and Mac through iCloud.")
        }
    }

    private func rescheduleReminder() async {
        await scheduleEnergyReminder(time: userStore.reminderTime,
                                     loggedToday: userStore.energy(for: Calendar.current.startOfDay(for: .now)) != nil)
    }
}

/// Settings most people set once: which workouts ask about improvements, and calendar details.
private struct AdvancedSettings: View {
    @EnvironmentObject var userStore: UserStore

    var body: some View {
        Form {
            Section {
                ForEach(WorkoutType.allCases) { type in
                    Toggle(isOn: Binding(
                        get: { userStore.improvementPromptTypes.contains(type) },
                        set: { on in
                            if on { userStore.improvementPromptTypes.insert(type) }
                            else { userStore.improvementPromptTypes.remove(type) }
                            userStore.persist()
                        })) {
                        Label(type.displayName.capitalized, systemImage: type.icon)
                    }
                }
            } header: {
                Text("Ask About Improvements After")
            } footer: {
                Text("After these workouts you'll be asked if there's anything to improve next time.")
            }

            Section {
                DatePicker("New sessions at", selection: $userStore.defaultSessionTime,
                           displayedComponents: .hourAndMinute)
                    .onChange(of: userStore.defaultSessionTime) { _, _ in userStore.persist() }
                Picker("Session length", selection: $userStore.sessionLengthMinutes) {
                    ForEach([30, 45, 60, 75, 90, 120], id: \.self) { minutes in
                        Text("\(minutes) min").tag(minutes)
                    }
                }
                .onChange(of: userStore.sessionLengthMinutes) { _, _ in userStore.persist() }
            } header: {
                Text("Calendar")
            } footer: {
                Text("The time new plan sessions are set for, and how long each appears in your calendar. Tap the calendar button on the Plan tab to update it.")
            }
        }
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
    }
}
