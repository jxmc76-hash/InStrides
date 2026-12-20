import SwiftUI
import SwiftData
import UserNotifications

struct SettingsSheet: View {
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppAccent.storageKey) private var accent: AppAccent = .teal
    @State private var accentWhenOpened: AppAccent? = nil

    var body: some View {
        NavigationStack {
            Form {
                syncSection
                Section {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 14) {
                        ForEach(AppAccent.allCases) { a in
                            Button { accent = a } label: {
                                Circle()
                                    .fill(LinearGradient(colors: [a.color, a.dark], startPoint: .top, endPoint: .bottom))
                                    .frame(width: 38, height: 38)
                                    .overlay {
                                        if a == accent {
                                            Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(.white)
                                        }
                                    }
                                    .overlay(Circle().stroke(a == accent ? a.color : .clear, lineWidth: 2).padding(-4))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(a.name)
                            .accessibilityAddTraits(a == accent ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("App colour")
                } footer: {
                    Text("\(accent.name). Used for buttons, highlights and the Overview dashboard.")
                }
                Section {
                    NavigationLink {
                        ThemesListView()
                    } label: {
                        Label("Themes", systemImage: "tag.fill")
                    }
                } footer: {
                    Text("Name a stretch of days, like \u{201C}Marathon build\u{201D}. It's shown beside each day.")
                }
                Section {
                    NavigationLink {
                        ActivityGroupsView().environmentObject(userStore)
                    } label: {
                        Label("Activity groups", systemImage: "square.grid.2x2.fill")
                    }
                } footer: {
                    Text("Choose which activities count as cardio, strength, stretching or mind.")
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
            .tint(accent.color)
            .onAppear { if accentWhenOpened == nil { accentWhenOpened = accent } }
            .onDisappear {
                // Repaint the whole app in the new colour once Settings closes.
                if accent != accentWhenOpened { NotificationCenter.default.post(name: .appAccentChanged, object: nil) }
                accentWhenOpened = nil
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

/// Picks the group each activity counts towards.
private struct ActivityGroupsView: View {
    @EnvironmentObject var userStore: UserStore

    var body: some View {
        Form {
            Section {
                ForEach(WorkoutType.allCases) { type in
                    Picker(selection: Binding(
                        get: { userStore.group(for: type) },
                        set: { userStore.setGroup($0, for: type) }
                    )) {
                        ForEach(ActivityGroup.allCases) { Text($0.name).tag($0) }
                    } label: {
                        Label(type.displayName.capitalized, systemImage: type.icon)
                    }
                }
            } footer: {
                Text("This only changes how totals are added up on Overview, By quarter and Trends. Your workouts stay the same.")
            }
        }
        .navigationTitle("Activity groups")
        .navigationBarTitleDisplayMode(.inline)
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

    @ViewBuilder
    private func row(_ t: TrainingTheme) -> some View {
        let started = Calendar.current.startOfDay(for: t.start) <= Calendar.current.startOfDay(for: .now)
        Group {
            if started {
                NavigationLink { ThemeRecapView(theme: t) } label: { rowLabel(t) }
            } else {
                Button { editing = t } label: { rowLabel(t) }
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

    private func rowLabel(_ t: TrainingTheme) -> some View {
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
}

/// Add or change a theme.
struct ThemeEditSheet: View {
    @State var theme: TrainingTheme
    @ObservedObject private var store = ThemeStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    private var isNew: Bool { !store.all.contains { $0.id == theme.id } }
    private var canSave: Bool { !theme.name.trimmingCharacters(in: .whitespaces).isEmpty && blocking.isEmpty }

    /// Only one theme runs at a time. Earlier themes that run into this one are ended the
    /// day before it starts; a theme starting on or after this one's start has to be
    /// avoided by changing the dates.
    private var clashes: [TrainingTheme] { store.clashes(with: theme) }
    private var toEnd: [TrainingTheme] {
        let start = Calendar.current.startOfDay(for: theme.start)
        return clashes.filter { Calendar.current.startOfDay(for: $0.start) < start }
    }
    private var blocking: [TrainingTheme] {
        let start = Calendar.current.startOfDay(for: theme.start)
        return clashes.filter { Calendar.current.startOfDay(for: $0.start) >= start }
    }
    private var dayBeforeStart: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: theme.start)) ?? theme.start
    }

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
                    VStack(alignment: .leading, spacing: 6) {
                        Text("An ongoing theme carries on until you end it. Only one theme runs at a time.")
                        ForEach(toEnd) { t in
                            Label("Saving ends \u{201C}\(t.name)\u{201D} on \(dayBeforeStart.formatted(.dateTime.day().month(.abbreviated))).",
                                  systemImage: "info.circle")
                                .foregroundStyle(.orange)
                        }
                        ForEach(blocking) { t in
                            Label("Overlaps \u{201C}\(t.name)\u{201D} (\(t.dateRange)). End this theme before it starts.",
                                  systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.red)
                        }
                    }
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
                        for var t in toEnd {
                            t.end = max(Calendar.current.startOfDay(for: t.start), dayBeforeStart)
                            store.save(t)
                        }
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

// MARK: - Theme recap

/// Totals and averages for a stretch of days.
struct PeriodStats {
    let days: Int
    let minutes: Int
    let sessions: Int
    let runKm: Double
    let minutesByType: [WorkoutType: Int]
    let sleepHours: Double?
    let sleepScore: Double?
    let energy: Double?
    let healthyDays: Int
    let eatingLogged: Int
    let pain: Double?
    let painPeak: Int?

    @MainActor
    init(from start: Date, to last: Date, data: [DailyHealthData], userStore: UserStore, injuries: [Injury]) {
        let cal = Calendar.current
        let s = cal.startOfDay(for: start), l = cal.startOfDay(for: last)
        days = max(1, (cal.dateComponents([.day], from: s, to: l).day ?? 0) + 1)
        let inRange = data.filter { let d = cal.startOfDay(for: $0.date); return d >= s && d <= l }
        let workouts = inRange.flatMap(\.workouts)
        minutes = workouts.map(\.durationMinutes).reduce(0, +)
        sessions = workouts.count
        runKm = workouts.filter { $0.type == .run }.compactMap(\.distanceKm).reduce(0, +)
        minutesByType = Dictionary(grouping: workouts, by: \.type).mapValues { $0.map(\.durationMinutes).reduce(0, +) }
        let sleeps = inRange.compactMap(\.sleep)
        sleepHours = sleeps.isEmpty ? nil : sleeps.map(\.totalMinutes).reduce(0, +) / Double(sleeps.count) / 60
        sleepScore = sleeps.isEmpty ? nil : Double(sleeps.map(\.score).reduce(0, +)) / Double(sleeps.count)
        var energies: [Int] = [], healthy = 0, logged = 0
        var day = s
        while day <= l {
            if let e = userStore.energy(for: day) { energies.append(e) }
            if let a = userStore.ateHealthily(on: day) { logged += 1; if a { healthy += 1 } }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        energy = energies.isEmpty ? nil : Double(energies.reduce(0, +)) / Double(energies.count)
        healthyDays = healthy
        eatingLogged = logged
        let pains = injuries.filter { let d = cal.startOfDay(for: $0.date); return d >= s && d <= l }.map(\.pain)
        pain = pains.isEmpty ? nil : Double(pains.reduce(0, +)) / Double(pains.count)
        painPeak = pains.max()
    }
}

/// How a theme went: its totals and averages next to the same number of days just before it.
struct ThemeRecapView: View {
    let theme: TrainingTheme
    @Environment(HealthKitManager.self) private var hk
    @EnvironmentObject var userStore: UserStore
    @Query private var injuries: [Injury]
    @State private var editing: TrainingTheme? = nil

    private var cal: Calendar { Calendar.current }
    private var start: Date { cal.startOfDay(for: theme.start) }
    private var last: Date { min(theme.lastDay, cal.startOfDay(for: .now)) }
    private var isFinished: Bool { theme.lastDay < cal.startOfDay(for: .now) }

    var body: some View {
        let now = PeriodStats(from: start, to: last, data: hk.dailyData, userStore: userStore, injuries: injuries)
        let beforeEnd = cal.date(byAdding: .day, value: -1, to: start) ?? start
        let beforeStart = cal.date(byAdding: .day, value: -(now.days - 1), to: beforeEnd) ?? beforeEnd
        let before = PeriodStats(from: beforeStart, to: beforeEnd, data: hk.dailyData, userStore: userStore, injuries: injuries)
        let f = Date.FormatStyle.dateTime.day().month(.abbreviated)

        List {
            Section {
                HStack(spacing: 12) {
                    Text(theme.emoji.isEmpty ? "🏷️" : theme.emoji)
                        .font(.title)
                        .frame(width: 52, height: 52)
                        .background(.white.opacity(0.22), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isFinished ? "THEME RECAP" : "SO FAR")
                            .font(.caption2.weight(.semibold)).tracking(0.6)
                            .foregroundStyle(.white.opacity(0.8))
                        Text(theme.name).font(.title3.bold()).foregroundStyle(.white)
                        Text("\(theme.dateRange) · \(now.days) \(now.days == 1 ? "day" : "days")")
                            .font(.caption).foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [theme.color, theme.color.opacity(0.78)],
                                           startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 18))
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                compareRow("Training", now: Double(now.minutes), before: Double(before.minutes), text: { hoursText(Int($0)) })
                compareRow("Sessions", now: Double(now.sessions), before: Double(before.sessions), text: { "\(Int($0))" })
                compareRow("Running", now: now.runKm, before: before.runKm, text: { String(format: "%.0f km", $0) })
                compareRow("Sleep", now: now.sleepHours, before: before.sleepHours, text: { String(format: "%.1f h a night", $0) })
                compareRow("Sleep score", now: now.sleepScore, before: before.sleepScore, text: { String(format: "%.0f", $0) })
                compareRow("Energy", now: now.energy, before: before.energy, text: { String(format: "%.1f / 10", $0) })
                compareRow("Ate healthily", now: now.eatingLogged > 0 ? Double(now.healthyDays) : nil,
                           before: before.eatingLogged > 0 ? Double(before.healthyDays) : nil,
                           text: { "\(Int($0)) \(Int($0) == 1 ? "day" : "days")" })
                if now.pain != nil || before.pain != nil {
                    compareRow("Average pain", now: now.pain, before: before.pain, lowerIsBetter: true,
                               text: { String(format: "%.1f / 10", $0) })
                }
            } header: {
                Text("Compared with the \(now.days) days before")
            } footer: {
                Text("Before: \(beforeStart.formatted(f)) – \(beforeEnd.formatted(f)).")
            }

            let types = WorkoutType.allCases.filter { (now.minutesByType[$0] ?? 0) + (before.minutesByType[$0] ?? 0) > 0 }
            if !types.isEmpty {
                Section("By activity") {
                    ForEach(types, id: \.self) { t in
                        compareRow(t.displayName.capitalized, icon: t.icon, tint: t.color,
                                   now: Double(now.minutesByType[t] ?? 0), before: Double(before.minutesByType[t] ?? 0),
                                   text: { hoursText(Int($0)) })
                    }
                }
            }
        }
        .navigationTitle(isFinished ? "Recap" : "So far")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { editing = ThemeStore.shared.themes.first { $0.id == theme.id } ?? theme }
            }
        }
        .sheet(item: $editing) { ThemeEditSheet(theme: $0) }
    }

    /// One measure: this period's value, then the period before and a green/red arrow.
    @ViewBuilder
    private func compareRow(_ title: String, icon: String? = nil, tint: Color = .secondary,
                            now: Double?, before: Double?, lowerIsBetter: Bool = false,
                            text: @escaping (Double) -> String) -> some View {
        HStack(spacing: 10) {
            if let icon {
                Image(systemName: icon).foregroundStyle(tint).frame(width: 22)
            }
            Text(title).foregroundStyle(Color.primary)
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(now.map(text) ?? "–").font(.body.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(Color.primary)
                if let before {
                    HStack(spacing: 3) {
                        if let now, abs(now - before) > 0.05 * max(abs(before), 1) {
                            let up = now > before
                            Image(systemName: up ? "arrow.up" : "arrow.down")
                                .foregroundStyle(up != lowerIsBetter ? Color.green : Color.red)
                        }
                        Text("was \(text(before))").foregroundStyle(Color.secondary)
                    }
                    .font(.caption)
                }
            }
        }
    }
}

/// Shown on Overview for a week after a theme ends: a link to how it went.
struct ThemeRecapLink: View {
    let theme: TrainingTheme
    let onDismiss: () -> Void

    var body: some View {
        NavigationLink { ThemeRecapView(theme: theme) } label: {
            HStack(spacing: 10) {
                Text(theme.emoji.isEmpty ? "🏁" : theme.emoji)
                    .frame(width: 24, height: 24)
                    .background(theme.color.opacity(0.15), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(theme.name) finished")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Text("See how it went")
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide")
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(theme.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}
