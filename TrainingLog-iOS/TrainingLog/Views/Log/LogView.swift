import SwiftUI
import SwiftData

struct LogView: View {
    @Environment(HealthKitManager.self) private var hk
    @EnvironmentObject var userStore: UserStore
    @EnvironmentObject var todoStore: TodoStore
    @State private var energyPickerDate: Date? = nil
    @State private var selectedWorkouts: [HealthWorkout]? = nil
    @State private var section: LogSection = .sessions

    enum LogSection: Hashable { case sessions, todo }

    var body: some View {
        NavigationStack {
            Group {
                switch section {
                case .sessions: sessionsList
                case .todo: TodoListView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Section", selection: $section) {
                        Text("Diary").tag(LogSection.sessions)
                        Text(todoStore.openItems.isEmpty ? "To-Do" : "To-Do (\(todoStore.openItems.count))")
                            .tag(LogSection.todo)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 240)
                }
            }
            .navigationTitle("Log")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: Binding(
                get: { energyPickerDate.map { EnergyPickerItem(date: $0) } },
                set: { _ in energyPickerDate = nil }
            )) { item in
                EnergyPickerSheet(date: item.date)
                    .environmentObject(userStore)
                    .environment(hk)
            }
            .sheet(item: Binding(
                get: { selectedWorkouts.map { SelectedWorkoutsItem(workouts: $0) } },
                set: { _ in selectedWorkouts = nil }
            )) { item in
                WorkoutDetailSheet(workouts: item.workouts)
                    .environmentObject(userStore)
                    .environment(hk)
            }
        }
    }

    private var sessionsList: some View {
            ScrollView {
                VStack(spacing: 0) {
                EatingStreakBanner()
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    let grouped = groupByWeek(hk.dailyData)
                    ForEach(grouped, id: \.week) { group in
                        Section {
                            ForEach(group.days) { day in
                                DayLogCard(
                                    day: day,
                                    weight: carryForwardWeight[day.date],
                                    vo2: carryForwardVO2[day.date],
                                    onTapEnergy: { energyPickerDate = day.date },
                                    onTapWorkout: { selectedWorkouts = $0 }
                                )
                                .padding(.horizontal, 16)
                                .padding(.vertical, 4)
                            }
                        } header: {
                            weekSummaryHeader(for: group.days)
                        }
                    }
                }
                .padding(.bottom, 32)
                }
                .contentWidth(760)
            }
            .refreshable { await hk.fetchAll() }
    }

    private var carryForwardWeight: [Date: Double] {
        var result: [Date: Double] = [:]
        var last: Double? = nil
        for day in hk.dailyData.reversed() {
            if let w = day.weight { last = w }
            result[day.date] = last
        }
        return result
    }

    private var carryForwardVO2: [Date: Double] {
        var result: [Date: Double] = [:]
        var last: Double? = nil
        for day in hk.dailyData.reversed() {
            if let v = day.vo2Max { last = v }
            result[day.date] = last
        }
        return result
    }

    private func weekLabel(for days: [DailyHealthData]) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "d MMM"
        let sorted = days.sorted { $0.date < $1.date }
        guard let first = sorted.first, let last = sorted.last else { return "" }
        let d1 = Calendar.current.component(.day, from: first.date)
        return "\(d1)–\(fmt.string(from: last.date))"
    }

    private func weekSummaryHeader(for days: [DailyHealthData]) -> some View {
        let label = weekLabel(for: days)
        let avgSleep = avg(days.compactMap { $0.sleep?.totalMinutes })
        let avgEnergy = avgInt(days.compactMap { userStore.energy(for: $0.date) })
        return HStack(spacing: 12) {
            Text(label)
                .font(.caption.bold())
                .foregroundStyle(.primary)
            Spacer()
            if let s = avgSleep {
                Label(formatSleep(s), systemImage: "moon.fill")
                    .font(.caption2)
                    .foregroundStyle(.indigo)
            }
            if let e = avgEnergy {
                Label("\(e)/10 energy", systemImage: "bolt.fill")
                    .font(.caption2)
                    .foregroundStyle(.appTeal)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func formatSleep(_ minutes: Double) -> String {
        let h = Int(minutes) / 60; let m = Int(minutes) % 60
        return h > 0 ? "\(h)h\(m > 0 ? " \(m)m" : "")" : "\(m)m"
    }

    private func avg(_ vals: [Double]) -> Double? {
        guard !vals.isEmpty else { return nil }
        return vals.reduce(0, +) / Double(vals.count)
    }
    private func avgInt(_ vals: [Int]) -> Int? {
        guard !vals.isEmpty else { return nil }
        return vals.reduce(0, +) / vals.count
    }

    private struct WeekGroup { let week: Date; let days: [DailyHealthData] }
    private func groupByWeek(_ data: [DailyHealthData]) -> [WeekGroup] {
        let cal = Calendar.current
        var groups: [Date: [DailyHealthData]] = [:]
        for day in data {
            let start = cal.dateInterval(of: .weekOfYear, for: day.date)?.start ?? day.date
            groups[start, default: []].append(day)
        }
        return groups.keys.sorted(by: >).map { week in
            WeekGroup(week: week, days: groups[week]!.sorted { $0.date > $1.date })
        }
    }
}

// MARK: - Day card

struct DayLogCard: View {
    let day: DailyHealthData
    let weight: Double?
    let vo2: Double?
    let onTapEnergy: () -> Void
    let onTapWorkout: ([HealthWorkout]) -> Void
    @EnvironmentObject var userStore: UserStore
    @ObservedObject private var themeStore = ThemeStore.shared

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            // Header row: date + sleep + weight
            HStack {
                Text(Self.dateFmt.string(from: day.date))
                    .font(.subheadline.bold())
                ForEach(themeStore.themes(on: day.date)) { t in
                    Text(t.label)
                        .font(.caption2.bold())
                        .foregroundStyle(t.color)
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(t.color.opacity(0.15), in: Capsule())
                }
                Spacer(minLength: 4)
                if let sleep = day.sleep {
                    Label(formatSleep(sleep.totalMinutes), systemImage: "moon.fill")
                        .font(.caption)
                        .foregroundStyle(.indigo)
                }
                if let w = weight {
                    Text(String(format: "%.1f kg", w))
                        .font(.caption)
                        .foregroundStyle(day.weight != nil ? Color.primary : Color.secondary)
                        .padding(.leading, 8)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider().padding(.horizontal, 14)

            // Energy row
            Button { onTapEnergy() } label: {
                HStack(spacing: 10) {
                    Text("Energy")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 3) {
                        ForEach(1...10, id: \.self) { i in
                            Circle()
                                .fill(i <= (userStore.energy(for: day.date) ?? 0)
                                      ? Color.appTeal : Color.secondary.opacity(0.2))
                                .frame(width: 7, height: 7)
                        }
                    }
                    if let e = userStore.energy(for: day.date) {
                        Text("\(e)")
                            .font(.caption.bold())
                            .foregroundStyle(Color.appTeal)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.top, 10)

            // Healthy eating row: tap to cycle yes → no → not answered
            Button {
                let next: Bool? = switch userStore.ateHealthily(on: day.date) {
                case nil: true
                case true?: false
                case false?: nil
                }
                userStore.setAteHealthily(next, on: day.date)
            } label: {
                HStack(spacing: 10) {
                    Text("Eating")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    switch userStore.ateHealthily(on: day.date) {
                    case true?:
                        Label("Healthy", systemImage: UserStore.healthyIcon).font(.caption.bold()).foregroundStyle(.green)
                    case false?:
                        Label("Not great", systemImage: UserStore.unhealthyIcon).font(.caption.bold()).foregroundStyle(.orange)
                    case nil:
                        Text("Tap to log").font(.caption).foregroundStyle(.tertiary)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, vo2 != nil ? 4 : 0)

            // VO2 row
            if let v = vo2 {
                HStack(spacing: 10) {
                    Text("VO₂ Max")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(String(format: "%.1f", v))
                        .font(.caption.bold())
                        .foregroundStyle(day.vo2Max != nil ? Color.teal : Color.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 0)
            }

            // Workouts row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(day.workouts, id: \.id) { workout in
                        Button { onTapWorkout([workout]) } label: {
                            VStack(spacing: 4) {
                                Image(systemName: workout.type.icon)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(workout.type.color)
                                Text("\(workout.durationMinutes)m")
                                    .font(.caption.bold())
                                    .foregroundStyle(workout.type.color)
                            }
                            .frame(minWidth: 52)
                            .padding(.vertical, 7)
                            .background(workout.type.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func formatSleep(_ minutes: Double) -> String {
        let h = Int(minutes) / 60; let m = Int(minutes) % 60
        return h > 0 ? "\(h)h\(m > 0 ? " \(m)m" : "")" : "\(m)m"
    }
}

struct EnergyPickerItem: Identifiable {
    let id = UUID()
    let date: Date
}

struct SelectedWorkoutsItem: Identifiable {
    let id = UUID()
    let workouts: [HealthWorkout]
}

// MARK: - Improvement to-dos

struct TodoListView: View {
    @Environment(HealthKitManager.self) private var hk
    @Environment(UndoCenter.self) private var undoCenter
    @EnvironmentObject var todoStore: TodoStore
    @Query private var plans: [TrainingPlan]
    @State private var showAdd = false
    @State private var editing: TodoItem? = nil
    @State private var showDone = false

    var body: some View {
        List {
            if todoStore.openItems.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "checklist")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("Nothing to improve yet")
                            .font(.headline)
                        Text("After each workout you'll be asked if there's anything to improve. You can also add one with +.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowBackground(Color.clear)
                }
            } else {
                Section("To do") {
                    ForEach(todoStore.openItems) { row($0) }
                }
            }

            if !todoStore.doneItems.isEmpty {
                Section {
                    if showDone {
                        ForEach(todoStore.doneItems) { row($0) }
                    }
                } header: {
                    Button {
                        withAnimation { showDone.toggle() }
                    } label: {
                        HStack {
                            Text("Done (\(todoStore.doneItems.count))")
                            Spacer()
                            Image(systemName: showDone ? "chevron.down" : "chevron.right")
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .contentWidth(760)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            TodoEditSheet(item: nil, recentWorkouts: recentWorkouts)
                .environmentObject(todoStore)
        }
        .sheet(item: $editing) { item in
            TodoEditSheet(item: item, recentWorkouts: recentWorkouts)
                .environmentObject(todoStore)
        }
    }

    /// Workouts from the last two weeks, newest first, for linking a hand-added to-do.
    private var recentWorkouts: [HealthWorkout] {
        let from = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
        return hk.dailyData.flatMap(\.workouts).filter { $0.startDate >= from }.sorted { $0.startDate > $1.startDate }
    }

    /// The plan session this to-do's workout was linked to, if any.
    private func planSession(for item: TodoItem) -> (plan: TrainingPlan, session: PlanSession)? {
        guard let wid = item.workoutID else { return nil }
        for plan in plans {
            if let s = plan.sessions.first(where: { $0.linkedWorkoutID == wid }) { return (plan, s) }
        }
        return nil
    }

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f
    }()

    private func row(_ item: TodoItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                withAnimation { todoStore.setDone(item, !item.isDone) }
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isDone ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: item.isDone) { _, done in done }

            Button { editing = item } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.text)
                        .font(.body)
                        .strikethrough(item.isDone)
                        .foregroundStyle(item.isDone ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let type = item.workoutType.flatMap(WorkoutType.init(rawValue:)), let date = item.workoutDate {
                        HStack(spacing: 4) {
                            Image(systemName: type.icon).foregroundStyle(type.color)
                            Text("\(type.displayName.capitalized) · \(Self.dateFmt.string(from: date))"
                                 + (item.workoutSummary.map { " · \($0)" } ?? ""))
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    if let link = planSession(for: item) {
                        Label("\(link.plan.title): \(link.session.target)", systemImage: "calendar")
                            .font(.caption)
                            .foregroundStyle(Color.appTeal)
                            .lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                todoStore.delete(item)
                undoCenter.show("To-do deleted") {
                    var restored = item
                    restored.isDeleted = false
                    todoStore.update(restored)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

/// Add a to-do by hand, or edit one. A hand-added to-do can be linked to a recent workout.
struct TodoEditSheet: View {
    let item: TodoItem?
    let recentWorkouts: [HealthWorkout]
    @EnvironmentObject var todoStore: TodoStore
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var workoutID: UUID?

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f
    }()

    init(item: TodoItem?, recentWorkouts: [HealthWorkout]) {
        self.item = item
        self.recentWorkouts = recentWorkouts
        _text = State(initialValue: item?.text ?? "")
        _workoutID = State(initialValue: item?.workoutID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Improvement") {
                    TextField("e.g. Start the long run slower", text: $text, axis: .vertical)
                        .lineLimit(2...6)
                }
                if item?.workoutID == nil || item == nil {
                    Section("From a session (optional)") {
                        Picker("Session", selection: $workoutID) {
                            Text("None").tag(UUID?.none)
                            ForEach(recentWorkouts) { w in
                                Text("\(w.type.displayName.capitalized) · \(Self.dateFmt.string(from: w.startDate)) · \(TodoStore.summary(of: w))")
                                    .tag(UUID?.some(w.id))
                            }
                        }
                    }
                }
            }
            .navigationTitle(item == nil ? "New To-Do" : "Edit To-Do")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() {
        let workout = recentWorkouts.first { $0.id == workoutID }
        if var existing = item {
            existing.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if existing.workoutID == nil, let workout {
                existing.workoutID = workout.id
                existing.workoutType = workout.type.rawValue
                existing.workoutDate = workout.startDate
                existing.workoutSummary = TodoStore.summary(of: workout)
            }
            todoStore.update(existing)
        } else {
            todoStore.add(text, from: workout)
        }
        dismiss()
    }
}

// MARK: - Healthy eating streak

/// Top of the diary: current healthy-eating streak, best streak and the last 30 days.
struct EatingStreakBanner: View {
    @EnvironmentObject var userStore: UserStore

    var body: some View {
        let streak = userStore.healthyEatingStreak
        let best = userStore.bestHealthyEatingStreak
        let month = userStore.healthyDaysLast30
        VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 14) {
            Image(systemName: UserStore.healthyIcon)
                .font(.largeTitle)
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 3) {
                Text(streak == 0 ? "No healthy-eating streak yet" : "\(streak)-day healthy-eating streak")
                    .font(.headline)
                Text(month.answered == 0
                     ? "Answer here each morning, or tap Eating on any day below."
                     : "Best: \(best) \(best == 1 ? "day" : "days") · healthy on \(month.healthy) of \(month.answered) logged \(month.answered == 1 ? "day" : "days") this month")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
            if userStore.ateHealthily(on: yesterday) == nil {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Did you eat healthily yesterday?")
                        .font(.subheadline)
                    HStack(spacing: 10) {
                        answer("Yes", icon: UserStore.healthyIcon, value: true, tint: .green)
                        answer("No", icon: UserStore.unhealthyIcon, value: false, tint: .orange)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
    }

    private var yesterday: Date {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: .now)) ?? .now
    }

    private func answer(_ title: String, icon: String, value: Bool, tint: Color) -> some View {
        Button {
            withAnimation { userStore.setAteHealthily(value, on: yesterday) }
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: userStore.ateHealthily(on: yesterday))
    }
}
