import SwiftUI
import SwiftData
import Charts

struct TrendsView: View {
    @Environment(HealthKitManager.self) private var hk
    @EnvironmentObject var userStore: UserStore
    @Query private var injuries: [Injury]
    /// Exercise followed in the gym chart; nil = heaviest of any exercise.
    @State private var gymExercise: String? = nil
    @State private var selectedWeek: WeekItem? = nil

    enum TrendsSection: String, CaseIterable, Identifiable {
        case scores = "Scores", training = "Training", body = "Body", recovery = "Recovery"
        var id: String { rawValue }
    }

    struct WeekItem: Identifiable {
        let start: Date
        var id: Date { start }
    }

    var body: some View {
        NavigationStack {
            // Every chart on one page, grouped: scores, training, body, recovery.
            ScrollView {
                KeyPointsCard(points: HealthSummary.topThree(summaryInputs()))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .contentWidth(1200)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 20)], spacing: 20) {
                    ForEach(TrendsSection.allCases) { group in
                        charts(for: group)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 32)
                .contentWidth(1200)
            }
            .navigationTitle("Trends")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selectedWeek) { week in
                WeekDetailSheet(start: week.start, days: daysOfWeek(week.start),
                                fitness: fitnessAt(weekStart: week.start),
                                readiness: readinessAverage(week.start))
                    .environmentObject(userStore)
            }
        }
    }

    // MARK: - Charts

    @ViewBuilder
    private func charts(for section: TrendsSection) -> some View {
        let weeks = lastWeeks()
        let (recent, previous) = fortnights()

        if section == .scores {
            AreaChartView(title: "Fitness Score (out of 100)",
                          unit: "score",
                          data: weeklyFitness(weeks: weeks),
                          color: .appTeal,
                          insight: fitnessHeadline(),
                          stat: fitnessStat(),
                          period: .weekOfYear,
                          onSelectWeek: { selectedWeek = WeekItem(start: $0) })
            .padding(.horizontal, 16)

            AreaChartView(title: "Weekly Avg Readiness (out of 100)",
                          unit: "score",
                          data: weeklyReadiness(weeks: weeks),
                          color: .appTeal,
                          insight: readinessHeadline(),
                          stat: readinessStat(),
                          emptyMessage: "No data yet. Readiness needs sleep or an energy score for the day.",
                          period: .weekOfYear,
                          onSelectWeek: { selectedWeek = WeekItem(start: $0) })
            .padding(.horizontal, 16)
        }

        if section == .training {
            GroupMinutesChart(weeks: weeklyGroupMinutes(weeks: weeks)) { selectedWeek = WeekItem(start: $0) }
                .padding(.horizontal, 16)

            AreaChartView(title: "Weekly Running Distance (km)",
                          unit: "km",
                          data: weeklyRunDistance(weeks: weeks),
                          color: WorkoutType.run.color,
                          showAverage: false,
                          insight: runHeadline(recent: recent, previous: previous),
                          stat: runStat(recent: recent, previous: previous),
                          period: .weekOfYear,
                          onSelectWeek: { selectedWeek = WeekItem(start: $0) })
            .padding(.horizontal, 16)

            VStack(alignment: .trailing, spacing: 4) {
                if !userStore.knownExercises.isEmpty {
                    Menu {
                        Button("Heaviest of any exercise") { gymExercise = nil }
                        ForEach(userStore.knownExercises, id: \.self) { name in
                            Button(name) { gymExercise = name }
                        }
                    } label: {
                        Label(gymExercise ?? "All exercises", systemImage: "line.3.horizontal.decrease.circle")
                            .font(.caption.bold())
                            .foregroundStyle(WorkoutType.gym.color)
                    }
                }
                AreaChartView(title: gymExercise.map { "\($0): Heaviest per Week (kg)" } ?? "Heaviest Gym Weight per Week (kg)",
                              unit: "kg",
                              data: weeklyGymMax(weeks: weeks),
                              color: WorkoutType.gym.color,
                              insight: gymHeadline(recent: recent, previous: previous),
                              stat: gymStat(recent: recent, previous: previous),
                              emptyMessage: "No data yet. This fills in as you log exercises after gym sessions.",
                              period: .weekOfYear,
                              onSelectWeek: { selectedWeek = WeekItem(start: $0) })
        }
        .padding(.horizontal, 16)
        }

        if section == .body {
            AreaChartView(title: "Weekly Avg Weight (kg)",
                          unit: "kg",
                          data: weeklyAvgWeight(weeks: weeks),
                          color: .appTeal,
                          insight: weightHeadline(recent: recent, previous: previous),
                          stat: averageStat(recent, previous, { $0.weight }, format: "%.1f", unit: " kg", minChange: 0.2),
                          decimals: 1,
                          period: .weekOfYear,
                          onSelectWeek: { selectedWeek = WeekItem(start: $0) })
            .padding(.horizontal, 16)

            AreaChartView(title: "Weekly VO₂ Max",
                          unit: "mL/kg/min",
                          data: weeklyVO2(weeks: weeks),
                          color: .appTeal,
                          insight: vo2Headline(recent: recent, previous: previous),
                          stat: vo2Stat(recent: recent, previous: previous),
                          decimals: 1,
                          period: .weekOfYear,
                          onSelectWeek: { selectedWeek = WeekItem(start: $0) })
            .padding(.horizontal, 16)
        }

        if section == .recovery {
            AreaChartView(title: "Weekly Avg Energy (out of 10)",
                          unit: "score",
                          data: weeklyAvgEnergy(weeks: weeks),
                          color: .appTeal,
                          insight: energyHeadline(recent: recent, previous: previous),
                          stat: averageStat(recent, previous, { d in userStore.energy(for: d.date).map(Double.init) }, format: "%.1f", unit: "", minChange: 0.3),
                          decimals: 1,
                          emptyMessage: "No data yet. This fills in once you've logged energy for a full week.",
                          period: .weekOfYear,
                          onSelectWeek: { selectedWeek = WeekItem(start: $0) })
            .padding(.horizontal, 16)

            AreaChartView(title: "Weekly Avg Sleep (hours)",
                          unit: "hours",
                          data: weeklyAvgSleep(weeks: weeks),
                          color: .appTeal,
                          insight: sleepHeadline(recent: recent, previous: previous),
                          stat: sleepStat(recent: recent, previous: previous),
                          decimals: 1,
                          period: .weekOfYear,
                          onSelectWeek: { selectedWeek = WeekItem(start: $0) })
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Key points

    private func summaryInputs() -> HealthSummary.Inputs {
        guard hk.dailyData.contains(where: \.hasData) || !userStore.energyByDate.isEmpty else { return .init() }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let (recent, previous) = fortnights()
        /// An average needs a few days behind it to mean anything.
        func pair(_ value: (DailyHealthData) -> Double?, atLeast: Int = 3) -> HealthSummary.Pair {
            func avg(_ days: [DailyHealthData]) -> Double? {
                let v = days.compactMap(value)
                return v.count >= atLeast ? mean(v) : nil
            }
            return .init(now: avg(recent), before: avg(previous))
        }
        func minutes(_ days: [DailyHealthData]) -> Double {
            Double(days.flatMap(\.workouts).map(\.durationMinutes).reduce(0, +))
        }
        func topWeight(_ days: [DailyHealthData]) -> Double? {
            days.flatMap { $0.workouts(for: .gym) }.compactMap { userStore.gymWeight(for: $0.id) }.max()
        }
        func isStrength(_ w: HealthWorkout) -> Bool { userStore.group(for: w.type) == .strength }
        let target = userStore.weeklySessionTarget
        let yearAgo = cal.date(byAdding: .year, value: -1, to: today) ?? today

        var i = HealthSummary.Inputs()
        i.hasWorkouts = hk.dailyData.contains { !$0.workouts.isEmpty }
        if i.hasWorkouts {
            i.fitness = .init(
                now: TrainingScores.fitness(days: hk.dailyData, weeklyTarget: target).total.map(Double.init),
                before: TrainingScores.fitness(days: hk.dailyData, weeklyTarget: target,
                                               asOf: cal.date(byAdding: .day, value: -14, to: .now) ?? .now).total.map(Double.init))
        }
        i.readiness = pair { readinessOn($0.date).map(Double.init) }
        i.minutes = .init(now: minutes(recent), before: minutes(previous))
        i.strengthSessions = recent.flatMap(\.workouts).filter(isStrength).count
        i.doesStrength = hk.dailyData.contains { $0.date >= yearAgo && $0.workouts.contains(where: isStrength) }
        i.sleep = pair { $0.sleep?.totalMinutes }
        i.energy = pair { userStore.energy(for: $0.date).map(Double.init) }
        i.vo2 = .init(now: recent.compactMap(\.vo2Max).first, before: previous.compactMap(\.vo2Max).first)
        i.weight = pair({ $0.weight }, atLeast: 1)
        i.gym = .init(now: topWeight(recent), before: topWeight(previous))
        return i
    }

    // MARK: - Headlines (last 14 days compared with the 14 before)

    /// Days in the last two weeks (including today) and the two weeks before that.
    private func fortnights() -> (recent: [DailyHealthData], previous: [DailyHealthData]) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let recentStart = cal.date(byAdding: .day, value: -13, to: today) ?? today
        let previousStart = cal.date(byAdding: .day, value: -27, to: today) ?? today
        let recent = hk.dailyData.filter { $0.date >= recentStart }
        let previous = hk.dailyData.filter { $0.date >= previousStart && $0.date < recentStart }
        return (recent, previous)
    }

    private func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private func runHeadline(recent: [DailyHealthData], previous: [DailyHealthData]) -> String {
        let km: ([DailyHealthData]) -> Double = { days in
            days.flatMap { $0.workouts(for: .run) }.compactMap(\.distanceKm).reduce(0, +)
        }
        let now = km(recent), before = km(previous)
        guard now > 0 else {
            return before > 0 ? "No runs in the last two weeks." : "No running logged lately."
        }
        let total = String(format: "%.0f km", now)
        guard before > 0 else { return "Back running: \(total) in the last two weeks." }
        let change = (now - before) / before * 100
        if abs(change) < 5 { return "\(total) in two weeks: steady with the fortnight before." }
        return change > 0
            ? "\(total) in two weeks, up \(Int(change.rounded()))% on the fortnight before."
            : "\(total) in two weeks, down \(Int((-change).rounded()))% on the fortnight before."
    }

    private func weightHeadline(recent: [DailyHealthData], previous: [DailyHealthData]) -> String {
        guard let now = mean(recent.compactMap(\.weight)) else { return "No weigh-ins in the last two weeks." }
        let current = String(format: "%.1f kg", now)
        guard let before = mean(previous.compactMap(\.weight)) else { return "Averaging \(current) over the last two weeks." }
        let diff = now - before
        if abs(diff) < 0.2 { return "Holding steady at \(current)." }
        let amount = String(format: "%.1f kg", abs(diff))
        return diff < 0
            ? "Down \(amount) in two weeks, now averaging \(current)."
            : "Up \(amount) in two weeks, now averaging \(current)."
    }

    private func vo2Headline(recent: [DailyHealthData], previous: [DailyHealthData]) -> String {
        // Days are newest first, so `first` is the latest reading.
        guard let now = recent.compactMap(\.vo2Max).first else { return "No new VO₂ max readings in the last two weeks." }
        let current = String(format: "%.1f", now)
        guard let before = previous.compactMap(\.vo2Max).first else { return "VO₂ max at \(current)." }
        let diff = now - before
        if abs(diff) < 0.3 { return "VO₂ max holding at \(current)." }
        return diff > 0
            ? "VO₂ max climbing: up \(String(format: "%.1f", diff)) to \(current)."
            : "VO₂ max slipping: down \(String(format: "%.1f", -diff)) to \(current)."
    }

    private func energyHeadline(recent: [DailyHealthData], previous: [DailyHealthData]) -> String {
        let scores: ([DailyHealthData]) -> [Double] = { days in
            days.compactMap { userStore.energy(for: $0.date) }.map(Double.init)
        }
        guard let now = mean(scores(recent)) else { return "No energy scores in the last two weeks." }
        let current = String(format: "%.1f/10", now)
        guard let before = mean(scores(previous)) else { return "Energy averaging \(current)." }
        let diff = now - before
        if abs(diff) < 0.3 { return "Energy steady at \(current)." }
        return diff > 0
            ? "Energy on the up: averaging \(current), from \(String(format: "%.1f", before))."
            : "Energy dipping: averaging \(current), from \(String(format: "%.1f", before))."
    }

    private func sleepHeadline(recent: [DailyHealthData], previous: [DailyHealthData]) -> String {
        guard let now = mean(recent.compactMap { $0.sleep?.totalMinutes }) else { return "No sleep recorded in the last two weeks." }
        let current = "\(Int(now) / 60)h \(String(format: "%02d", Int(now) % 60))m"
        guard let before = mean(previous.compactMap { $0.sleep?.totalMinutes }) else { return "Averaging \(current) a night." }
        let diff = Int((now - before).rounded())
        if abs(diff) < 10 { return "Averaging \(current) a night, much as before." }
        return diff > 0
            ? "Averaging \(current) a night, \(diff) min more than the fortnight before."
            : "Averaging \(current) a night, \(-diff) min less than the fortnight before."
    }

    private func gymHeadline(recent: [DailyHealthData], previous: [DailyHealthData]) -> String {
        let top: ([DailyHealthData]) -> Double? = { days in
            days.flatMap { $0.workouts(for: .gym) }.compactMap(gymTop).max()
        }
        guard let now = top(recent) else { return "No gym weights logged in the last two weeks." }
        let current = Self.kg(now)
        guard let before = top(previous) else { return "Top weight \(current) in the last two weeks." }
        let diff = now - before
        if abs(diff) < 0.5 { return "Top weight holding at \(current)." }
        return diff > 0
            ? "Getting stronger: top weight \(current), up \(Self.kg(diff))."
            : "Top weight \(current), down \(Self.kg(-diff)) on the fortnight before."
    }

    // MARK: - Big numbers

    /// "▲ 3" / "▼ 0.6 kg", or "steady" when the change is too small to matter.
    private static func change(_ diff: Double, format: String, unit: String, minChange: Double) -> String? {
        guard abs(diff) >= minChange else { return "steady" }
        return (diff > 0 ? "▲ " : "▼ ") + String(format: format, abs(diff)) + unit
    }

    /// Average over the last two weeks, with the change on the two weeks before.
    private func averageStat(_ recent: [DailyHealthData], _ previous: [DailyHealthData],
                             _ value: (DailyHealthData) -> Double?, format: String, unit: String,
                             minChange: Double) -> ChartStat? {
        guard let now = mean(recent.compactMap(value)) else { return nil }
        let text = String(format: format, now) + unit
        guard let before = mean(previous.compactMap(value)) else { return ChartStat(value: text) }
        return ChartStat(value: text, change: Self.change(now - before, format: format, unit: unit, minChange: minChange))
    }

    private func fitnessStat() -> ChartStat? {
        let target = userStore.weeklySessionTarget
        guard let now = TrainingScores.fitness(days: hk.dailyData, weeklyTarget: target).total else { return nil }
        let then = TrainingScores.fitness(days: hk.dailyData, weeklyTarget: target,
                                          asOf: Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now).total
        return ChartStat(value: "\(now)", change: then.flatMap { Self.change(Double(now - $0), format: "%.0f", unit: "", minChange: 2) })
    }

    private func readinessStat() -> ChartStat? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        func avg(_ range: ClosedRange<Int>) -> Double? {
            mean(range.compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
                .compactMap(readinessOn).map(Double.init))
        }
        guard let now = avg(0...13) else { return nil }
        return ChartStat(value: String(format: "%.0f", now),
                         change: avg(14...27).flatMap { Self.change(now - $0, format: "%.0f", unit: "", minChange: 3) })
    }

    private func runStat(recent: [DailyHealthData], previous: [DailyHealthData]) -> ChartStat? {
        let km: ([DailyHealthData]) -> Double = { $0.flatMap { $0.workouts(for: .run) }.compactMap(\.distanceKm).reduce(0, +) }
        let now = km(recent), before = km(previous)
        guard now > 0 || before > 0 else { return nil }
        let pct = before > 0 ? (now - before) / before * 100 : 0
        return ChartStat(value: String(format: "%.0f km", now),
                         change: before > 0 ? Self.change(pct, format: "%.0f", unit: "%", minChange: 5) : nil)
    }

    private func gymStat(recent: [DailyHealthData], previous: [DailyHealthData]) -> ChartStat? {
        let top: ([DailyHealthData]) -> Double? = { $0.flatMap { $0.workouts(for: .gym) }.compactMap(gymTop).max() }
        guard let now = top(recent) else { return nil }
        return ChartStat(value: Self.kg(now),
                         change: top(previous).flatMap { Self.change(now - $0, format: "%.1f", unit: " kg", minChange: 0.5) })
    }

    private func vo2Stat(recent: [DailyHealthData], previous: [DailyHealthData]) -> ChartStat? {
        guard let now = recent.compactMap(\.vo2Max).first else { return nil }
        return ChartStat(value: String(format: "%.1f", now),
                         change: previous.compactMap(\.vo2Max).first.flatMap { Self.change(now - $0, format: "%.1f", unit: "", minChange: 0.3) })
    }

    private func sleepStat(recent: [DailyHealthData], previous: [DailyHealthData]) -> ChartStat? {
        guard let now = mean(recent.compactMap { $0.sleep?.totalMinutes }) else { return nil }
        let text = "\(Int(now) / 60)h \(String(format: "%02d", Int(now) % 60))m"
        return ChartStat(value: text,
                         change: mean(previous.compactMap { $0.sleep?.totalMinutes }).flatMap {
                             Self.change(now - $0, format: "%.0f", unit: " min", minChange: 10) })
    }

    // MARK: - One week's details

    private func daysOfWeek(_ start: Date) -> [DailyHealthData] {
        let end = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start
        return hk.dailyData.filter { $0.date >= start && $0.date < end }.sorted { $0.date < $1.date }
    }

    private func fitnessAt(weekStart: Date) -> Int? {
        let end = Calendar.current.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        return TrainingScores.fitness(days: hk.dailyData, weeklyTarget: userStore.weeklySessionTarget,
                                      asOf: min(end, .now)).total
    }

    private func readinessAverage(_ weekStart: Date) -> Int? {
        mean(daysOfWeek(weekStart).compactMap { readinessOn($0.date) }.map(Double.init)).map { Int($0.rounded()) }
    }

    // MARK: - Fitness and readiness

    private func readinessOn(_ day: Date) -> Int? {
        TrainingScores.readiness(days: hk.dailyData, energy: { userStore.energy(for: $0) },
                                 injuries: injuries, on: day).total
    }

    private func fitnessHeadline() -> String {
        let cal = Calendar.current
        let target = userStore.weeklySessionTarget
        guard let now = TrainingScores.fitness(days: hk.dailyData, weeklyTarget: target).total else { return "Not enough data for a fitness score yet." }
        let then = TrainingScores.fitness(days: hk.dailyData, weeklyTarget: target,
                                          asOf: cal.date(byAdding: .day, value: -14, to: .now) ?? .now).total
        guard let then else { return "Fitness score \(now)." }
        let diff = now - then
        if abs(diff) < 2 { return "Fitness steady at \(now)." }
        return diff > 0
            ? "Fitness up \(diff) points to \(now) over the last two weeks."
            : "Fitness down \(-diff) points to \(now) over the last two weeks."
    }

    /// Average daily readiness for the last 14 days against the 14 before.
    private func readinessHeadline() -> String {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        func avg(_ range: ClosedRange<Int>) -> Double? {
            mean(range.compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
                .compactMap(readinessOn).map(Double.init))
        }
        guard let now = avg(0...13) else { return "No readiness scores in the last two weeks." }
        let current = Int(now.rounded())
        guard let before = avg(14...27) else { return "Readiness averaging \(current)." }
        let diff = Int((now - before).rounded())
        if abs(diff) < 3 { return "Readiness steady, averaging \(current)." }
        return diff > 0
            ? "Readiness up: averaging \(current), from \(Int(before.rounded()))."
            : "Readiness down: averaging \(current), from \(Int(before.rounded()))."
    }

    /// The fitness score at the end of each week (today for the current week).
    private func weeklyFitness(weeks: [WeekBucket]) -> [ChartDataPoint] {
        let cal = Calendar.current
        return weeks.compactMap { w in
            let weekEnd = cal.date(byAdding: .day, value: 6, to: w.start) ?? w.start
            return TrainingScores.fitness(days: hk.dailyData, weeklyTarget: userStore.weeklySessionTarget,
                                          asOf: min(weekEnd, .now)).total
                .map { ChartDataPoint(date: w.start, value: Double($0)) }
        }.reversed()
    }

    private func weeklyReadiness(weeks: [WeekBucket]) -> [ChartDataPoint] {
        weeks.compactMap { w in
            mean(w.days.compactMap { readinessOn($0.date) }.map(Double.init))
                .map { ChartDataPoint(date: w.start, value: $0) }
        }.reversed()
    }

    // MARK: - Formatting

    private static func kg(_ value: Double) -> String {
        value.rounded() == value ? "\(Int(value)) kg" : String(format: "%.1f kg", value)
    }

    // MARK: - Data aggregation

    private struct WeekBucket { let start: Date; let days: [DailyHealthData] }

    /// Weeks from the last year, oldest first, including the current week so far.
    private func lastWeeks(count: Int = 52) -> [WeekBucket] {
        let cal = Calendar.current
        let currentWeekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let cutoff = cal.date(byAdding: .weekOfYear, value: -count, to: currentWeekStart)!
        var groups: [Date: [DailyHealthData]] = [:]
        for day in hk.dailyData {
            let ws = cal.dateInterval(of: .weekOfYear, for: day.date)?.start ?? day.date
            guard ws >= cutoff else { continue }
            groups[ws, default: []].append(day)
        }
        return groups.keys.sorted().map { WeekBucket(start: $0, days: groups[$0]!) }
    }

    /// Minutes per group each week, newest first, from the first week with a workout.
    private func weeklyGroupMinutes(weeks: [WeekBucket]) -> [GroupWeek] {
        let all = weeks.map { w in
            GroupWeek(start: w.start, minutes: w.days.flatMap(\.workouts).reduce(into: [:]) {
                $0[userStore.group(for: $1.type), default: 0] += $1.durationMinutes
            })
        }
        return all.drop { $0.total == 0 }.reversed()
    }

    /// Weeks without a run count as 0 km, from the first week with a run onwards.
    private func weeklyRunDistance(weeks: [WeekBucket]) -> [ChartDataPoint] {
        let km = weeks.map { w in
            w.days.flatMap { $0.workouts(for: .run) }.compactMap(\.distanceKm).reduce(0, +)
        }
        guard let first = km.firstIndex(where: { $0 > 0 }) else { return [] }
        return weeks.indices.dropFirst(first).map { ChartDataPoint(date: weeks[$0].start, value: km[$0]) }.reversed()
    }

    /// Weeks without a weigh-in use the most recent earlier reading, marked as carried forward.
    private func weeklyAvgWeight(weeks: [WeekBucket]) -> [ChartDataPoint] {
        var last: Double? = nil
        var points: [ChartDataPoint] = []
        for w in weeks {
            if let avg = mean(w.days.compactMap(\.weight)) {
                last = avg
                points.append(ChartDataPoint(date: w.start, value: avg))
            } else if let last {
                points.append(ChartDataPoint(date: w.start, value: last, isCarriedForward: true))
            }
        }
        return points.reversed()
    }

    private func weeklyVO2(weeks: [WeekBucket]) -> [ChartDataPoint] {
        weeks.compactMap { w in
            w.days.compactMap(\.vo2Max).max().map { ChartDataPoint(date: w.start, value: $0) }
        }.reversed()
    }

    private func weeklyAvgEnergy(weeks: [WeekBucket]) -> [ChartDataPoint] {
        weeks.compactMap { w in
            mean(w.days.compactMap { userStore.energy(for: $0.date) }.map(Double.init))
                .map { ChartDataPoint(date: w.start, value: $0) }
        }.reversed()
    }

    /// The heaviest weight logged for any gym session that week.
    /// A gym session's top weight: for the chosen exercise, or the heaviest of all.
    private func gymTop(_ workout: HealthWorkout) -> Double? {
        guard let name = gymExercise?.lowercased() else { return userStore.gymWeight(for: workout.id) }
        return userStore.gymSets(for: workout.id)
            .filter { $0.exercise.trimmingCharacters(in: .whitespaces).lowercased() == name && $0.weight > 0 }
            .map(\.weight).max()
    }

    private func weeklyGymMax(weeks: [WeekBucket]) -> [ChartDataPoint] {
        weeks.compactMap { w in
            w.days.flatMap { $0.workouts(for: .gym) }
                .compactMap(gymTop)
                .max()
                .map { ChartDataPoint(date: w.start, value: $0) }
        }.reversed()
    }

    private func weeklyAvgSleep(weeks: [WeekBucket]) -> [ChartDataPoint] {
        weeks.compactMap { w in
            mean(w.days.compactMap { $0.sleep?.totalMinutes }).map { ChartDataPoint(date: w.start, value: $0 / 60) }
        }.reversed()
    }
}

// MARK: - Key points

/// One line of the summary at the top of Trends.
struct HealthPoint: Identifiable {
    enum Tone { case good, watch, neutral }
    let topic: String
    let icon: String
    let title: String
    let detail: String
    let tone: Tone
    /// How much it matters, 0 to 1. The three highest are shown.
    let weight: Double
    var id: String { topic }
}

/// Picks the three things most worth knowing from the same numbers the graphs show: the
/// last two weeks against the two before. Plain rules, worked out on the device.
enum HealthSummary {
    struct Pair {
        var now: Double?
        var before: Double?
        var change: Double? { now.flatMap { n in before.map { n - $0 } } }
    }

    struct Inputs {
        /// False when there are no workouts at all to talk about.
        var hasWorkouts = false
        var fitness = Pair()
        var readiness = Pair()
        /// Training minutes in each fortnight.
        var minutes = Pair()
        /// Strength sessions in the last fortnight, and whether there were any in the last year.
        var strengthSessions = 0
        var doesStrength = false
        /// Average minutes a night.
        var sleep = Pair()
        var energy = Pair()
        var vo2 = Pair()
        var weight = Pair()
        /// Heaviest gym weight in kg.
        var gym = Pair()
    }

    static func topThree(_ i: Inputs) -> [HealthPoint] {
        var points = [training(i), strength(i), fitness(i), readiness(i), vo2(i), weight(i), gym(i)].compactMap { $0 }
        if let both = sleepAndEnergy(i) { points.append(both) } else { points += [sleep(i), energy(i)].compactMap { $0 } }
        // With little recorded, say what's missing rather than leave the list short.
        if !points.isEmpty { points += missing(i) }
        return Array(points.sorted { $0.weight > $1.weight }.prefix(3))
    }

    private static func missing(_ i: Inputs) -> [HealthPoint] {
        func point(_ topic: String, _ icon: String, _ title: String, _ detail: String, _ weight: Double) -> HealthPoint {
            HealthPoint(topic: topic, icon: icon, title: title, detail: detail, tone: .neutral, weight: weight)
        }
        var list: [HealthPoint] = []
        if i.sleep.now == nil {
            list.append(point("sleep", "bed.double.fill", "Not enough sleep data",
                              "Fewer than three nights recorded in the last two weeks.", 0.15))
        }
        if i.energy.now == nil {
            list.append(point("energy", "bolt.fill", "Not enough energy scores",
                              "Log your energy each day to see how you're recovering.", 0.14))
        }
        if !i.hasWorkouts {
            list.append(point("training", "figure.run", "No workouts recorded",
                              "They appear here once Apple Health has some.", 0.13))
        }
        return list
    }

    private static func one(_ v: Double) -> String { String(format: "%.1f", v) }
    private static func whole(_ v: Double) -> String { "\(Int(v.rounded()))" }
    private static func hm(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return "\(m / 60)h \(String(format: "%02d", m % 60))m"
    }

    private static func training(_ i: Inputs) -> HealthPoint? {
        guard i.hasWorkouts else { return nil }
        let now = i.minutes.now ?? 0, before = i.minutes.before ?? 0
        let icon = "figure.run"
        guard now > 0 else {
            return HealthPoint(topic: "training", icon: icon, title: "No training in the last two weeks",
                               detail: before > 0 ? "You did \(whole(before)) minutes in the two weeks before. Ease back in."
                                                  : "Nothing in the two weeks before either. Start gently.",
                               tone: .watch, weight: 0.95)
        }
        let perWeek = "\(whole(now / 2)) minutes a week"
        guard before > 0 else {
            return HealthPoint(topic: "training", icon: icon, title: "You're back training",
                               detail: "\(perWeek), after two weeks off. Build up gradually.", tone: .good, weight: 0.7)
        }
        let pct = (now / before - 1) * 100
        if pct >= 50 && now - before >= 60 {
            return HealthPoint(topic: "training", icon: icon, title: "Training has jumped \(whole(pct))%",
                               detail: "Now \(perWeek), up from \(whole(before / 2)). Keep the next week steady.",
                               tone: .watch, weight: 0.9)
        }
        if pct <= -40 {
            return HealthPoint(topic: "training", icon: icon, title: "Training is down \(whole(-pct))%",
                               detail: "Now \(perWeek), from \(whole(before / 2)).", tone: .watch, weight: 0.75)
        }
        let steady = abs(pct) < 10
        return HealthPoint(topic: "training", icon: icon,
                           title: steady ? "Training is steady" : "Training is \(pct > 0 ? "up" : "down") \(whole(abs(pct)))%",
                           detail: steady ? "\(perWeek), about the same as before." : "Now \(perWeek), from \(whole(before / 2)).",
                           tone: pct >= 10 ? .good : .neutral, weight: steady ? 0.35 : 0.45)
    }

    private static func strength(_ i: Inputs) -> HealthPoint? {
        guard i.doesStrength, i.strengthSessions == 0, (i.minutes.now ?? 0) > 0 else { return nil }
        return HealthPoint(topic: "strength", icon: "dumbbell.fill", title: "No strength work in two weeks",
                           detail: "The rest of your training has carried on without it.", tone: .watch, weight: 0.55)
    }

    private static func fitness(_ i: Inputs) -> HealthPoint? {
        guard let now = i.fitness.now else { return nil }
        let icon = "chart.line.uptrend.xyaxis"
        guard let d = i.fitness.change, abs(d) >= 3 else {
            return HealthPoint(topic: "fitness", icon: icon, title: "Fitness is \(i.fitness.before == nil ? "" : "steady at ")\(whole(now))",
                               detail: "Out of 100, against your own best.", tone: .neutral, weight: 0.4)
        }
        return HealthPoint(topic: "fitness", icon: icon,
                           title: "Fitness is \(d > 0 ? "up" : "down") \(whole(abs(d))) points",
                           detail: "Now \(whole(now)) out of 100, from \(whole(now - d)) two weeks ago.",
                           tone: d > 0 ? .good : .watch, weight: 0.6 + min(abs(d), 20) / 100)
    }

    private static func readiness(_ i: Inputs) -> HealthPoint? {
        guard let now = i.readiness.now else { return nil }
        let icon = "bolt.heart.fill"
        let from = i.readiness.before.map { ", from \(whole($0)) before" } ?? ""
        if now < 55 {
            return HealthPoint(topic: "readiness", icon: icon, title: "Readiness is low at \(whole(now))",
                               detail: "Average out of 100\(from). Favour easier days.", tone: .watch, weight: 0.85)
        }
        if let d = i.readiness.change, abs(d) >= 5 {
            return HealthPoint(topic: "readiness", icon: icon, title: "Readiness is \(d > 0 ? "up" : "down") to \(whole(now))",
                               detail: "Average out of 100\(from).", tone: d > 0 ? .good : .watch, weight: d > 0 ? 0.55 : 0.65)
        }
        return HealthPoint(topic: "readiness", icon: icon, title: "Readiness is \(now >= 75 ? "good" : "fair") at \(whole(now))",
                           detail: "Average out of 100 over two weeks.", tone: now >= 75 ? .good : .neutral, weight: 0.38)
    }

    private static func sleepAndEnergy(_ i: Inputs) -> HealthPoint? {
        guard let s = i.sleep.change, let e = i.energy.change, let sleep = i.sleep.now, let energy = i.energy.now,
              s <= -20, e <= -0.7 else { return nil }
        return HealthPoint(topic: "sleep", icon: "bed.double.fill", title: "Sleep and energy are both down",
                           detail: "\(hm(sleep)) a night, \(whole(-s)) minutes less, and energy at \(one(energy)) out of 10, down \(one(-e)).",
                           tone: .watch, weight: 0.92)
    }

    private static func sleep(_ i: Inputs) -> HealthPoint? {
        guard let now = i.sleep.now else { return nil }
        let icon = "bed.double.fill"
        let d = i.sleep.change ?? 0
        let versus = abs(d) >= 10 ? "\(whole(abs(d))) minutes \(d > 0 ? "more" : "less") than before" : nil
        if now < 420 {
            return HealthPoint(topic: "sleep", icon: icon, title: "Sleep is short at \(hm(now)) a night",
                               detail: (versus.map { $0 + ". " } ?? "") + "Most adults need at least 7 hours.",
                               tone: .watch, weight: now < 360 ? 0.9 : 0.68)
        }
        if abs(d) >= 20, let versus {
            return HealthPoint(topic: "sleep", icon: icon, title: "Sleep is \(d > 0 ? "up" : "down") to \(hm(now)) a night",
                               detail: versus + ".", tone: d > 0 ? .good : .watch, weight: d > 0 ? 0.5 : 0.6)
        }
        return HealthPoint(topic: "sleep", icon: icon, title: "Sleep is good at \(hm(now)) a night",
                           detail: "Much the same as before.", tone: .good, weight: 0.36)
    }

    private static func energy(_ i: Inputs) -> HealthPoint? {
        guard let now = i.energy.now else { return nil }
        let icon = "bolt.fill"
        let from = i.energy.before.map { "From \(one($0)) in the two weeks before." } ?? "Average over two weeks."
        if now <= 4.5 {
            return HealthPoint(topic: "energy", icon: icon, title: "Energy is low at \(one(now)) out of 10",
                               detail: from, tone: .watch, weight: 0.8)
        }
        if let d = i.energy.change, abs(d) >= 0.7 {
            return HealthPoint(topic: "energy", icon: icon, title: "Energy is \(d > 0 ? "up" : "down") to \(one(now)) out of 10",
                               detail: from, tone: d > 0 ? .good : .watch, weight: d > 0 ? 0.52 : 0.66)
        }
        return HealthPoint(topic: "energy", icon: icon, title: "Energy is \(i.energy.before == nil ? "" : "steady at ")\(one(now)) out of 10",
                           detail: "Average over two weeks.", tone: .neutral, weight: 0.3)
    }

    private static func vo2(_ i: Inputs) -> HealthPoint? {
        guard let now = i.vo2.now, let d = i.vo2.change, abs(d) >= 0.5 else { return nil }
        return HealthPoint(topic: "vo2", icon: "lungs.fill", title: "VO₂ max is \(d > 0 ? "up" : "down") to \(one(now))",
                           detail: "From \(one(now - d)) in the two weeks before.", tone: d > 0 ? .good : .watch, weight: 0.58)
    }

    private static func weight(_ i: Inputs) -> HealthPoint? {
        guard let now = i.weight.now else { return nil }
        guard let d = i.weight.change, abs(d) >= 0.7 else {
            return HealthPoint(topic: "weight", icon: "scalemass.fill", title: "Weight is \(i.weight.before == nil ? "" : "steady at ")\(one(now)) kg",
                               detail: "Average over two weeks.", tone: .neutral, weight: 0.2)
        }
        return HealthPoint(topic: "weight", icon: "scalemass.fill", title: "Weight is \(d > 0 ? "up" : "down") \(one(abs(d))) kg",
                           detail: "Now averaging \(one(now)) kg.", tone: .neutral, weight: abs(d) >= 1.5 ? 0.62 : 0.48)
    }

    private static func gym(_ i: Inputs) -> HealthPoint? {
        guard let now = i.gym.now, let d = i.gym.change, d >= 2.5 else { return nil }
        return HealthPoint(topic: "gym", icon: "dumbbell.fill", title: "You're lifting heavier",
                           detail: "Top weight \(one(now)) kg, up \(one(d)) kg.", tone: .good, weight: 0.46)
    }
}

/// The three key points, at the top of Trends.
struct KeyPointsCard: View {
    let points: [HealthPoint]

    private func color(_ tone: HealthPoint.Tone) -> Color {
        switch tone {
        case .good: .green
        case .watch: .orange
        case .neutral: .appTeal
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Your health right now").font(.headline)
            if points.isEmpty {
                Text("Key points appear here once there are a few days of workouts, sleep or energy scores.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(points) { p in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: p.icon)
                        .font(.subheadline.bold())
                        .foregroundStyle(color(p.tone))
                        .frame(width: 32, height: 32)
                        .background(color(p.tone).opacity(0.15), in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.title).font(.subheadline.weight(.semibold))
                        Text(p.detail).font(.footnote).foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
            if !points.isEmpty {
                Text("Last two weeks compared with the two before. Orange is worth watching.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// One week's training minutes, split by group.
struct GroupWeek: Identifiable {
    let start: Date
    let minutes: [ActivityGroup: Int]
    var id: Date { start }
    var total: Int { minutes.values.reduce(0, +) }
}

/// A stacked bar per week showing how training splits between the groups. Newest week on
/// the left, like the other charts.
struct GroupMinutesChart: View {
    let weeks: [GroupWeek]
    let onSelectWeek: (Date) -> Void

    private static let labelFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "d MMM"; return f
    }()

    private var used: [ActivityGroup] {
        ActivityGroup.allCases.filter { g in weeks.contains { ($0.minutes[g] ?? 0) > 0 } }
    }

    /// Average minutes a week over the last four full weeks.
    private func average(_ g: ActivityGroup) -> Int {
        let thisWeek = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let recent = weeks.filter { $0.start < thisWeek }.prefix(4)
        guard !recent.isEmpty else { return 0 }
        return recent.map { $0.minutes[g] ?? 0 }.reduce(0, +) / recent.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Weekly Minutes by Group")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                if weeks.isEmpty {
                    Text("No workouts yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(height: 120)
                        .frame(maxWidth: .infinity)
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(used) { g in
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    Circle().fill(g.color).frame(width: 8, height: 8)
                                    Text(g.name).font(.caption2).foregroundStyle(.secondary)
                                        .lineLimit(1).minimumScaleFactor(0.7)
                                }
                                Text("\(average(g)) min").font(.subheadline.bold()).monospacedDigit()
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    Text("Weekly average over the last four full weeks")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if weeks.count > 8 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            chart.frame(width: CGFloat(weeks.count) * 40)
                        }
                        .defaultScrollAnchor(.leading)
                    } else {
                        chart
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var chart: some View {
        Chart {
            ForEach(weeks) { w in
                ForEach(used) { g in
                    BarMark(x: .value("Week", Self.key(w.start)),
                            y: .value("Minutes", w.minutes[g] ?? 0),
                            width: .fixed(22))
                        .foregroundStyle(g.color)
                        .accessibilityLabel("\(g.name), week of \(Self.labelFmt.string(from: w.start))")
                }
                if w.total > 0 {
                    PointMark(x: .value("Week", Self.key(w.start)), y: .value("Minutes", w.total))
                        .symbol {
                            Text("\(w.total)")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Color.secondary)
                                .fixedSize()
                                .offset(y: -8)
                        }
                }
            }
        }
        .chartXScale(domain: weeks.map { Self.key($0.start) })
        .chartYScale(domain: 0...(Double(weeks.map(\.total).max() ?? 1) * 1.12))
        .chartYAxis { AxisMarks(position: .leading) }
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let k = value.as(String.self), let w = weeks.first(where: { Self.key($0.start) == k }) {
                        Text(Self.labelFmt.string(from: w.start)).font(.system(size: 9)).fixedSize()
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onTapGesture { location in
                        guard let plot = proxy.plotFrame,
                              let k: String = proxy.value(atX: location.x - geo[plot].origin.x),
                              let week = weeks.first(where: { Self.key($0.start) == k }) else { return }
                        onSelectWeek(week.start)
                    }
            }
        }
        .frame(height: 220)
    }

    /// Weeks are separate categories, so bars sit evenly with the newest first.
    private static func key(_ date: Date) -> String { String(Int(date.timeIntervalSince1970)) }
}

/// Everything about one week, shown when a point on a Trends chart is tapped.
struct WeekDetailSheet: View {
    let start: Date
    let days: [DailyHealthData]
    let fitness: Int?
    let readiness: Int?
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss

    private static let rangeFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "d MMM"; return f
    }()
    private static let dayFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE d"; return f
    }()

    private var title: String {
        let end = Calendar.current.date(byAdding: .day, value: 6, to: start) ?? start
        return "\(Self.rangeFmt.string(from: start)) – \(Self.rangeFmt.string(from: end))"
    }

    private func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    var body: some View {
        NavigationStack {
            List {
                Section("Scores") {
                    row("Fitness (end of week)", fitness.map { "\($0)" })
                    row("Average readiness", readiness.map { "\($0)" })
                }
                Section("Training") {
                    let workouts = days.flatMap(\.workouts)
                    row("Sessions", "\(workouts.count)")
                    row("Total time", "\(workouts.map(\.durationMinutes).reduce(0, +)) min")
                    let km = workouts.filter { $0.type == .run }.compactMap(\.distanceKm).reduce(0, +)
                    if km > 0 { row("Running", String(format: "%.1f km", km)) }
                    ForEach(days.filter { !$0.workouts.isEmpty }) { day in
                        ForEach(day.workouts) { w in
                            HStack {
                                Image(systemName: w.type.icon).foregroundStyle(w.type.color).frame(width: 22)
                                Text(Self.dayFmt.string(from: day.date))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 56, alignment: .leading)
                                Text(w.type.displayName.capitalized)
                                Spacer()
                                Text("\(w.durationMinutes) min" + (w.distanceKm.map { String(format: " · %.1f km", $0) } ?? ""))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                }
                Section("Body and recovery") {
                    row("Average energy", mean(days.compactMap { userStore.energy(for: $0.date) }.map(Double.init))
                        .map { String(format: "%.1f / 10", $0) })
                    row("Average sleep", mean(days.compactMap { $0.sleep?.totalMinutes })
                        .map { "\(Int($0) / 60)h \(String(format: "%02d", Int($0) % 60))m" })
                    row("Average weight", mean(days.compactMap(\.weight)).map { String(format: "%.1f kg", $0) })
                    row("VO₂ max", days.compactMap(\.vo2Max).max().map { String(format: "%.1f", $0) })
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

    private func row(_ label: String, _ value: String?) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value ?? "–").foregroundStyle(.secondary).monospacedDigit()
        }
    }
}
