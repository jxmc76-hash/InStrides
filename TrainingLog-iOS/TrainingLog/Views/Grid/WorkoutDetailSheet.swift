import SwiftUI
import SwiftData

struct WorkoutDetailSheet: View {
    let workouts: [HealthWorkout]
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var allPlans: [TrainingPlan]
    private var plans: [TrainingPlan] { allPlans.filter { !$0.isArchived }.sorted { $0.startDate < $1.startDate } }
    @State private var gymWeightInput: String = ""
    @State private var editingWorkout: HealthWorkout?
    @State private var linkingWorkout: HealthWorkout?

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter(); f.timeStyle = .short; return f
    }()

    var body: some View {
        NavigationStack {
            List {
                ForEach(workouts) { workout in
                    Section {
                        detailRows(for: workout)
                    } header: {
                        HStack {
                            Circle().fill(workout.type.color).frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(workout.type.displayName)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(workout.type.color)
                                if let src = workout.sourceName {
                                    Text(src)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .textCase(nil)
                                }
                            }
                            Spacer()
                            Text(Self.timeFmt.string(from: workout.startDate))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(Set(workouts.map(\.type)).count > 1 ? "Workouts" : workouts.first?.type.displayName ?? "Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $editingWorkout) { workout in
                GymWeightEntrySheet(workout: workout)
            }
            .sheet(item: $linkingWorkout) { workout in
                LinkToPlanSheet(workout: workout, plans: plans)
            }
        }
    }

    @ViewBuilder
    private func detailRows(for workout: HealthWorkout) -> some View {
        switch workout.type {
        case .run:
            row("Duration", value: "\(workout.durationMinutes) min")
            if let km = workout.distanceKm {
                row("Distance", value: String(format: "%.2f km", km))
            }
            if let pace = workout.avgPacePerKm {
                row("Avg Pace", value: pace)
            }

        case .swim:
            if let km = workout.distanceKm {
                row("Distance", value: String(format: "%.0f m", km * 1000))
            }
            if let pace = workout.avgPacePerKm {
                row("Avg Pace", value: pace)
            }

        case .gym:
            row("Duration", value: "\(workout.durationMinutes) min")
            let sets = userStore.gymSets(for: workout.id)
            if sets.isEmpty, let w = userStore.gymWeight(for: workout.id) {
                row("Weight Used", value: Self.kg(w))
            }
            ForEach(sets) { set in
                row(set.exercise.isEmpty ? "Exercise" : set.exercise,
                    value: Self.kg(set.weight) + (set.reps.map { " × \($0)" } ?? ""))
            }
            Button(sets.isEmpty ? "Log exercises" : "Edit exercises") {
                editingWorkout = workout
            }
            .font(.subheadline)

        case .yoga:
            row("Duration", value: "\(workout.durationMinutes) min")

        case .sit:
            row("Duration", value: "\(workout.durationMinutes) min")
            depthRow(for: workout)

        case .flexibility:
            row("Duration", value: "\(workout.durationMinutes) min")

        case .elliptical:
            row("Duration", value: "\(workout.durationMinutes) min")
            if let km = workout.distanceKm, km > 0 {
                row("Distance", value: String(format: "%.2f km", km))
            }
        }

        if !plans.isEmpty {
            let linked = plans.flatMap(\.sessions).first { $0.linkedWorkoutID == workout.id }
            if let linked {
                row("Plan Session", value: "\(linked.type) — \(linked.target)")
            } else {
                Button("Link to Plan Session") {
                    linkingWorkout = workout
                }
                .font(.subheadline)
            }
        }
    }

    @ViewBuilder
    private func depthRow(for workout: HealthWorkout) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Depth")
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(1...10, id: \.self) { i in
                    let selected = (userStore.effort(for: workout.id) ?? 0) >= i
                    Button {
                        userStore.setEffort(i, for: workout.id)
                    } label: {
                        Text("\(i)")
                            .font(.caption.bold())
                            .frame(width: 28, height: 28)
                            .background(selected ? workout.type.color : Color.secondary.opacity(0.15),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .foregroundStyle(selected ? .white : .secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 4)
    }

    static func kg(_ w: Double) -> String {
        w.rounded() == w ? "\(Int(w)) kg" : String(format: "%.1f kg", w)
    }

    private func row(_ label: String, value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.medium)
        }
    }
}

/// The exercise rows (name, weight, reps) used both when editing a gym session and in the
/// after-workout sheet. Place inside a Form.
struct GymSetsEditor: View {
    @Binding var sets: [GymSet]
    @EnvironmentObject var userStore: UserStore

    var body: some View {
        ForEach($sets) { $set in
            Section {
                TextField("Exercise, e.g. Squat", text: $set.exercise)
                HStack {
                    Text("Weight (kg)")
                    Spacer()
                    TextField("0", value: $set.weight, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                HStack {
                    Text("Reps")
                    Spacer()
                    TextField("optional", value: $set.reps, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                if !userStore.knownExercises.isEmpty && set.exercise.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(userStore.knownExercises.prefix(8), id: \.self) { name in
                                Button(name) { set.exercise = name }
                                    .font(.caption)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
        .onDelete { sets.remove(atOffsets: $0) }

        Section {
            Button {
                sets.append(GymSet())
            } label: {
                Label("Add exercise", systemImage: "plus.circle")
            }
        }
    }
}

/// Log the exercises from a gym session: name, weight and (optionally) reps for each.
struct GymWeightEntrySheet: View {
    let workout: HealthWorkout
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss
    @State private var sets: [GymSet] = []

    private var canSave: Bool { sets.contains { $0.weight > 0 } }

    var body: some View {
        NavigationStack {
            Form {
                GymSetsEditor(sets: $sets)
                Section {} footer: {
                    Text("Your heaviest weight here feeds the gym chart on Trends, where you can also follow each exercise.")
                }
            }
            .navigationTitle("Log Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        userStore.setGymSets(sets, for: workout.id)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                sets = userStore.gymSets(for: workout.id)
                if sets.isEmpty {
                    // An older single top weight becomes the first row.
                    sets = [GymSet(weight: userStore.gymWeight(for: workout.id) ?? 0)]
                }
            }
        }
    }
}
