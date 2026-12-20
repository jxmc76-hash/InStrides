import Foundation
import SwiftUI

@MainActor
final class UserStore: ObservableObject {
    @Published var selectedColumns: [WorkoutType] = WorkoutType.allCases
    @Published var energyByDate: [String: Int] = [:]
    /// Whether you ate healthily, by the day the eating happened (true = yes).
    @Published var healthyEatingByDate: [String: Bool] = [:]
    @Published var notesByDate: [String: String] = [:]
    /// Top weight per gym session. Kept alongside the per-exercise sets below, so the
    /// heaviest-weight chart and older app versions keep working.
    @Published var gymWeightByWorkoutID: [UUID: Double] = [:]
    /// Exercises logged per gym session.
    @Published var gymSetsByWorkoutID: [UUID: [GymSet]] = [:]
    @Published var effortByWorkoutID: [UUID: Int] = [:]
    @Published var reminderTime: Date = {
        var c = DateComponents(); c.hour = 7; c.minute = 0
        return Calendar.current.date(from: c) ?? Date()
    }()
    @Published var calendarEventsBySessionKey: [String: String] = [:]
    @Published var sessionReminderEnabled: Bool = true
    @Published var sessionReminderTime: Date = {
        var c = DateComponents(); c.hour = 7; c.minute = 30
        return Calendar.current.date(from: c) ?? Date()
    }()
    @Published var sessionLengthMinutes: Int = 60
    /// Sessions a week that count as fully consistent in the fitness score.
    @Published var weeklySessionTarget: Int = 5
    /// Time of day new plan sessions are given.
    @Published var defaultSessionTime: Date = {
        var c = DateComponents(); c.hour = 7; c.minute = 0
        return Calendar.current.date(from: c) ?? Date()
    }()
    /// Workout types that get the "anything to improve?" question.
    @Published var improvementPromptTypes: Set<WorkoutType> = Set(WorkoutType.allCases)

    /// Activities moved out of their standard group in Settings, as type: group.
    @Published private(set) var groupChoices: [String: String] = [:]

    func group(for type: WorkoutType) -> ActivityGroup {
        groupChoices[type.rawValue].flatMap(ActivityGroup.init(rawValue:)) ?? .standard(for: type)
    }

    func setGroup(_ group: ActivityGroup, for type: WorkoutType) {
        groupChoices[type.rawValue] = group.rawValue
        save()
    }

    /// Table columns for the activities switched on: one each, or one per group with any
    /// group in `expanded` opened into its activities.
    func columns(grouped: Bool, expanded: Set<ActivityGroup> = []) -> [ActivityColumn] {
        guard grouped else { return selectedColumns.map { ActivityColumn(type: $0, in: group(for: $0)) } }
        return ActivityGroup.allCases.flatMap { g -> [ActivityColumn] in
            let types = selectedColumns.filter { group(for: $0) == g }
            if types.isEmpty { return [] }
            if types.count > 1 && expanded.contains(g) { return types.map { ActivityColumn(type: $0, in: g) } }
            return [ActivityColumn(group: g, types: types)]
        }
    }

    /// `day` at the default session time.
    func sessionDate(on day: Date) -> Date {
        let c = Calendar.current.dateComponents([.hour, .minute], from: defaultSessionTime)
        return Calendar.current.date(bySettingHour: c.hour ?? 7, minute: c.minute ?? 0, second: 0, of: day) ?? day
    }

    private let columnsKey      = "selectedColumns"
    /// Energy scores out of 10.
    private let energyKey       = "energyByDate10"
    private let eatingKey       = "healthyEatingByDate"
    /// Old scores out of 5. Read only, to convert them; never written again.
    private let legacyEnergyKey = "energyByDate"
    private let notesKey        = "notesByDate"
    private let gymKey          = "gymWeights"
    private let gymSetsKey      = "gymSets"
    private let effortKey       = "effortByWorkout"
    private let reminderTimeKey = "reminderTime"
    private let calendarKey     = "calendarEventIDs"
    private let sessionReminderOnKey   = "sessionReminderEnabled"
    private let sessionReminderTimeKey = "sessionReminderTime"
    private let sessionLengthKey       = "sessionLengthMinutes"
    private let weeklyTargetKey        = "weeklySessionTarget"
    private let defaultSessionTimeKey  = "defaultSessionTime"
    private let improvementTypesKey    = "improvementPromptTypes"
    private let groupChoicesKey        = "activityGroups"
    private let knownTypesKey          = "knownWorkoutTypes"

    private let cloud = NSUbiquitousKeyValueStore.default

    init() {
        load()
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.mergeFromCloud() }
        }
        cloud.synchronize()
        mergeFromCloud()
    }

    /// Energy ratings, notes, gym weights and effort ratings are backed up to iCloud
    /// (key-value storage) and shared across devices. When the same entry differs, the
    /// iCloud value wins; entries only on this device are kept and uploaded.
    private func mergeFromCloud() {
        let defaults = UserDefaults.standard

        let energy = merged(energyKey, local: withLegacyEnergy(energyByDate))
        if energy != energyByDate {
            energyByDate = energy
            defaults.set(energy, forKey: energyKey)
        }

        let eating = merged(eatingKey, local: healthyEatingByDate)
        if eating != healthyEatingByDate {
            healthyEatingByDate = eating
            defaults.set(eating, forKey: eatingKey)
        }

        let groups = merged(groupChoicesKey, local: groupChoices)
        if groups != groupChoices {
            groupChoices = groups
            defaults.set(groups, forKey: groupChoicesKey)
        }

        let notes = merged(notesKey, local: notesByDate)
        if notes != notesByDate {
            notesByDate = notes
            defaults.set(notes, forKey: notesKey)
        }

        let gymLocal = Dictionary(uniqueKeysWithValues:
            gymWeightByWorkoutID.map { ($0.key.uuidString, $0.value) })
        let gym = merged(gymKey, local: gymLocal)
        if gym != gymLocal {
            gymWeightByWorkoutID = Dictionary(uniqueKeysWithValues:
                gym.compactMap { (k, v) in UUID(uuidString: k).map { ($0, v) } })
            defaults.set(gym, forKey: gymKey)
        }

        let setsLocal = Self.encodeSets(gymSetsByWorkoutID)
        let sets = merged(gymSetsKey, local: setsLocal)
        if sets != setsLocal {
            gymSetsByWorkoutID = Self.decodeSets(sets)
            defaults.set(sets, forKey: gymSetsKey)
        }

        let effortLocal = Dictionary(uniqueKeysWithValues:
            effortByWorkoutID.map { ($0.key.uuidString, $0.value) })
        let effort = merged(effortKey, local: effortLocal)
        if effort != effortLocal {
            effortByWorkoutID = Dictionary(uniqueKeysWithValues:
                effort.compactMap { (k, v) in UUID(uuidString: k).map { ($0, v) } })
            defaults.set(effort, forKey: effortKey)
        }
    }

    /// Brings in scores saved out of 5 by older versions, doubled. Only dates without a
    /// score out of 10 are filled, so this can run on every device, every launch, and a
    /// score is never doubled twice.
    private func withLegacyEnergy(_ current: [String: Int]) -> [String: Int] {
        let local = UserDefaults.standard.dictionary(forKey: legacyEnergyKey) as? [String: Int] ?? [:]
        let remote = cloud.dictionary(forKey: legacyEnergyKey) as? [String: Int] ?? [:]
        var result = current
        for (k, v) in local.merging(remote, uniquingKeysWith: { _, cloudValue in cloudValue })
        where result[k] == nil {
            result[k] = min(v * 2, 10)
        }
        return result
    }

    private func merged<V: Equatable>(_ key: String, local: [String: V]) -> [String: V] {
        let remote = cloud.dictionary(forKey: key) as? [String: V] ?? [:]
        var result = local
        for (k, v) in remote { result[k] = v }
        if result != remote {
            cloud.set(result, forKey: key)
            cloud.synchronize()
        }
        return result
    }

    func setEnergy(_ value: Int, for date: Date) {
        energyByDate[key(date)] = value
        save()
    }

    func setNote(_ note: String, for date: Date) {
        notesByDate[key(date)] = note
        save()
    }

    func setGymWeight(_ weight: Double, for workoutID: UUID) {
        gymWeightByWorkoutID[workoutID] = weight
        save()
    }

    /// Saves a session's exercises; its top weight becomes the heaviest of them.
    func setGymSets(_ sets: [GymSet], for workoutID: UUID) {
        let kept = sets.filter { !$0.exercise.trimmingCharacters(in: .whitespaces).isEmpty || $0.weight > 0 }
        gymSetsByWorkoutID[workoutID] = kept.isEmpty ? nil : kept
        if let top = kept.map(\.weight).max(), top > 0 {
            gymWeightByWorkoutID[workoutID] = top
        }
        save()
    }

    func gymSets(for workoutID: UUID) -> [GymSet] { gymSetsByWorkoutID[workoutID] ?? [] }

    /// Exercise names used before, most used first, for quick picking.
    var knownExercises: [String] {
        var counts: [String: (name: String, count: Int)] = [:]
        for set in gymSetsByWorkoutID.values.joined() {
            let name = set.exercise.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            counts[name.lowercased(), default: (name, 0)].count += 1
        }
        return counts.values.sorted { $0.count > $1.count }.map(\.name)
    }

    private static func encodeSets(_ sets: [UUID: [GymSet]]) -> [String: Data] {
        Dictionary(uniqueKeysWithValues: sets.compactMap { (k, v) in
            (try? JSONEncoder().encode(v)).map { (k.uuidString, $0) }
        })
    }

    private static func decodeSets(_ raw: [String: Data]) -> [UUID: [GymSet]] {
        Dictionary(uniqueKeysWithValues: raw.compactMap { (k, v) in
            guard let id = UUID(uuidString: k), let sets = try? JSONDecoder().decode([GymSet].self, from: v) else { return nil }
            return (id, sets)
        })
    }

    func energy(for date: Date) -> Int? { energyByDate[key(date)] }
    func ateHealthily(on date: Date) -> Bool? { healthyEatingByDate[key(date)] }

    /// Icons for healthy and less healthy days (SF Symbols).
    static let healthyIcon = "carrot.fill"
    static let unhealthyIcon = "birthday.cake.fill"

    func setAteHealthily(_ value: Bool?, on date: Date) {
        healthyEatingByDate[key(date)] = value
        save()
    }

    /// Healthy days in a row, counting back from yesterday (or today, once today is
    /// answered). Yesterday not answered yet doesn't break the streak.
    var healthyEatingStreak: Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: .now)
        if ateHealthily(on: day) == nil { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        if ateHealthily(on: day) == nil { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        var count = 0
        while ateHealthily(on: day) == true {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    /// Longest run of healthy days ever logged.
    var bestHealthyEatingStreak: Int {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let days = healthyEatingByDate.filter(\.value).keys.compactMap(f.date(from:)).sorted()
        var best = 0, run = 0
        var previous: Date? = nil
        for d in days {
            if let p = previous, Calendar.current.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1 }
            best = max(best, run)
            previous = d
        }
        return best
    }

    /// Healthy days out of the last 30 answered.
    var healthyDaysLast30: (healthy: Int, answered: Int) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let answers = (1...30).compactMap { cal.date(byAdding: .day, value: -$0, to: today) }.compactMap(ateHealthily(on:))
        return (answers.filter { $0 }.count, answers.count)
    }
    func note(for date: Date) -> String? { notesByDate[key(date)] }
    func gymWeight(for workoutID: UUID) -> Double? { gymWeightByWorkoutID[workoutID] }
    func effort(for workoutID: UUID) -> Int? { effortByWorkoutID[workoutID] }

    func setEffort(_ value: Int, for workoutID: UUID) {
        effortByWorkoutID[workoutID] = value
        save()
    }

    /// Saves settings changed directly through bindings (reminder times, session length).
    func persist() { save() }

    func setCalendarEventIDs(_ ids: [String: String]) {
        calendarEventsBySessionKey = ids
        save()
    }

    private func key(_ date: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private func save() {
        UserDefaults.standard.set(selectedColumns.map(\.rawValue), forKey: columnsKey)
        UserDefaults.standard.set(energyByDate, forKey: energyKey)
        cloud.set(energyByDate, forKey: energyKey)
        UserDefaults.standard.set(healthyEatingByDate, forKey: eatingKey)
        cloud.set(healthyEatingByDate, forKey: eatingKey)
        UserDefaults.standard.set(groupChoices, forKey: groupChoicesKey)
        cloud.set(groupChoices, forKey: groupChoicesKey)
        UserDefaults.standard.set(notesByDate, forKey: notesKey)
        cloud.set(notesByDate, forKey: notesKey)
        let gymEncoded = Dictionary(uniqueKeysWithValues:
            gymWeightByWorkoutID.map { (k, v) in (k.uuidString, v) })
        UserDefaults.standard.set(gymEncoded, forKey: gymKey)
        cloud.set(gymEncoded, forKey: gymKey)
        let setsEncoded = Self.encodeSets(gymSetsByWorkoutID)
        UserDefaults.standard.set(setsEncoded, forKey: gymSetsKey)
        cloud.set(setsEncoded, forKey: gymSetsKey)
        let effortEncoded = Dictionary(uniqueKeysWithValues:
            effortByWorkoutID.map { (k, v) in (k.uuidString, v) })
        UserDefaults.standard.set(effortEncoded, forKey: effortKey)
        cloud.set(effortEncoded, forKey: effortKey)
        cloud.synchronize()
        UserDefaults.standard.set(reminderTime.timeIntervalSinceReferenceDate, forKey: reminderTimeKey)
        UserDefaults.standard.set(calendarEventsBySessionKey, forKey: calendarKey)
        UserDefaults.standard.set(sessionReminderEnabled, forKey: sessionReminderOnKey)
        UserDefaults.standard.set(sessionReminderTime.timeIntervalSinceReferenceDate, forKey: sessionReminderTimeKey)
        UserDefaults.standard.set(sessionLengthMinutes, forKey: sessionLengthKey)
        UserDefaults.standard.set(weeklySessionTarget, forKey: weeklyTargetKey)
        UserDefaults.standard.set(defaultSessionTime.timeIntervalSinceReferenceDate, forKey: defaultSessionTimeKey)
        UserDefaults.standard.set(improvementPromptTypes.map(\.rawValue), forKey: improvementTypesKey)
    }

    /// Turns on workout types added to the app since the choices on this device were saved.
    /// Runs once per type, so one the user then switches off stays off.
    private func addNewWorkoutTypes() {
        let original = ["RUN", "YOGA", "GYM", "SWIM", "SIT", "FLEXIBILITY"]
        let known = UserDefaults.standard.stringArray(forKey: knownTypesKey) ?? original
        let new = WorkoutType.allCases.filter { !known.contains($0.rawValue) }
        guard !new.isEmpty else { return }
        selectedColumns += new.filter { !selectedColumns.contains($0) }
        improvementPromptTypes.formUnion(new)
        let defaults = UserDefaults.standard
        defaults.set(selectedColumns.map(\.rawValue), forKey: columnsKey)
        defaults.set(improvementPromptTypes.map(\.rawValue), forKey: improvementTypesKey)
        defaults.set(WorkoutType.allCases.map(\.rawValue), forKey: knownTypesKey)
    }

    /// Re-reads saved values, e.g. after an energy score was logged from a notification.
    func reloadFromDisk() { load() }

    private func load() {
        if let raw = UserDefaults.standard.stringArray(forKey: columnsKey) {
            selectedColumns = raw.compactMap(WorkoutType.init(rawValue:))
        }
        energyByDate = UserDefaults.standard.dictionary(forKey: energyKey) as? [String: Int] ?? [:]
        healthyEatingByDate = UserDefaults.standard.dictionary(forKey: eatingKey) as? [String: Bool] ?? [:]
        groupChoices = UserDefaults.standard.dictionary(forKey: groupChoicesKey) as? [String: String] ?? [:]
        notesByDate = UserDefaults.standard.dictionary(forKey: notesKey) as? [String: String] ?? [:]
        if let raw = UserDefaults.standard.dictionary(forKey: gymKey) as? [String: Double] {
            gymWeightByWorkoutID = Dictionary(uniqueKeysWithValues:
                raw.compactMap { (k, v) in UUID(uuidString: k).map { ($0, v) } })
        }
        if let raw = UserDefaults.standard.dictionary(forKey: gymSetsKey) as? [String: Data] {
            gymSetsByWorkoutID = Self.decodeSets(raw)
        }
        if let raw = UserDefaults.standard.dictionary(forKey: effortKey) as? [String: Int] {
            effortByWorkoutID = Dictionary(uniqueKeysWithValues:
                raw.compactMap { (k, v) in UUID(uuidString: k).map { ($0, v) } })
        }
        let interval = UserDefaults.standard.double(forKey: reminderTimeKey)
        if interval != 0 {
            reminderTime = Date(timeIntervalSinceReferenceDate: interval)
        }
        calendarEventsBySessionKey = UserDefaults.standard.dictionary(forKey: calendarKey) as? [String: String] ?? [:]
        if UserDefaults.standard.object(forKey: sessionReminderOnKey) != nil {
            sessionReminderEnabled = UserDefaults.standard.bool(forKey: sessionReminderOnKey)
        }
        let sessionInterval = UserDefaults.standard.double(forKey: sessionReminderTimeKey)
        if sessionInterval != 0 {
            sessionReminderTime = Date(timeIntervalSinceReferenceDate: sessionInterval)
        }
        let length = UserDefaults.standard.integer(forKey: sessionLengthKey)
        if length > 0 { sessionLengthMinutes = length }
        let target = UserDefaults.standard.integer(forKey: weeklyTargetKey)
        if target > 0 { weeklySessionTarget = target }
        let sessionTime = UserDefaults.standard.double(forKey: defaultSessionTimeKey)
        if sessionTime != 0 { defaultSessionTime = Date(timeIntervalSinceReferenceDate: sessionTime) }
        if let raw = UserDefaults.standard.stringArray(forKey: improvementTypesKey) {
            improvementPromptTypes = Set(raw.compactMap(WorkoutType.init(rawValue:)))
        }
        addNewWorkoutTypes()
    }
}

// MARK: - Gym exercises

/// One exercise in a gym session, e.g. squat 80 kg × 5.
struct GymSet: Codable, Identifiable, Equatable {
    var id = UUID()
    var exercise: String = ""
    var weight: Double = 0
    var reps: Int? = nil
}

// MARK: - Improvement to-dos

/// Something to improve, noted after a session or added by hand.
struct TodoItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var createdAt = Date()
    var updatedAt = Date()
    var isDone = false
    var doneAt: Date? = nil
    /// Kept (rather than removed) so a deletion syncs to other devices instead of coming back.
    var isDeleted = false
    /// The Apple Health workout it came from, if any.
    var workoutID: UUID? = nil
    var workoutType: String? = nil
    var workoutDate: Date? = nil
    var workoutSummary: String? = nil
}

/// Improvement to-dos and which workouts have already been asked about. Synced across
/// devices through iCloud key-value storage, like energy scores.
@MainActor
final class TodoStore: ObservableObject {
    @Published private(set) var items: [TodoItem] = []
    @Published private(set) var askedWorkoutIDs: Set<UUID> = []
    /// Workouts before this aren't asked about, so updating the app doesn't ask about old ones.
    private(set) var promptsSince: Date = Calendar.current.startOfDay(for: .now)

    private let itemsKey = "todoItems"
    private let askedKey = "improvementAskedWorkouts"
    private let sinceKey = "improvementPromptsSince"
    private let cloud = NSUbiquitousKeyValueStore.default
    private let defaults = UserDefaults.standard

    var openItems: [TodoItem] {
        items.filter { !$0.isDone && !$0.isDeleted }.sorted { $0.createdAt > $1.createdAt }
    }
    var doneItems: [TodoItem] {
        items.filter { $0.isDone && !$0.isDeleted }.sorted { ($0.doneAt ?? $0.updatedAt) > ($1.doneAt ?? $1.updatedAt) }
    }

    init() {
        items = Self.decode(defaults.data(forKey: itemsKey))
        askedWorkoutIDs = Set((defaults.stringArray(forKey: askedKey) ?? []).compactMap(UUID.init))
        if let t = defaults.object(forKey: sinceKey) as? Double {
            promptsSince = Date(timeIntervalSince1970: t)
        } else if let t = cloud.object(forKey: sinceKey) as? Double {
            promptsSince = Date(timeIntervalSince1970: t)
        }
        defaults.set(promptsSince.timeIntervalSince1970, forKey: sinceKey)
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.mergeFromCloud() }
        }
        mergeFromCloud()
    }

    // MARK: Changes

    func add(_ text: String, from workout: HealthWorkout? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var item = TodoItem(text: trimmed)
        if let workout {
            item.workoutID = workout.id
            item.workoutType = workout.type.rawValue
            item.workoutDate = workout.startDate
            item.workoutSummary = Self.summary(of: workout)
        }
        items.append(item)
        save()
    }

    func update(_ item: TodoItem) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.updatedAt = Date()
        items[i] = updated
        save()
    }

    func setDone(_ item: TodoItem, _ done: Bool) {
        var changed = item
        changed.isDone = done
        changed.doneAt = done ? Date() : nil
        update(changed)
    }

    func delete(_ item: TodoItem) {
        var changed = item
        changed.isDeleted = true
        update(changed)
    }

    func markAsked(_ workoutID: UUID) {
        askedWorkoutIDs.insert(workoutID)
        save()
    }

    static func summary(of workout: HealthWorkout) -> String {
        var parts = ["\(workout.durationMinutes) min"]
        if let km = workout.distanceKm, km > 0 { parts.append(String(format: "%.1f km", km)) }
        return parts.joined(separator: " · ")
    }

    // MARK: Sync

    private func save() {
        let data = try? JSONEncoder().encode(items)
        defaults.set(data, forKey: itemsKey)
        cloud.set(data, forKey: itemsKey)
        // Only recent answers matter; keep the list well inside iCloud's size limits.
        let asked = askedWorkoutIDs.map(\.uuidString).suffix(1000)
        defaults.set(Array(asked), forKey: askedKey)
        cloud.set(Array(asked), forKey: askedKey)
        cloud.set(promptsSince.timeIntervalSince1970, forKey: sinceKey)
        cloud.synchronize()
    }

    /// Combines this device's to-dos with iCloud's, keeping the most recently edited
    /// version of each.
    private func mergeFromCloud() {
        let remote = Self.decode(cloud.data(forKey: itemsKey))
        var byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for r in remote {
            if let local = byID[r.id], local.updatedAt >= r.updatedAt { continue }
            byID[r.id] = r
        }
        let merged = byID.values.sorted { $0.createdAt < $1.createdAt }
        let remoteAsked = Set((cloud.array(forKey: askedKey) as? [String] ?? []).compactMap(UUID.init))
        let mergedAsked = askedWorkoutIDs.union(remoteAsked)
        if let t = cloud.object(forKey: sinceKey) as? Double, Date(timeIntervalSince1970: t) < promptsSince {
            promptsSince = Date(timeIntervalSince1970: t)
        }

        let changed = merged != items || mergedAsked != askedWorkoutIDs
        items = merged
        askedWorkoutIDs = mergedAsked
        if changed || merged != remote || mergedAsked != remoteAsked { save() }
    }

    private static func decode(_ data: Data?) -> [TodoItem] {
        guard let data else { return [] }
        return (try? JSONDecoder().decode([TodoItem].self, from: data)) ?? []
    }
}

// MARK: - Themes

/// A name given to a stretch of days, e.g. "Marathon build" or "Knee rehab". Shown beside
/// each day in it.
struct TrainingTheme: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var emoji: String = ""
    var colorHex: String = TrainingTheme.palette[0]
    var start: Date
    /// Nil while it's ongoing.
    var end: Date? = nil
    var createdAt = Date()
    var updatedAt = Date()
    /// Kept (rather than removed) so a deletion syncs to other devices instead of coming back.
    var isDeleted = false

    static let palette = ["#0BB5AC", "#E8593A", "#E8A23A", "#7C4DCA", "#2BB5C8", "#E85A8C", "#5BAD6F", "#6B7A8F"]

    var color: Color { Color(hex: colorHex) }
    var label: String { emoji.isEmpty ? name : "\(emoji) \(name)" }

    /// The last day it covers: its end, or today while it's ongoing.
    var lastDay: Date {
        let cal = Calendar.current
        return cal.startOfDay(for: end ?? max(Date(), start))
    }

    func contains(_ date: Date) -> Bool {
        let cal = Calendar.current
        let d = cal.startOfDay(for: date)
        return d >= cal.startOfDay(for: start) && d <= lastDay
    }

    func overlaps(from: Date, to: Date) -> Bool {
        let cal = Calendar.current
        return cal.startOfDay(for: start) <= to && lastDay >= cal.startOfDay(for: from)
    }

    /// "3 Nov – 15 Dec", or "3 Nov – now".
    var dateRange: String {
        let f = Date.FormatStyle.dateTime.day().month(.abbreviated)
        let sameYear = Calendar.current.isDate(start, equalTo: lastDay, toGranularity: .year)
        let s = sameYear ? start.formatted(f) : start.formatted(f.year())
        guard let end else { return "\(s) – now" }
        if Calendar.current.isDate(start, inSameDayAs: end) { return s }
        return "\(s) – \(sameYear ? end.formatted(f) : end.formatted(f.year()))"
    }
}

/// Themes, synced across devices through iCloud key-value storage like the to-dos.
@MainActor
final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published private(set) var all: [TrainingTheme] = []

    private let key = "trainingThemes"
    private let cloud = NSUbiquitousKeyValueStore.default
    private let defaults = UserDefaults.standard

    /// Newest first, deleted ones left out.
    var themes: [TrainingTheme] {
        all.filter { !$0.isDeleted }.sorted { $0.start > $1.start }
    }

    /// The theme running today, if any.
    var current: TrainingTheme? { themes(on: .now).first }

    /// Other themes whose days overlap this one's. Only one theme may run at a time.
    func clashes(with theme: TrainingTheme) -> [TrainingTheme] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: theme.start)
        let last = theme.end.map { cal.startOfDay(for: $0) } ?? .distantFuture
        return themes.filter { other in
            guard other.id != theme.id else { return false }
            let oStart = cal.startOfDay(for: other.start)
            let oLast = other.end.map { cal.startOfDay(for: $0) } ?? .distantFuture
            return oStart <= last && oLast >= start
        }
    }

    func themes(on date: Date) -> [TrainingTheme] {
        themes.filter { $0.contains(date) }
    }

    func themes(from: Date, to: Date) -> [TrainingTheme] {
        themes.filter { $0.overlaps(from: from, to: to) }
    }

    private init() {
        all = Self.decode(defaults.data(forKey: key))
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.mergeFromCloud() }
        }
        mergeFromCloud()
    }

    func save(_ theme: TrainingTheme) {
        var t = theme
        t.name = t.name.trimmingCharacters(in: .whitespacesAndNewlines)
        t.updatedAt = Date()
        if let i = all.firstIndex(where: { $0.id == t.id }) { all[i] = t } else { all.append(t) }
        persist()
    }

    func delete(_ theme: TrainingTheme) {
        var t = theme
        t.isDeleted = true
        save(t)
    }

    func restore(_ theme: TrainingTheme) {
        var t = theme
        t.isDeleted = false
        save(t)
    }

    private func persist() {
        let data = try? JSONEncoder().encode(all)
        defaults.set(data, forKey: key)
        cloud.set(data, forKey: key)
        cloud.synchronize()
    }

    /// Keeps the most recently edited version of each theme from this device and iCloud.
    private func mergeFromCloud() {
        let remote = Self.decode(cloud.data(forKey: key))
        var byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for r in remote {
            if let local = byID[r.id], local.updatedAt >= r.updatedAt { continue }
            byID[r.id] = r
        }
        let merged = byID.values.sorted { $0.createdAt < $1.createdAt }
        let changed = merged != all
        all = merged
        if changed || merged != remote { persist() }
    }

    private static func decode(_ data: Data?) -> [TrainingTheme] {
        guard let data else { return [] }
        return (try? JSONDecoder().decode([TrainingTheme].self, from: data)) ?? []
    }
}
