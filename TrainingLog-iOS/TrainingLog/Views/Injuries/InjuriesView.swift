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
    @State private var showExport = false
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
                    Button { showExport = true } label: { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Export data")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { addRequest = AddInjuryRequest() } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showExport) {
                ExportSheet(injuries: allInjuries, groups: groups)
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

// MARK: - Export

/// Exports injury entries and a day-by-day record of training, sleep, energy and eating as
/// CSV files, for analysing recovery somewhere else (a spreadsheet, another app, an AI).
struct ExportSheet: View {
    let injuries: [Injury]
    let groups: [InjuryGroup]
    @Environment(HealthKitManager.self) private var hk
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss

    enum Period: String, CaseIterable, Identifiable {
        case month = "30 days", quarter = "90 days", half = "6 months", year = "1 year", all = "Everything"
        var id: String { rawValue }
        var days: Int? {
            switch self {
            case .month: 30
            case .quarter: 90
            case .half: 182
            case .year: 365
            case .all: nil
            }
        }
    }

    @State private var period: Period = .quarter
    /// Injury group id, or "" for every injury.
    @State private var injuryKey: String = ""
    @State private var files: [URL] = []

    private var selectedInjuries: [Injury] {
        injuries.filter { injuryKey.isEmpty || InjuryGroup.key(for: $0.bodyPart) == injuryKey }
    }

    private var startDate: Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        if let days = period.days { return cal.date(byAdding: .day, value: -(days - 1), to: today) ?? today }
        let earliest = (hk.dailyData.map(\.date) + injuries.map(\.date)).min() ?? today
        return cal.startOfDay(for: earliest)
    }

    private var entryCount: Int { selectedInjuries.filter { $0.date >= startDate }.count }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Period", selection: $period) {
                        ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Injury", selection: $injuryKey) {
                        Text("All injuries").tag("")
                        ForEach(groups) { g in Text(g.name).tag(g.id) }
                    }
                } footer: {
                    Text("\(entryCount) injury \(entryCount == 1 ? "entry" : "entries") from \(startDate.formatted(.dateTime.day().month(.abbreviated).year())).")
                }

                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("injuries.csv").font(.subheadline.weight(.medium))
                            Text("Each injury entry: date, injury, pain out of 10, notes.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "bandage") }
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("daily.csv").font(.subheadline.weight(.medium))
                            Text("One row per day: pain, minutes of each activity, km, sleep, energy, healthy eating, weight and theme.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "calendar") }
                } header: {
                    Text("Files")
                } footer: {
                    Text("CSV files open in Numbers, Excel and Google Sheets, and can be uploaded to most apps and AI tools.")
                }

                Section {
                    ShareLink(items: files) {
                        Label("Export", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                            .font(.headline)
                    }
                    .disabled(files.isEmpty)
                }
            }
            .navigationTitle("Export data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task(id: "\(period.rawValue)|\(injuryKey)") { files = makeFiles() }
        }
    }

    // MARK: Building the files

    private func makeFiles() -> [URL] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("InStrides export", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let injuriesURL = dir.appendingPathComponent("injuries.csv")
        let dailyURL = dir.appendingPathComponent("daily.csv")
        do {
            try injuriesCSV().write(to: injuriesURL, atomically: true, encoding: .utf8)
            try dailyCSV().write(to: dailyURL, atomically: true, encoding: .utf8)
            return [injuriesURL, dailyURL]
        } catch {
            return []
        }
    }

    private static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    private func field(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private func number(_ v: Double?, _ decimals: Int = 1) -> String {
        guard let v else { return "" }
        return String(format: "%.\(decimals)f", v)
    }

    private func injuriesCSV() -> String {
        var lines = ["date,injury,pain_out_of_10,notes"]
        for i in selectedInjuries.filter({ $0.date >= startDate }).sorted(by: { $0.date < $1.date }) {
            lines.append([Self.dayFmt.string(from: i.date), field(i.bodyPart), "\(i.pain)", field(i.notes)].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func dailyCSV() -> String {
        let cal = Calendar.current
        let types = WorkoutType.allCases
        let byDay = Dictionary(hk.dailyData.map { (cal.startOfDay(for: $0.date), $0) }, uniquingKeysWith: { a, _ in a })
        var painByDay: [Date: Int] = [:]
        for i in selectedInjuries {
            let d = cal.startOfDay(for: i.date)
            painByDay[d] = max(painByDay[d] ?? 0, i.pain)
        }

        var header = ["date", "pain_out_of_10"]
        header += types.map { "\($0.rawValue.lowercased())_min" }
        header += ["run_km", "swim_km", "total_min", "sessions",
                   "sleep_hours", "bedtime", "sleep_score", "energy_out_of_10",
                   "ate_healthily", "weight_kg", "vo2max", "theme"]
        var lines = [header.joined(separator: ",")]

        var day = startDate
        let today = cal.startOfDay(for: .now)
        while day <= today {
            let data = byDay[day]
            let workouts = data?.workouts ?? []
            var row = [Self.dayFmt.string(from: day), painByDay[day].map(String.init) ?? ""]
            for t in types {
                let mins = workouts.filter { $0.type == t }.map(\.durationMinutes).reduce(0, +)
                row.append(mins > 0 ? "\(mins)" : "0")
            }
            let km: (WorkoutType) -> String = { t in
                let v = workouts.filter { $0.type == t }.compactMap(\.distanceKm).reduce(0, +)
                return v > 0 ? String(format: "%.2f", v) : "0"
            }
            row += [km(.run), km(.swim),
                    "\(workouts.map(\.durationMinutes).reduce(0, +))", "\(workouts.count)"]
            if let sleep = data?.sleep {
                row += [number(sleep.totalMinutes / 60, 2),
                        sleep.bedtime.map { Self.timeFmt.string(from: $0) } ?? "",
                        "\(sleep.score)"]
            } else {
                row += ["", "", ""]
            }
            row.append(userStore.energy(for: day).map(String.init) ?? "")
            row.append(userStore.ateHealthily(on: day).map { $0 ? "yes" : "no" } ?? "")
            row.append(number(data?.weight))
            row.append(number(data?.vo2Max))
            row.append(field(ThemeStore.shared.themes(on: day).first?.name ?? ""))
            lines.append(row.joined(separator: ","))
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
