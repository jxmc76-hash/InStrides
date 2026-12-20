import SwiftUI
import SwiftData

struct GridView: View {
    /// Grows with the text size so dates don't wrap.
    @ScaledMetric(relativeTo: .caption) private var dateColumnWidth: CGFloat = 72
    @Environment(HealthKitManager.self) private var hk
    @EnvironmentObject var userStore: UserStore
    @State private var selectedWorkouts: [HealthWorkout]? = nil
    @State private var showColumnPicker = false
    @State private var showSettings = false
    @State private var collapsedWeeks: Set<Date> = []
    @State private var collapseInitialised = false
    @State private var editingTheme: TrainingTheme? = nil
    @ObservedObject private var themeStore = ThemeStore.shared

    private let collapseThreshold = 12 // weeks

    @AppStorage("activityGrouped") private var grouped = true
    @State private var expandedGroups: Set<ActivityGroup> = []

    private var columns: [ActivityColumn] { userStore.columns(grouped: grouped, expanded: expandedGroups) }

    private var collapseIconName: String {
        collapsedWeeks.count == groupByWeek(hk.dailyData).count
            ? "arrow.down.right.and.arrow.up.left"
            : "arrow.up.left.and.arrow.down.right"
    }

    private var detailSheetBinding: Binding<SelectedWorkoutList?> {
        Binding(
            get: { selectedWorkouts.map { SelectedWorkoutList(workouts: $0) } },
            set: { _ in selectedWorkouts = nil }
        )
    }

    var body: some View {
        NavigationStack {
            scrollContent
                .refreshable { await hk.fetchAll() }
                .navigationTitle("Overview")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbarContent }
                .sheet(isPresented: $showSettings) {
                    SettingsSheet().environmentObject(userStore)
                }
                .sheet(isPresented: $showColumnPicker) {
                    ColumnPickerSheet(selected: Binding(
                        get: { userStore.selectedColumns },
                        set: { userStore.selectedColumns = $0 }
                    ))
                }
                .sheet(item: $editingTheme) { theme in
                    ThemeEditSheet(theme: theme)
                }
                .sheet(item: detailSheetBinding) { item in
                    WorkoutDetailSheet(workouts: item.workouts)
                        .environmentObject(userStore)
                        .environment(hk)
                }
        }
    }

    /// Recap IDs the user has closed on Overview.
    @AppStorage("hiddenThemeRecaps") private var hiddenRecaps = ""

    /// A theme that ended in the last 7 days, whose recap hasn't been closed.
    private var recentlyEndedTheme: TrainingTheme? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard let weekAgo = cal.date(byAdding: .day, value: -7, to: today) else { return nil }
        return themeStore.themes
            .filter { $0.end != nil && $0.lastDay < today && $0.lastDay >= weekAgo
                      && !hiddenRecaps.contains($0.id.uuidString) }
            .max { $0.lastDay < $1.lastDay }
    }

    private var scrollContent: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let current = themeStore.current {
                    ThemeBanner(theme: current) { editingTheme = current }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }
                if let ended = recentlyEndedTheme {
                    ThemeRecapLink(theme: ended) {
                        hiddenRecaps = (hiddenRecaps.split(separator: ",").map(String.init) + [ended.id.uuidString]).joined(separator: ",")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                SyncWarning()
                HeroHeader()
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                QuarterLinkRow()
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                SectionTitle("Activity")
                GroupedPicker(grouped: $grouped)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    Section {
                        gridBody
                    } header: {
                        headerRow
                    }
                }
            }
            .contentWidth(820)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 16) {
                Button {
                    let grouped = groupByWeek(hk.dailyData)
                    if collapsedWeeks.count == grouped.count {
                        collapsedWeeks = []
                    } else {
                        collapsedWeeks = Set(grouped.map(\.week))
                    }
                } label: {
                    Image(systemName: collapseIconName).font(.system(size: 13))
                }
                Button { showSettings = true } label: {
                    Image(systemName: "gear")
                }
                Button { showColumnPicker = true } label: {
                    Image(systemName: "slider.horizontal.3")
                }
            }
        }
    }

    @ViewBuilder
    private var headerRow: some View {
        HStack(spacing: 0) {
            Text("Date")
                .frame(width: dateColumnWidth, alignment: .leading)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.leading, 16)

            ForEach(columns) { ColumnHeader(column: $0, grouped: grouped, expanded: $expandedGroups) }
        }
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder
    private var gridBody: some View {
        let grouped = groupByWeek(hk.dailyData)
        let cutoff = Calendar.current.date(byAdding: .weekOfYear, value: -collapseThreshold, to: .now) ?? .now
        ForEach(grouped, id: \.week) { group in
            weekHeader(for: group.days, collapsed: collapsedWeeks.contains(group.week)) {
                if collapsedWeeks.contains(group.week) {
                    collapsedWeeks.remove(group.week)
                } else {
                    collapsedWeeks.insert(group.week)
                }
            }
            if !collapsedWeeks.contains(group.week) {
                ForEach(group.days) { day in
                    // One view per day: the lazy stack loses track of rows that return two.
                    VStack(spacing: 0) {
                        ForEach(themesStarting(atTopRow: day)) { theme in
                            themeLabel(theme)
                        }
                        GridRow(day: day, columns: columns,
                                themes: themeStore.themes(on: day.date),
                                onStartTheme: { editingTheme = TrainingTheme(name: "", start: day.date) },
                                onEditTheme: { editingTheme = $0 }) { workouts in
                            selectedWorkouts = workouts
                        }
                    }
                }
            }
        }
        .onAppear {
            guard !collapseInitialised else { return }
            collapseInitialised = true
            let thisWeek = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
            for group in grouped where group.week < cutoff {
                collapsedWeeks.insert(group.week)
            }
            // Fold away recent weeks with no workouts too, apart from this one.
            for group in grouped where group.week < thisWeek && group.days.allSatisfy(\.workouts.isEmpty) {
                collapsedWeeks.insert(group.week)
            }
        }
    }

    /// Themes whose newest day in the grid is this one, so their name sits above the block
    /// of days they cover (the grid runs newest first).
    private func themesStarting(atTopRow day: DailyHealthData) -> [TrainingTheme] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return themeStore.themes.filter { cal.isDate(min($0.lastDay, today), inSameDayAs: day.date) }
    }

    private func themeLabel(_ theme: TrainingTheme) -> some View {
        Button { editingTheme = theme } label: {
            HStack(spacing: 6) {
                Text(theme.label)
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(theme.color, in: Capsule())
                Text(theme.dateRange)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.leading, 12)
            .padding(.top, 6)
            .padding(.bottom, 2)
        }
        .buttonStyle(.plain)
    }

    private func weekHeader(for days: [DailyHealthData], collapsed: Bool, onTap: @escaping () -> Void) -> some View {
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.dateFormat = "d MMM"
        let sorted = days.sorted { $0.date < $1.date }
        let label: String = {
            guard let first = sorted.first, let last = sorted.last else { return "" }
            let d1 = cal.component(.day, from: first.date)
            let d2 = fmt.string(from: last.date)
            return "\(d1)–\(d2)"
        }()
        let activeTypes = Set(days.flatMap { $0.workouts }.map { $0.type })
        // Elliptical is a stand-in for running, so a gold week doesn't need it.
        let needed = userStore.selectedColumns.filter { $0 != .elliptical }
        let allFive = needed.count >= 5 && needed.allSatisfy { activeTypes.contains($0) }
        return Button(action: onTap) {
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.tertiary)
                    Text(label)
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                    if allFive {
                        Image(systemName: "star.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.yellow)
                    }
                    if collapsed, let first = sorted.first, let last = sorted.last {
                        ForEach(themeStore.themes(from: first.date, to: last.date)) { t in
                            Circle().fill(t.color).frame(width: 6, height: 6)
                        }
                    }
                }
                .frame(width: dateColumnWidth, alignment: .leading)
                .padding(.leading, 12)
                .padding(.vertical, 6)
                ForEach(columns) { col in
                    let mins = days.reduce(0) { $0 + $1.totalDuration(for: col.types) }
                    let fg: Color = mins > 0 ? (allFive ? Color.primary : col.color.opacity(0.8)) : Color.secondary.opacity(0.3)
                    Text(mins > 0 ? "\(mins)" : "–")
                        .font(.caption2.bold())
                        .foregroundStyle(fg)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .buttonStyle(.plain)
        .background(allFive ? Color.yellow.opacity(0.18) : Color(uiColor: .systemGroupedBackground))
        .overlay {
            if allFive {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.yellow.opacity(0.7), lineWidth: 1.5)
                    .padding(.horizontal, 8)
            }
        }
    }

    private struct WeekGroup {
        let week: Date
        let days: [DailyHealthData]
    }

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

struct SelectedWorkoutList: Identifiable {
    let id = UUID()
    let workouts: [HealthWorkout]
}

struct GridRow: View {
    @ScaledMetric(relativeTo: .caption) private var dateColumnWidth: CGFloat = 72
    let day: DailyHealthData
    let columns: [ActivityColumn]
    var themes: [TrainingTheme] = []
    var onStartTheme: () -> Void = {}
    var onEditTheme: (TrainingTheme) -> Void = { _ in }
    let onTap: ([HealthWorkout]) -> Void

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "d MMM"; return f
    }()

    private var isToday: Bool { Calendar.current.isDateInToday(day.date) }

    var body: some View {
        HStack(spacing: 0) {
            Text(isToday ? "Today" : Self.dateFmt.string(from: day.date))
                .frame(width: dateColumnWidth, alignment: .leading)
                .font(isToday ? .caption.bold() : .caption)
                .foregroundStyle(isToday ? Color.appTeal : Color.secondary)
                .padding(.leading, 16)

            ForEach(columns) { col in
                let workouts = day.workouts(for: col.types)
                let total = day.totalDuration(for: col.types)
                Button {
                    if !workouts.isEmpty { onTap(workouts) }
                } label: {
                    if total > 0 {
                        Text("\(total)")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(col.color.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
                            .padding(.horizontal, 3)
                    } else {
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 5)
        .padding(.trailing, 8)
        .background(isToday ? Color.appTeal.opacity(0.08) : Color.clear)
        // A coloured stripe down the left edge for each theme the day is in.
        .overlay(alignment: .leading) {
            HStack(spacing: 2) {
                ForEach(themes) { t in
                    Rectangle().fill(t.color).frame(width: 3)
                }
            }
            .padding(.leading, 4)
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button { onStartTheme() } label: {
                Label("Start a theme on \(Self.dateFmt.string(from: day.date))", systemImage: "tag")
            }
            ForEach(themes) { t in
                Button { onEditTheme(t) } label: { Label("Edit \(t.name)", systemImage: "pencil") }
            }
        }
    }
}

/// Switches a table between one column per group and one per activity.
struct GroupedPicker: View {
    @Binding var grouped: Bool

    var body: some View {
        Picker("Columns", selection: $grouped) {
            Text("Groups").tag(true)
            Text("Activities").tag(false)
        }
        .pickerStyle(.segmented)
    }
}

/// A column's icon, with its name when columns are grouped. Tapping a group opens it into
/// its activities; tapping one of those closes it again.
struct ColumnHeader: View {
    let column: ActivityColumn
    let grouped: Bool
    @Binding var expanded: Set<ActivityGroup>

    private var isOpened: Bool { grouped && !column.isGroup }

    var body: some View {
        if column.canExpand || isOpened {
            Button {
                withAnimation(.snappy) {
                    if isOpened { expanded.remove(column.group) } else { expanded.insert(column.group) }
                }
            } label: { label }
            .buttonStyle(.plain)
            .accessibilityLabel(column.name)
            .accessibilityHint(isOpened ? "Closes the \(column.group.name) group" : "Shows each activity")
        } else {
            label.accessibilityElement(children: .ignore).accessibilityLabel(column.name)
        }
    }

    private var label: some View {
        VStack(spacing: 2) {
            Image(systemName: column.icon)
                .font(.system(size: 13, weight: .semibold))
                .frame(height: 16)
            if grouped {
                HStack(spacing: 2) {
                    Text(column.name)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if column.canExpand {
                        Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold))
                    }
                }
                .font(.system(size: 10, weight: .semibold))
            }
        }
        .foregroundStyle(column.color)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

struct ColumnPickerSheet: View {
    @Binding var selected: [WorkoutType]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(WorkoutType.allCases) { type in
                HStack {
                    Circle()
                        .fill(type.color)
                        .frame(width: 12, height: 12)
                    Text(type.displayName)
                    Spacer()
                    if selected.contains(type) {
                        Image(systemName: "checkmark")
                            .foregroundStyle(.blue)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if let idx = selected.firstIndex(of: type) {
                        if selected.count > 1 { selected.remove(at: idx) }
                    } else {
                        selected.append(type)
                    }
                }
            }
            .navigationTitle("Columns")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 4)
    }
}

extension View {
    func contentWidth(_ maxWidth: CGFloat = 760) -> some View {
        self.frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }
}

// MARK: - Fitness and readiness scores

/// One part of a score, e.g. "Consistency: 24 of 30".
struct ScorePart: Identifiable {
    let id = UUID()
    let name: String
    let points: Double
    let maxPoints: Double
    let detail: String
    var fraction: Double { maxPoints > 0 ? points / maxPoints : 0 }
}

/// A score out of 100 made from parts. Parts with no data are left out and the rest
/// are scaled up to 100, so a missing energy score doesn't drag readiness down.
struct ComposedScore {
    let parts: [ScorePart]
    /// Why there's no score yet, when too little is known to give one.
    var missingReason: String? = nil

    var total: Int? {
        let available = parts.map(\.maxPoints).reduce(0, +)
        guard missingReason == nil, available > 0 else { return nil }
        return Int((parts.map(\.points).reduce(0, +) / available * 100).rounded())
    }

    var weakest: ScorePart? { parts.min { $0.fraction < $1.fraction } }
}

enum TrainingScores {
    private static let cal = Calendar.current

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

    /// Days from `start` (inclusive) to `end` (exclusive).
    private static func days(_ all: [DailyHealthData], from start: Date, to end: Date) -> [DailyHealthData] {
        all.filter { $0.date >= start && $0.date < end }
    }

    private static func minutes(_ days: [DailyHealthData]) -> Double {
        Double(days.flatMap(\.workouts).map(\.durationMinutes).reduce(0, +))
    }

    /// How fit you are compared with your own history, as of a given day.
    static func fitness(days all: [DailyHealthData], weeklyTarget: Int = 5, asOf date: Date = .now) -> ComposedScore {
        let weeklyTarget = Double(max(1, weeklyTarget))
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: date)) ?? date
        func back(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: end) ?? end }
        var parts: [ScorePart] = []

        // Aerobic fitness: latest VO2 max against the best in the last three years.
        let history = all.filter { $0.date < end && $0.date >= back(3 * 365) }
        let readings = history.compactMap { d in d.vo2Max.map { (d.date, $0) } }.sorted { $0.0 > $1.0 }
        if let best = readings.map(\.1).max(), let latest = readings.first {
            // 100% of your best scores full marks; 80% or less scores nothing.
            let ratio = latest.1 / best
            let stale = latest.0 < back(30) ? " (no reading in 30 days)" : ""
            parts.append(ScorePart(
                name: "Aerobic fitness", points: 50 * clamp((ratio - 0.8) / 0.2), maxPoints: 50,
                detail: String(format: "VO₂ max %.1f vs your best %.1f", latest.1, best) + stale))
        }

        // Consistency: sessions a week over the last four weeks, against the target.
        let recent = days(all, from: back(28), to: end)
        let perWeek = Double(recent.flatMap(\.workouts).count) / 4
        parts.append(ScorePart(
            name: "Consistency", points: 30 * clamp(perWeek / weeklyTarget), maxPoints: 30,
            detail: String(format: "%.1f sessions a week (target %.0f)", perWeek, weeklyTarget)))

        // Volume: minutes in the last four weeks against the usual four weeks over the
        // six months before.
        let recentMinutes = minutes(recent)
        let baselineDays = days(all, from: back(28 + 168), to: back(28))
        let usual = minutes(baselineDays) / 6
        let volumeFraction = usual > 0 ? clamp(recentMinutes / usual) : (recentMinutes > 0 ? 1 : 0)
        parts.append(ScorePart(
            name: "Training volume", points: 20 * volumeFraction, maxPoints: 20,
            detail: usual > 0
                ? "\(Int(recentMinutes)) min in 4 weeks vs your usual \(Int(usual))"
                : "\(Int(recentMinutes)) min in 4 weeks"))

        return ComposedScore(parts: parts)
    }

    /// How ready you are to train today.
    static func readiness(days all: [DailyHealthData], energy: (Date) -> Int?,
                          injuries: [Injury], on date: Date = .now) -> ComposedScore {
        let today = cal.startOfDay(for: date)
        let end = cal.date(byAdding: .day, value: 1, to: today) ?? date
        func back(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: end) ?? end }
        var parts: [ScorePart] = []

        // Sleep: last night against your usual (the median of the four weeks before).
        let lastNight = all.first { $0.date == today }?.sleep?.totalMinutes
        let usualNights = days(all, from: back(29), to: today).compactMap { $0.sleep?.totalMinutes }.sorted()
        if let lastNight, !usualNights.isEmpty {
            let usual = usualNights[usualNights.count / 2]
            // Your usual or more scores full marks; 70% of it or less scores nothing.
            let ratio = usual > 0 ? lastNight / usual : 1
            parts.append(ScorePart(
                name: "Sleep", points: 30 * clamp((ratio - 0.7) / 0.3), maxPoints: 30,
                detail: "\(hm(lastNight)) last night vs your usual \(hm(usual))"))
        }

        // Energy: today's score, or yesterday's if today's isn't in yet.
        let yesterday = cal.date(byAdding: .day, value: -1, to: today) ?? today
        if let e = energy(today) ?? energy(yesterday) {
            let when = energy(today) != nil ? "today" : "yesterday"
            parts.append(ScorePart(
                name: "Energy", points: 25 * Double(e) / 10, maxPoints: 25,
                detail: "\(e)/10 \(when)"))
        }

        // Load: the last 7 days against the weekly average of the last 4 weeks. Up to 30%
        // above normal is fine; a jump of 80% or more scores nothing.
        let week = minutes(days(all, from: back(7), to: end))
        let usualWeek = minutes(days(all, from: back(28), to: end)) / 4
        if usualWeek > 0 {
            let ratio = week / usualWeek
            parts.append(ScorePart(
                name: "Training load", points: 25 * clamp(1 - (ratio - 1.3) / 0.5), maxPoints: 25,
                detail: "\(Int(week)) min this week vs \(Int(usualWeek)) usual"))
        }

        // Injury: the worst current pain among injuries logged in the last week.
        let active = injuries.filter { $0.date >= back(7) }
        var latestPain: [String: (date: Date, pain: Int, name: String)] = [:]
        for i in active {
            let key = i.bodyPart.trimmingCharacters(in: .whitespaces).lowercased()
            if let current = latestPain[key], current.date >= i.date { continue }
            latestPain[key] = (i.date, i.pain, i.bodyPart)
        }
        let worst = latestPain.values.max { $0.pain < $1.pain }
        parts.append(ScorePart(
            name: "Injury", points: 20 * (1 - Double(worst?.pain ?? 0) / 10), maxPoints: 20,
            detail: worst.map { "\($0.name) pain \($0.pain)/10" } ?? "No injuries logged this week"))

        // Without either of today's signals there's nothing to say about readiness.
        let hasDailySignal = parts.contains { $0.name == "Sleep" || $0.name == "Energy" }
        return ComposedScore(parts: parts,
                             missingReason: hasDailySignal ? nil : "Needs last night's sleep or today's energy")
    }

    private static func hm(_ minutes: Double) -> String {
        "\(Int(minutes) / 60)h \(String(format: "%02d", Int(minutes) % 60))m"
    }
}

// MARK: - Score cards

private enum ScoreKind: String, Identifiable {
    case fitness, readiness
    var id: String { rawValue }
}

/// Fitness and readiness side by side at the top of Overview. Tap one for its breakdown.
struct ScoreCards: View {
    @Environment(HealthKitManager.self) private var hk
    @EnvironmentObject var userStore: UserStore
    @Query private var injuries: [Injury]
    @State private var showing: ScoreKind? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var fitness: ComposedScore {
        TrainingScores.fitness(days: hk.dailyData, weeklyTarget: userStore.weeklySessionTarget)
    }
    private var fitnessTwoWeeksAgo: ComposedScore {
        TrainingScores.fitness(days: hk.dailyData, weeklyTarget: userStore.weeklySessionTarget,
                               asOf: Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now)
    }
    private var readiness: ComposedScore {
        TrainingScores.readiness(days: hk.dailyData, energy: { userStore.energy(for: $0) }, injuries: injuries)
    }

    private var fitnessCaption: String {
        guard let now = fitness.total, let before = fitnessTwoWeeksAgo.total else { return "" }
        let diff = now - before
        if diff == 0 { return "Same as 2 weeks ago" }
        return diff > 0 ? "▲ \(diff) on 2 weeks ago" : "▼ \(-diff) on 2 weeks ago"
    }

    private var readinessCaption: String {
        readiness.total == nil ? "Tap to log today's energy" : Self.readinessVerdict(readiness.total)
    }

    static func readinessVerdict(_ score: Int?) -> String {
        guard let score else { return "Not enough data yet" }
        switch score {
        case 75...: return "Good to train hard"
        case 55..<75: return "Train as normal"
        default: return "Take it easy today"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            tile(title: "Fitness", score: fitness.total, caption: fitnessCaption, color: .white) {
                showing = .fitness
            }
            tile(title: "Readiness", score: readiness.total, caption: readinessCaption,
                 color: Self.readinessHeroColor(readiness.total)) {
                if readiness.total == nil {
                    // Nothing to break down yet: go straight to the thing that fixes it.
                    NotificationCenter.default.post(name: .openEnergyPicker, object: nil)
                } else {
                    showing = .readiness
                }
            }
        }
        .sheet(item: $showing) { kind in
            ScoreBreakdownSheet(
                title: kind == .fitness ? "Fitness" : "Readiness",
                score: kind == .fitness ? fitness : readiness,
                explanation: kind == .fitness
                    ? "How fit you are compared with your own history. It changes slowly: VO₂ max against your best in the last 3 years, sessions a week against your target of \(userStore.weeklySessionTarget) (change it in Settings), and training minutes against your usual."
                    : "How ready you are to train today: last night's sleep against your usual, your energy score, whether this week's training is well above normal, and any injury logged in the last week. Parts with no data yet are left out.")
        }
    }

    static func readinessColor(_ score: Int?) -> Color {
        guard let score else { return .secondary }
        return score >= 75 ? .green : score >= 55 ? .orange : .red
    }

    /// Readiness ring colours that stand out on the teal header.
    static func readinessHeroColor(_ score: Int?) -> Color {
        guard let score else { return .white.opacity(0.4) }
        return score >= 75 ? Color(hex: "#B8F5A6") : score >= 55 ? Color(hex: "#FFD27A") : Color(hex: "#FF9E9E")
    }

    private func tile(title: String, score: Int?, caption: String, color: Color,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Side by side normally; ring above the words when text is very large.
            let layout = dynamicTypeSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.25), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: Double(score ?? 0) / 100)
                        .stroke(color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(score.map(String.init) ?? "–")
                        .font(.title2.bold())
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .frame(width: 66, height: 66)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.trailing, 14)
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .topTrailing) {
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .buttonStyle(.plain)
    }
}

private struct ScoreBreakdownSheet: View {
    let title: String
    let score: ComposedScore
    let explanation: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text(score.total.map(String.init) ?? "–")
                            .font(.system(size: 48, weight: .bold))
                            .monospacedDigit()
                        Text("/ 100")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    if let reason = score.missingReason {
                        Text(reason)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else if let weakest = score.weakest, weakest.fraction < 0.9 {
                        Label("Biggest gain available: \(weakest.name.lowercased())", systemImage: "arrow.up.forward.circle")
                            .font(.subheadline)
                            .foregroundStyle(Color.appTeal)
                    }
                }
                Section("Breakdown") {
                    ForEach(score.parts) { part in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(part.name).font(.subheadline.bold())
                                Spacer()
                                Text("\(Int(part.points.rounded())) / \(Int(part.maxPoints))")
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            ProgressView(value: part.fraction)
                                .tint(Color.appTeal)
                            Text(part.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section {
                    Text(explanation)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Sync warning

/// Shown on Overview only when iCloud sync has a problem.
struct SyncWarning: View {
    var body: some View {
        if let problem = SyncMonitor.shared.problem {
            Label(problem, systemImage: "exclamationmark.icloud.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.top, 12)
        }
    }
}

// MARK: - Hero header

/// Teal header at the top of Overview: greeting, date and the two score rings.
struct HeroHeader: View {
    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            }
            ScoreCards()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.appTeal, Color.appTealDark],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22))
    }
}

// MARK: - Quarters

/// Totals for one calendar quarter.
struct QuarterSummary: Identifiable {
    let start: Date
    let workouts: [HealthWorkout]
    var id: Date { start }

    var sessions: Int { workouts.count }
    var minutes: Int { workouts.map(\.durationMinutes).reduce(0, +) }
    var activeDays: Set<Date> { Set(workouts.map { Calendar.current.startOfDay(for: $0.startDate) }) }

    func workouts(for type: WorkoutType) -> [HealthWorkout] { workouts.filter { $0.type == type } }
    func km(for type: WorkoutType) -> Double { workouts(for: type).compactMap(\.distanceKm).reduce(0, +) }

    var isCurrent: Bool { Calendar.current.dateInterval(of: .quarter, for: .now)?.start == start }

    /// "Q4 2026"
    var title: String {
        let cal = Calendar.current
        let q = (cal.component(.month, from: start) - 1) / 3 + 1
        return "Q\(q) \(cal.component(.year, from: start).formatted(.number.grouping(.never)))"
    }

    /// "Oct–Dec"
    var months: String {
        let end = Calendar.current.date(byAdding: .month, value: 2, to: start) ?? start
        return "\(start.formatted(.dateTime.month(.abbreviated)))–\(end.formatted(.dateTime.month(.abbreviated)))"
    }

    /// Newest quarter first, from the first quarter with any workouts.
    static func all(from days: [DailyHealthData]) -> [QuarterSummary] {
        let cal = Calendar.current
        var byQuarter: [Date: [HealthWorkout]] = [:]
        for w in days.flatMap(\.workouts) {
            guard let start = cal.dateInterval(of: .quarter, for: w.startDate)?.start else { continue }
            byQuarter[start, default: []].append(w)
        }
        guard let first = byQuarter.keys.min(),
              var q = cal.dateInterval(of: .quarter, for: .now)?.start else { return [] }
        var result: [QuarterSummary] = []
        while q >= first {
            result.append(QuarterSummary(start: q, workouts: byQuarter[q] ?? []))
            guard let prev = cal.date(byAdding: .month, value: -3, to: q) else { break }
            q = prev
        }
        return result
    }
}

/// The row under the dashboard that opens the quarterly totals.
struct QuarterLinkRow: View {
    @Environment(HealthKitManager.self) private var hk

    var body: some View {
        let current = QuarterSummary.all(from: hk.dailyData).first
        NavigationLink {
            QuarterlyView()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "calendar")
                    .font(.caption.bold())
                    .foregroundStyle(Color.appTeal)
                    .frame(width: 24, height: 24)
                    .background(Color.appTeal.opacity(0.15), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("By quarter")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    if let current {
                        Text("\(current.title) so far: \(current.sessions) sessions, \(hoursText(current.minutes))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

/// "12 h" or "45 min".
func hoursText(_ minutes: Int) -> String {
    minutes >= 60 ? "\(Int((Double(minutes) / 60).rounded())) h" : "\(minutes) min"
}

/// Quarterly totals laid out like the daily grid: a row per quarter, newest first, and a
/// column per activity. Cells get darker the bigger the number is for that activity, so
/// reading down a column compares quarters.
struct QuarterlyView: View {
    @Environment(HealthKitManager.self) private var hk
    @EnvironmentObject var userStore: UserStore
    @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 64
    @State private var measure: Measure = .hours

    enum Measure: String, CaseIterable, Identifiable {
        case hours = "Hours", sessions = "Sessions", km = "km"
        var id: String { rawValue }
    }

    @AppStorage("activityGrouped") private var grouped = true
    @State private var expandedGroups: Set<ActivityGroup> = []

    private var columns: [ActivityColumn] { userStore.columns(grouped: grouped, expanded: expandedGroups) }

    var body: some View {
        let quarters = QuarterSummary.all(from: hk.dailyData)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Show", selection: $measure) {
                    ForEach(Measure.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                GroupedPicker(grouped: $grouped)
                    .padding(.horizontal, 16)

                if quarters.isEmpty {
                    ContentUnavailableView("No workouts yet", systemImage: "calendar",
                                           description: Text("Quarterly totals appear once Health has workouts."))
                        .padding(.top, 60)
                } else {
                    VStack(spacing: 0) {
                        header
                        ForEach(quarters) { q in
                            row(q, maxima: maxima(quarters))
                        }
                    }
                    Text(footnote)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                }
            }
            .padding(.vertical, 12)
            .contentWidth(820)
        }
        .navigationTitle("By quarter")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var footnote: String {
        switch measure {
        case .hours: "Hours in each column. Darker means more for that column."
        case .sessions: "Number of sessions. Darker means more for that column."
        case .km: "Distance in km, for activities that record it."
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text("Quarter")
                .frame(width: labelWidth, alignment: .leading)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.leading, 16)
            ForEach(columns) { ColumnHeader(column: $0, grouped: grouped, expanded: $expandedGroups) }
            Text("Total")
                .frame(maxWidth: .infinity)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .padding(.trailing, 8)
        .background(.bar)
    }

    private func value(_ q: QuarterSummary, _ column: ActivityColumn?) -> Double {
        let types = column?.types ?? userStore.selectedColumns
        let ws = q.workouts.filter { types.contains($0.type) }
        switch measure {
        case .hours: return Double(ws.map(\.durationMinutes).reduce(0, +)) / 60
        case .sessions: return Double(ws.count)
        case .km: return ws.compactMap(\.distanceKm).reduce(0, +)
        }
    }

    private func text(_ v: Double) -> String {
        switch measure {
        case .hours: v < 1 ? "\(Int((v * 60).rounded()))m" : String(format: v < 10 ? "%.1f" : "%.0f", v)
        case .sessions: "\(Int(v))"
        case .km: String(format: v < 100 ? "%.1f" : "%.0f", v)
        }
    }

    /// The biggest value in each column, by column ID, for shading. "total" is the last column.
    private func maxima(_ quarters: [QuarterSummary]) -> [String: Double] {
        var m: [String: Double] = [:]
        for c in columns.map(Optional.some) + [nil] {
            m[c?.id ?? "total"] = quarters.map { value($0, c) }.max() ?? 0
        }
        return m
    }

    private func row(_ q: QuarterSummary, maxima: [String: Double]) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(q.title.replacingOccurrences(of: " 20", with: " \u{2019}"))
                    .font(q.isCurrent ? .caption.bold() : .caption)
                    .foregroundStyle(q.isCurrent ? Color.appTeal : Color.primary)
                Text(q.isCurrent ? "so far" : q.months)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                let qEnd = Calendar.current.date(byAdding: DateComponents(month: 3, day: -1), to: q.start) ?? q.start
                let qThemes = ThemeStore.shared.themes(from: q.start, to: qEnd)
                if !qThemes.isEmpty {
                    HStack(spacing: 3) {
                        ForEach(qThemes.prefix(4)) { t in
                            Circle().fill(t.color).frame(width: 6, height: 6)
                        }
                    }
                    .padding(.top, 2)
                    .accessibilityLabel(qThemes.map(\.name).joined(separator: ", "))
                }
            }
            .frame(width: labelWidth, alignment: .leading)
            .padding(.leading, 16)

            ForEach(columns) { col in
                cell(value(q, col), max: maxima[col.id] ?? 0, color: col.color)
            }
            cell(value(q, nil), max: maxima["total"] ?? 0, color: .appTeal, bold: true)
        }
        .padding(.vertical, 5)
        .padding(.trailing, 8)
        .background(q.isCurrent ? Color.appTeal.opacity(0.08) : Color.clear)
    }

    @ViewBuilder
    private func cell(_ v: Double, max: Double, color: Color, bold: Bool = false) -> some View {
        if v > 0.001 {
            let share = max > 0 ? v / max : 0
            Text(text(v))
                .font(.system(size: 13, weight: bold ? .bold : .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(share > 0.45 ? Color.white : color)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(color.opacity(0.15 + 0.75 * share), in: RoundedRectangle(cornerRadius: 6))
                .padding(.horizontal, 2)
        } else {
            Text("–")
                .font(.caption2)
                .foregroundStyle(.secondary.opacity(0.4))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
    }
}

// MARK: - Current theme

/// The theme running today, across the top of Overview. Tap to edit it.
struct ThemeBanner: View {
    let theme: TrainingTheme
    let onTap: () -> Void

    private var dayNumber: Int {
        let cal = Calendar.current
        return (cal.dateComponents([.day], from: cal.startOfDay(for: theme.start), to: cal.startOfDay(for: .now)).day ?? 0) + 1
    }

    private var detail: String {
        let f = Date.FormatStyle.dateTime.day().month(.abbreviated)
        guard let end = theme.end else { return "Day \(dayNumber) · since \(theme.start.formatted(f))" }
        let cal = Calendar.current
        let total = (cal.dateComponents([.day], from: cal.startOfDay(for: theme.start), to: cal.startOfDay(for: end)).day ?? 0) + 1
        return "Day \(dayNumber) of \(total) · ends \(end.formatted(f))"
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text(theme.emoji.isEmpty ? "🏷️" : theme.emoji)
                    .font(.title2)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.22), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("CURRENT THEME")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(.white.opacity(0.8))
                    Text(theme.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [theme.color, theme.color.opacity(0.78)],
                               startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Current theme: \(theme.name). \(detail)")
        .accessibilityHint("Edit the theme")
    }
}
