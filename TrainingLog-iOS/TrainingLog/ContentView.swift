import SwiftUI
import SwiftData
import UIKit

/// A finished workout waiting for its after-workout questions.
struct WorkoutPrompt: Identifiable {
    let workout: HealthWorkout
    let askGym: Bool
    let askDepth: Bool
    let askImprove: Bool
    var id: UUID { workout.id }
}

struct ContentView: View {
    @State private var healthKit = HealthKitManager()
    @State private var undoCenter = UndoCenter()
    @StateObject private var userStore = UserStore()
    @StateObject private var todoStore = TodoStore()
    /// Prompts already shown since the app opened, so a dismissed one isn't shown again straight away.
    @State private var shownPrompts: Set<UUID> = []
    @State private var workoutPrompt: WorkoutPrompt? = nil
    @State private var showEnergyPicker = false
    @AppStorage(AppAccent.storageKey) private var accent: AppAccent = .teal
    /// Bumped when the app colour changes, so every screen redraws in it.
    @State private var accentRedraw = 0
    @Environment(\.scenePhase) private var scenePhase
    // No sort: on @Query — it's broken on iOS 26; the code below sorts where needed.
    @Query private var allSessions: [PlanSession]
    @Query private var snapshots: [HealthDaySnapshot]
    @Environment(\.modelContext) private var context

    private static let snapshotDays = 84   // 12 weeks

    private var healthSyncSignature: String {
        let updated = snapshots.map { $0.updatedAt.timeIntervalSince1970 }.reduce(0, +)
        return "\(String(describing: healthKit.hasLocalHealthData))-\(healthKit.lastFetch?.timeIntervalSince1970 ?? 0)-\(snapshots.count)-\(updated)"
    }

    /// iPhone: save the last 12 weeks of Health data to iCloud.
    /// Devices without Health data: show that saved copy instead.
    private func syncHealthSnapshots() {
        guard let hasLocalData = healthKit.hasLocalHealthData else { return }
        if hasLocalData {
            if UIDevice.current.userInterfaceIdiom == .phone { writeSnapshots() }
        } else {
            applySnapshots()
        }
    }

    private func writeSnapshots() {
        let cal = Calendar.current
        let windowStart = cal.date(byAdding: .day, value: -Self.snapshotDays, to: cal.startOfDay(for: Date())) ?? Date()
        let encoder = JSONEncoder()
        let existing = Dictionary(grouping: snapshots, by: \.dayKey)
        var keep = Set<String>()
        var changed = false

        for day in healthKit.dailyData where day.date >= windowStart {
            let hasData = !day.workouts.isEmpty || day.sleep != nil || day.weight != nil || day.vo2Max != nil
            guard hasData else { continue }
            let key = HealthDaySnapshot.key(for: day.date)
            keep.insert(key)

            let workoutsData: Data? = day.workouts.isEmpty
                ? nil
                : (try? encoder.encode(day.workouts.sorted { $0.startDate < $1.startDate }))

            if let found = existing[key]?.first {
                for duplicate in (existing[key] ?? []).dropFirst() {
                    context.delete(duplicate)
                    changed = true
                }
                if found.update(from: day, workoutsData: workoutsData) { changed = true }
            } else {
                let snapshot = HealthDaySnapshot(dayKey: key, date: day.date)
                snapshot.update(from: day, workoutsData: workoutsData)
                context.insert(snapshot)
                changed = true
            }
        }

        // Remove days that are outside the 12 weeks or no longer have data.
        for snapshot in snapshots where !keep.contains(snapshot.dayKey) {
            context.delete(snapshot)
            changed = true
        }
        if changed { try? context.save() }
    }

    private func applySnapshots() {
        guard !snapshots.isEmpty else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let byDay = Dictionary(
            snapshots.map { (cal.startOfDay(for: $0.date), $0.toDaily()) },
            uniquingKeysWith: { first, _ in first })

        var days: [DailyHealthData] = []
        for offset in 0...Self.snapshotDays {
            guard let date = cal.date(byAdding: .day, value: -offset, to: today) else { continue }
            days.append(byDay[date] ?? DailyHealthData(date: date, workouts: [], sleep: nil, weight: nil, vo2Max: nil))
        }
        healthKit.dailyData = days
    }

    private var todaysEnergy: Int? { userStore.energy(for: Calendar.current.startOfDay(for: .now)) }

    private var energyReminderSignature: String {
        "\(userStore.reminderTime.timeIntervalSince1970)-\(todaysEnergy != nil)-\(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)"
    }

    private var reminderItems: [SessionReminderItem] {
        allSessions
            .sorted { $0.date < $1.date }
            .filter { $0.plan != nil && $0.plan?.isArchived == false && !$0.isComplete && !$0.isSkipped }
            .map { SessionReminderItem(date: $0.date, type: $0.type, target: $0.target) }
    }

    private var reminderSignature: String {
        let sessions = reminderItems
            .map { "\($0.date.timeIntervalSince1970)\($0.type)\($0.target)" }
            .joined(separator: "|")
        return "\(userStore.sessionReminderEnabled)-\(userStore.sessionReminderTime.timeIntervalSince1970)-\(sessions)"
    }

    var body: some View {
        TabView {
            Tab("Overview", systemImage: "grid") {
                GridView()
                    .environment(healthKit)
                    .environmentObject(userStore)
                    .environmentObject(todoStore)
            }
            Tab("Log", systemImage: "list.bullet") {
                LogView()
                    .environment(healthKit)
                    .environmentObject(userStore)
                    .environmentObject(todoStore)
            }
            .badge(todoStore.openItems.count)
            Tab("Plan", systemImage: "calendar") {
                PlanView()
                    .environment(healthKit)
                    .environmentObject(userStore)
                    .environmentObject(todoStore)
            }
            Tab("Injuries", systemImage: "bandage") {
                InjuriesView()
            }
            Tab("Trends", systemImage: "chart.line.uptrend.xyaxis") {
                TrendsView()
                    .environment(healthKit)
                    .environmentObject(userStore)
            }
        }
        .id(accentRedraw)
        .tint(accent.color)
        .environment(healthKit)
        .environmentObject(userStore)
        .task {
            await healthKit.requestAuthorization()
            checkForWorkoutPrompts()
        }
        .task(id: energyReminderSignature) {
            await scheduleEnergyReminder(time: userStore.reminderTime, loggedToday: todaysEnergy != nil)
        }
        .task(id: healthSyncSignature) {
            syncHealthSnapshots()
        }
        .task(id: reminderSignature) {
            await scheduleSessionReminders(
                items: reminderItems,
                enabled: userStore.sessionReminderEnabled,
                time: userStore.sessionReminderTime)
        }
        .onChange(of: healthKit.dailyData.count) { _, _ in
            checkForWorkoutPrompts()
        }
        .onChange(of: healthKit.lastFetch) { _, _ in
            checkForWorkoutPrompts()
        }
        .onChange(of: workoutPrompt?.id) { _, newValue in
            // One question at a time: when one closes, see if another is waiting.
            if newValue == nil {
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    checkForWorkoutPrompts()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await healthKit.refresh() }
            } else if context.hasChanges {
                // Safety net: anything not yet saved gets saved (and sent to iCloud) on leaving the app.
                try? context.save()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .appAccentChanged)) { _ in
            accentRedraw += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .openEnergyPicker)) { _ in
            showEnergyPicker = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .energyLoggedExternally)) { _ in
            userStore.reloadFromDisk()
        }
        .environment(undoCenter)
        .overlay(alignment: .bottom) {
            UndoBar(center: undoCenter)
                .padding(.bottom, 96)
        }
        .sheet(isPresented: $showEnergyPicker) {
            EnergyPickerSheet(date: Calendar.current.startOfDay(for: .now))
                .environmentObject(userStore)
                .environment(healthKit)
        }
        .sheet(item: $workoutPrompt) { prompt in
            PostWorkoutSheet(workout: prompt.workout, askGym: prompt.askGym,
                             askDepth: prompt.askDepth, askImprove: prompt.askImprove)
                .environmentObject(todoStore)
                .environmentObject(userStore)
        }
    }

    private func checkForWorkoutPrompts() {
        guard workoutPrompt == nil else { return }
        if let next = nextWorkoutPrompt() {
            shownPrompts.insert(next.id)
            workoutPrompt = next
        }
    }

    /// The oldest recent workout that still has questions to answer: gym exercises, SIT
    /// depth, or anything to improve. Each workout is asked about once, in one sheet.
    private func nextWorkoutPrompt() -> WorkoutPrompt? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let recent = max(todoStore.promptsSince, cal.date(byAdding: .day, value: -3, to: today) ?? today)
        return healthKit.dailyData
            .flatMap(\.workouts)
            .filter { $0.startDate >= recent && !todoStore.askedWorkoutIDs.contains($0.id) && !shownPrompts.contains($0.id) }
            .sorted { $0.startDate < $1.startDate }
            .lazy
            .map { w in
                WorkoutPrompt(workout: w,
                              askGym: w.type == .gym && userStore.gymWeight(for: w.id) == nil,
                              askDepth: w.type == .sit && userStore.effort(for: w.id) == nil,
                              askImprove: userStore.improvementPromptTypes.contains(w.type))
            }
            .first { $0.askGym || $0.askDepth || $0.askImprove }
    }
}

// MARK: - Undo

/// Shows a short "Deleted · Undo" bar after a delete or archive.
@Observable
@MainActor
final class UndoCenter {
    private(set) var message: String? = nil
    private var undoAction: (() -> Void)? = nil
    private var token = UUID()

    func show(_ message: String, undo: @escaping () -> Void) {
        let current = UUID()
        token = current
        withAnimation { self.message = message }
        undoAction = undo
        Task {
            try? await Task.sleep(for: .seconds(5))
            if token == current { dismiss() }
        }
    }

    func undo() {
        undoAction?()
        dismiss()
    }

    func dismiss() {
        withAnimation { message = nil }
        undoAction = nil
    }
}

struct UndoBar: View {
    let center: UndoCenter

    var body: some View {
        if let message = center.message {
            HStack(spacing: 16) {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Undo") { center.undo() }
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.appTeal)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.85), in: Capsule())
            .padding(.horizontal, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .sensoryFeedback(.warning, trigger: message)
        }
    }
}
