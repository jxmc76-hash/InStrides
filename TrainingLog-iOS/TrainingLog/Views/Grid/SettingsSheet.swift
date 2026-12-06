import SwiftUI
import UserNotifications

struct SettingsSheet: View {
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                syncSection
                Section {
                    NavigationLink {
                        ThemesListView()
                    } label: {
                        Label("Themes", systemImage: "tag.fill")
                    }
                } footer: {
                    Text("Name a stretch of days, like \u{201C}Marathon build\u{201D}. It's shown beside each day.")
                }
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

// MARK: - Themes

/// Every theme, current and upcoming first, then past ones.
struct ThemesListView: View {
    @ObservedObject private var store = ThemeStore.shared
    @State private var editing: TrainingTheme? = nil
    @State private var confirmDelete: TrainingTheme? = nil

    var body: some View {
        let today = Calendar.current.startOfDay(for: .now)
        let current = store.themes.filter { $0.lastDay >= today }
        let past = store.themes.filter { $0.lastDay < today }
        List {
            if store.themes.isEmpty {
                ContentUnavailableView("No themes yet", systemImage: "tag",
                                       description: Text("Add one to tag a stretch of days, like \u{201C}Knee rehab\u{201D} or \u{201C}Holiday\u{201D}."))
            }
            if !current.isEmpty {
                Section("Current and upcoming") { ForEach(current) { row($0) } }
            }
            if !past.isEmpty {
                Section("Past") { ForEach(past) { row($0) } }
            }
        }
        .navigationTitle("Themes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editing = TrainingTheme(name: "", start: Calendar.current.startOfDay(for: .now))
                } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $editing) { theme in
            ThemeEditSheet(theme: theme)
        }
        .confirmationDialog("Delete \(confirmDelete?.name ?? "theme")?", isPresented: Binding(
            get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let t = confirmDelete { store.delete(t) }
            }
        } message: {
            Text("The tag is taken off those days. Your workouts aren't affected.")
        }
    }

    private func row(_ t: TrainingTheme) -> some View {
        Button { editing = t } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2).fill(t.color).frame(width: 4, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.label).font(.body.weight(.medium)).foregroundStyle(Color.primary)
                    Text(t.dateRange).font(.caption).foregroundStyle(Color.secondary)
                }
                Spacer()
                if t.end == nil {
                    Text("Ongoing").font(.caption2.bold()).foregroundStyle(t.color)
                }
            }
        }
        .swipeActions {
            Button(role: .destructive) { confirmDelete = t } label: { Label("Delete", systemImage: "trash") }
                .tint(.red)
            if t.end == nil {
                Button {
                    var e = t; e.end = Calendar.current.startOfDay(for: .now); store.save(e)
                } label: { Label("End today", systemImage: "flag.checkered") }
                .tint(.orange)
            }
        }
    }
}

/// Add or change a theme.
struct ThemeEditSheet: View {
    @State var theme: TrainingTheme
    @ObservedObject private var store = ThemeStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    private var isNew: Bool { !store.all.contains { $0.id == theme.id } }
    private var canSave: Bool { !theme.name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, e.g. Marathon build", text: $theme.name)
                    TextField("Emoji (optional)", text: Binding(
                        get: { theme.emoji },
                        set: { theme.emoji = String($0.trimmingCharacters(in: .whitespaces).prefix(1)) }
                    ))
                }
                Section("Colour") {
                    HStack {
                        ForEach(TrainingTheme.palette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 30, height: 30)
                                .overlay {
                                    if hex == theme.colorHex {
                                        Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(Circle())
                                .onTapGesture { theme.colorHex = hex }
                                .accessibilityAddTraits(hex == theme.colorHex ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .sensoryFeedback(.selection, trigger: theme.colorHex)
                }
                Section {
                    DatePicker("Starts", selection: $theme.start, displayedComponents: .date)
                    Toggle("Ongoing", isOn: Binding(
                        get: { theme.end == nil },
                        set: { theme.end = $0 ? nil : max(theme.start, Calendar.current.startOfDay(for: .now)) }
                    ))
                    if let end = theme.end {
                        DatePicker("Ends", selection: Binding(get: { end }, set: { theme.end = $0 }),
                                   in: theme.start..., displayedComponents: .date)
                    }
                } footer: {
                    Text("An ongoing theme carries on until you end it.")
                }
                if !isNew {
                    Section {
                        Button("Delete theme", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "New theme" : "Edit theme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let end = theme.end, end < theme.start { theme.end = theme.start }
                        store.save(theme)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .confirmationDialog("Delete \(theme.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.delete(theme); dismiss() }
            } message: {
                Text("The tag is taken off those days. Your workouts aren't affected.")
            }
        }
    }
}
