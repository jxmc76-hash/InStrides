import SwiftUI
import SwiftData
import Charts

/// All entries for one body part, newest first.
struct InjuryGroup: Identifiable {
    let id: String
    let entries: [Injury]

    var name: String { entries[0].bodyPart }
    var latest: Injury { entries[0] }
    var firstDate: Date { entries[entries.count - 1].date }
    var peakPain: Int { entries.map(\.pain).max() ?? 0 }
    /// Recent injuries start expanded; older ones start folded away.
    var isRecent: Bool {
        latest.date >= Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
    }

    static func key(for bodyPart: String) -> String {
        bodyPart.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// What the add sheet should start with.
struct AddInjuryRequest: Identifiable {
    let id = UUID()
    var bodyPart = ""
    var pain = 5
}

struct InjuriesView: View {
    @Environment(\.modelContext) private var context
    @Query private var allInjuries: [Injury]
    @State private var addRequest: AddInjuryRequest? = nil
    @State private var editInjury: Injury? = nil
    @Environment(UndoCenter.self) private var undoCenter
    /// Groups the user has opened or folded by hand.
    @State private var expandedOverride: [String: Bool] = [:]

    /// Entries grouped by body part, most recently updated injury first.
    private var groups: [InjuryGroup] {
        var order: [String] = []
        var byKey: [String: [Injury]] = [:]
        for injury in allInjuries.sorted(by: { $0.date > $1.date }) {
            let key = InjuryGroup.key(for: injury.bodyPart)
            if byKey[key] == nil { order.append(key) }
            byKey[key, default: []].append(injury)
        }
        return order.map { InjuryGroup(id: $0, entries: byKey[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if allInjuries.isEmpty {
                    emptyState
                } else {
                    injuryList
                }
            }
            .navigationTitle("Injuries")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { addRequest = AddInjuryRequest() } label: { Image(systemName: "plus") }
                }
            }
            .sheet(item: $addRequest) { request in
                InjuryFormSheet(request: request, suggestions: groups.prefix(8).map(\.name)) { injury in
                    context.insert(injury)
                    try? context.save()
                    // Make sure the injury just logged is open.
                    expandedOverride[InjuryGroup.key(for: injury.bodyPart)] = true
                }
            }
            .sheet(item: $editInjury) { injury in
                InjuryEditSheet(injury: injury)
            }
        }
    }

    private func delete(_ injury: Injury) {
        let date = injury.date, part = injury.bodyPart, pain = injury.pain, notes = injury.notes
        withAnimation { context.delete(injury) }
        try? context.save()
        undoCenter.show("Entry deleted") {
            context.insert(Injury(date: date, bodyPart: part, pain: pain, notes: notes))
            try? context.save()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "bandage")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("No Injuries Logged")
                .font(.title2.bold())
            Text("Track pain and injuries to spot patterns over time.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Add Entry") { addRequest = AddInjuryRequest() }
                .buttonStyle(.borderedProminent)
            Spacer()
        }
    }

    private func isExpanded(_ group: InjuryGroup) -> Bool {
        expandedOverride[group.id] ?? group.isRecent
    }

    private var injuryList: some View {
        List {
            ForEach(groups) { group in
                Section {
                    if isExpanded(group) {
                        InjuryRunningChart(group: group)
                        InjuryFactorsCard(group: group)
                        ForEach(group.entries) { injury in
                            Button { editInjury = injury } label: {
                                InjuryEntryRow(injury: injury)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    delete(injury)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    InjuryGroupHeader(
                        group: group,
                        expanded: isExpanded(group),
                        onToggle: { expandedOverride[group.id] = !isExpanded(group) },
                        onAdd: { addRequest = AddInjuryRequest(bodyPart: group.name, pain: group.latest.pain) })
                }
            }
        }
        .listStyle(.plain)
        .contentWidth(760)
    }
}

struct InjuryGroupHeader: View {
    let group: InjuryGroup
    let expanded: Bool
    let onToggle: () -> Void
    let onAdd: () -> Void

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "d MMM yy"; return f
    }()

    private var summary: String {
        let count = group.entries.count
        let entries = count == 1 ? "1 entry" : "\(count) entries"
        return "\(entries) · since \(Self.dateFmt.string(from: group.firstDate)) · peak \(group.peakPain)"
    }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                HStack(spacing: 8) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(group.name)
                            .font(.headline)
                            .foregroundStyle(Color.primary)
                        Text(summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    PainBadge(pain: group.latest.pain)
                }
                .contentShape(Rectangle())
            }
            // Plain, so the heading isn't tinted like a link.
            .buttonStyle(.plain)

            Button(action: onAdd) {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.appTeal)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Add today's entry for \(group.name)")
        }
        .textCase(nil)
        .padding(.vertical, 4)
    }
}

/// One day's entry inside an injury group (the body part is in the group heading).
struct InjuryEntryRow: View {
    let injury: Injury

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f
    }()

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(Self.dateFmt.string(from: injury.date))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 92, alignment: .leading)
            Text(injury.notes.isEmpty ? "No notes" : injury.notes)
                .font(.subheadline)
                .foregroundStyle(injury.notes.isEmpty ? .tertiary : .primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            PainBadge(pain: injury.pain)
        }
        .padding(.leading, 20)
        .padding(.vertical, 2)
    }
}

struct PainBadge: View {
    let pain: Int

    private var color: Color {
        switch pain {
        case 1...3: .green
        case 4...6: .orange
        default: .red
        }
    }

    var body: some View {
        Text("\(pain)")
            .font(.caption.bold())
            .foregroundStyle(.white)
            .frame(width: 26, height: 26)
            .background(color, in: Circle())
    }
}

// MARK: - Add form

struct InjuryFormSheet: View {
    /// Recent injury names to pick from instead of typing.
    let suggestions: [String]
    let onCreated: (Injury) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var bodyPart: String
    @State private var pain: Int
    @State private var notes = ""

    init(request: AddInjuryRequest, suggestions: [String], onCreated: @escaping (Injury) -> Void) {
        self.suggestions = suggestions
        self.onCreated = onCreated
        _bodyPart = State(initialValue: request.bodyPart)
        _pain = State(initialValue: request.pain)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("e.g. Left knee, Achilles", text: $bodyPart)
                    if !suggestions.isEmpty {
                        suggestionChips
                    }
                }
                Section("Pain (1 – 10)") {
                    HStack {
                        Slider(value: Binding(
                            get: { Double(pain) },
                            set: { pain = Int($0.rounded()) }
                        ), in: 1.0...10.0, step: 1.0)
                        .tint(painColor)
                        PainBadge(pain: pain)
                    }
                }
                Section("Notes") {
                    TextField("Optional", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle("New Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onCreated(Injury(date: date, bodyPart: bodyPart.trimmingCharacters(in: .whitespaces), pain: pain, notes: notes.trimmingCharacters(in: .whitespaces)))
                        dismiss()
                    }
                    .disabled(bodyPart.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private var suggestionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { name in
                    let selected = InjuryGroup.key(for: name) == InjuryGroup.key(for: bodyPart)
                    Button { bodyPart = name } label: {
                        Text(name)
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(selected ? Color.appTeal : Color(uiColor: .tertiarySystemFill),
                                        in: Capsule())
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }

    private var painColor: Color {
        switch pain {
        case 1...3: .green
        case 4...6: .orange
        default: .red
        }
    }
}

// MARK: - Edit form

struct InjuryEditSheet: View {
    let injury: Injury
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var bodyPart: String
    @State private var pain: Int
    @State private var notes: String

    init(injury: Injury) {
        self.injury = injury
        _date = State(initialValue: injury.date)
        _bodyPart = State(initialValue: injury.bodyPart)
        _pain = State(initialValue: injury.pain)
        _notes = State(initialValue: injury.notes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Body Part", text: $bodyPart)
                }
                Section("Pain (1 – 10)") {
                    HStack {
                        Slider(value: Binding(
                            get: { Double(pain) },
                            set: { pain = Int($0.rounded()) }
                        ), in: 1.0...10.0, step: 1.0)
                        .tint(painColor)
                        PainBadge(pain: pain)
                    }
                }
                Section("Notes") {
                    TextField("Optional", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle("Edit Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        injury.date = date
                        injury.bodyPart = bodyPart.trimmingCharacters(in: .whitespaces)
                        injury.pain = pain
                        injury.notes = notes.trimmingCharacters(in: .whitespaces)
                        try? injury.modelContext?.save()
                        dismiss()
                    }
                    .disabled(bodyPart.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private var painColor: Color {
        switch pain {
        case 1...3: .green
        case 4...6: .orange
        default: .red
        }
    }
}

// MARK: - Pain vs running

/// One chart per injury: pain over time, with run days as small bars along the bottom
/// (taller = further), and a sentence on whether running seems to set it off.
struct InjuryRunningChart: View {
    let group: InjuryGroup
    @Environment(HealthKitManager.self) private var hk

    private let cal = Calendar.current

    private var range: ClosedRange<Date> {
        let start = cal.date(byAdding: .day, value: -7, to: cal.startOfDay(for: group.firstDate)) ?? group.firstDate
        let end = max(cal.startOfDay(for: group.latest.date), cal.startOfDay(for: .now))
        return start...end
    }

    private var runs: [(date: Date, km: Double)] {
        hk.dailyData
            .filter { range.contains($0.date) }
            .map { ($0.date, $0.workouts(for: .run).compactMap(\.distanceKm).reduce(0, +)) }
            .filter { $0.km > 0 }
    }

    private var painPoints: [(date: Date, pain: Int)] {
        group.entries.map { (cal.startOfDay(for: $0.date), $0.pain) }.sorted { $0.date < $1.date }
    }

    /// Run bars sit in the bottom third of the 0–10 pain scale, scaled to the longest run.
    private func barHeight(_ km: Double) -> Double {
        let longest = runs.map(\.km).max() ?? 1
        return max(0.4, km / longest * 3)
    }

    private func kmBefore(_ date: Date) -> Double {
        let from = cal.date(byAdding: .day, value: -7, to: date) ?? date
        return runs.filter { $0.date >= from && $0.date < date }.map(\.km).reduce(0, +)
    }

    private var summary: String {
        guard !runs.isEmpty else { return "No runs recorded since this started." }
        let points = painPoints
        let flareDates = zip(points, points.dropFirst()).filter { $1.pain > $0.pain }.map(\.1.date)
        guard !flareDates.isEmpty else { return "Pain hasn't gone up after any runs so far." }
        let before = flareDates.map(kmBefore).reduce(0, +) / Double(flareDates.count)
        let days = Double(cal.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day ?? 7)
        let usual = runs.map(\.km).reduce(0, +) / max(1, days / 7)
        if before > usual * 1.3 && before - usual >= 2 {
            return String(format: "Pain tended to rise after bigger running weeks (%.0f km vs your usual %.0f).", before, usual)
        }
        return "Running doesn't look like the trigger: pain rose after quieter weeks too."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(runs, id: \.date) { r in
                    BarMark(x: .value("Day", r.date, unit: .day),
                            yStart: .value("Base", 0),
                            yEnd: .value("Run", barHeight(r.km)),
                            width: .fixed(4))
                        .foregroundStyle(WorkoutType.run.color.opacity(0.6))
                }
                ForEach(painPoints, id: \.date) { p in
                    LineMark(x: .value("Day", p.date, unit: .day), y: .value("Pain", p.pain))
                        .foregroundStyle(.red)
                        .interpolationMethod(.monotone)
                    if painPoints.count < 3 {
                        PointMark(x: .value("Day", p.date, unit: .day), y: .value("Pain", p.pain))
                            .foregroundStyle(.red)
                    }
                }
            }
            .chartXScale(domain: range, range: .plotDimension(padding: 6))
            .chartYScale(domain: 0...10)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 5, 10]) {
                    AxisGridLine()
                    AxisValueLabel().font(.caption2)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated)).font(.caption2)
                }
            }
            .frame(height: 130)
            .dynamicTypeSize(...DynamicTypeSize.large)

            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Capsule().fill(.red).frame(width: 14, height: 3)
                    Text("Pain")
                }
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 1).fill(WorkoutType.run.color.opacity(0.6)).frame(width: 4, height: 10)
                    Text("Runs (taller = longer)")
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            Text(summary)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - What goes with worse days

/// Compares the 3 days before this injury's worse days (pain above its usual) with the
/// 3 days before its better days: training, running, sleep, energy and eating.
struct InjuryFactorsCard: View {
    let group: InjuryGroup
    @Environment(HealthKitManager.self) private var hk
    @EnvironmentObject var userStore: UserStore

    private let cal = Calendar.current

    struct Finding: Identifiable {
        let id = UUID()
        let name: String
        let text: String
        /// How big the difference is, for ordering.
        let strength: Double
    }

    private func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    private func day(_ d: Date) -> DailyHealthData? {
        hk.dailyData.first { $0.date == d }
    }

    /// The 3 days before `d`.
    private func window(_ d: Date) -> [Date] {
        (1...3).compactMap { cal.date(byAdding: .day, value: -$0, to: d) }
    }

    private static func hm(_ minutes: Double) -> String {
        "\(Int(minutes) / 60)h \(String(format: "%02d", Int(minutes) % 60))m"
    }

    private var analysis: (worse: Int, better: Int, findings: [Finding], noLink: [String])? {
        // One pain score per day (the highest, if logged twice).
        var byDay: [Date: Int] = [:]
        for e in group.entries {
            let d = cal.startOfDay(for: e.date)
            byDay[d] = max(byDay[d] ?? 0, e.pain)
        }
        let pains = byDay.values.sorted()
        guard pains.count >= 6 else { return nil }
        let usual = pains[pains.count / 2]
        let worse = byDay.filter { $0.value > usual }.map(\.key)
        let better = byDay.filter { $0.value <= usual }.map(\.key)
        guard worse.count >= 3, better.count >= 3 else { return nil }

        var findings: [Finding] = []
        var noLink: [String] = []

        // Compares one measure across the two groups. `diff` returns a sentence and a
        // strength when the gap is big enough to mention, else nil.
        func compare(_ name: String, _ value: (Date) -> Double?, _ diff: (Double, Double) -> (String, Double)?) {
            guard let w = mean(worse.compactMap(value)), worse.compactMap(value).count >= 3,
                  let b = mean(better.compactMap(value)), better.compactMap(value).count >= 3 else { return }
            if let (text, strength) = diff(w, b) {
                findings.append(Finding(name: name, text: text, strength: strength))
            } else {
                noLink.append(name.lowercased())
            }
        }

        compare("Training", { d in
            Double(window(d).compactMap(day).flatMap(\.workouts).map(\.durationMinutes).reduce(0, +))
        }) { w, b in
            guard abs(w - b) >= 15, abs(w - b) / max(b, 1) >= 0.2 else { return nil }
            return ("\(w > b ? "More" : "Less") training: \(Int(w)) min in the 3 days before vs \(Int(b)) min",
                    abs(w - b) / max(b, 1))
        }

        compare("Running", { d in
            window(d).compactMap(day).flatMap { $0.workouts(for: .run) }.compactMap(\.distanceKm).reduce(0, +)
        }) { w, b in
            guard abs(w - b) >= 2, abs(w - b) / max(b, 1) >= 0.25 else { return nil }
            return (String(format: "%@ running: %.0f km in the 3 days before vs %.0f km", w > b ? "More" : "Less", w, b),
                    abs(w - b) / max(b, 1))
        }

        compare("Sleep", { d in day(d)?.sleep?.totalMinutes }) { w, b in
            guard abs(w - b) >= 20 else { return nil }
            return ("\(w < b ? "Less" : "More") sleep the night before: \(Self.hm(w)) vs \(Self.hm(b))", abs(w - b) / max(b, 1))
        }

        compare("Energy", { d in
            mean(window(d).compactMap { userStore.energy(for: $0) }.map(Double.init))
        }) { w, b in
            guard abs(w - b) >= 0.8 else { return nil }
            return (String(format: "%@ energy: %.1f/10 vs %.1f/10", w < b ? "Lower" : "Higher", w, b), abs(w - b) / 10)
        }

        compare("Eating", { d in
            let answers = window(d).compactMap { userStore.ateHealthily(on: $0) }
            return answers.isEmpty ? nil : Double(answers.filter { $0 }.count) / Double(answers.count)
        }) { w, b in
            guard abs(w - b) >= 0.25 else { return nil }
            return ("\(w < b ? "Less" : "More") healthy eating: \(Int(w * 100))% of days vs \(Int(b * 100))%", abs(w - b))
        }

        return (worse.count, better.count, findings.sorted { $0.strength > $1.strength }, noLink)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("What goes with worse days", systemImage: "magnifyingglass")
                .font(.subheadline.bold())

            if let a = analysis {
                if a.findings.isEmpty {
                    Text("Nothing stands out yet: training, sleep, energy and eating look similar before worse and better days.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Worse days tend to follow:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(a.findings) { f in
                        Label(f.text, systemImage: "circle.fill")
                            .labelStyle(BulletLabelStyle())
                            .font(.subheadline)
                    }
                }
                if !a.noLink.isEmpty {
                    Text("No clear link with: " + a.noLink.joined(separator: ", ") + ".")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("Based on \(a.worse) worse and \(a.better) better days. These are patterns, not proof of cause.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                Text("Needs a few more entries, with some days worse than others, before patterns can show.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .padding(.vertical, 4)
    }
}

private struct BulletLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•").foregroundStyle(.red)
            configuration.title
        }
    }
}
