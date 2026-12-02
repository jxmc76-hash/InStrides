import SwiftUI
import UIKit

struct DepthPromptSheet: View {
    let workout: HealthWorkout
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss

    private let haptic = UIImpactFeedbackGenerator(style: .light)

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                VStack(spacing: 8) {
                    Text("How was your SIT session?")
                        .font(.title2.bold())
                    Text("Rate the depth of today's \(workout.durationMinutes)-minute session")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                HStack(spacing: 8) {
                    ForEach(1...10, id: \.self) { i in
                        let selected = (userStore.effort(for: workout.id) ?? 0) >= i
                        Button {
                            haptic.impactOccurred()
                            userStore.setEffort(i, for: workout.id)
                        } label: {
                            Text("\(i)")
                                .font(.body.bold())
                                .frame(width: 32, height: 32)
                                .background(selected ? WorkoutType.sit.color : Color.secondary.opacity(0.15),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(selected ? .white : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 24)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - After-workout sheet

/// One sheet after each new workout: gym exercises (gym), depth (SIT) and anything to
/// improve next time, showing only the parts that apply.
struct PostWorkoutSheet: View {
    let workout: HealthWorkout
    let askGym: Bool
    let askDepth: Bool
    let askImprove: Bool
    @EnvironmentObject var todoStore: TodoStore
    @EnvironmentObject var userStore: UserStore
    @Environment(\.dismiss) private var dismiss
    @State private var sets: [GymSet] = [GymSet()]
    @State private var depth: Int? = nil
    @State private var text = ""

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM, h:mm a"; return f
    }()

    private var lines: [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private var hasAnything: Bool {
        !lines.isEmpty || depth != nil || sets.contains { $0.weight > 0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: workout.type.icon)
                            .font(.title2)
                            .foregroundStyle(workout.type.color)
                            .frame(width: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(workout.type.displayName.capitalized)
                                .font(.headline)
                            Text("\(Self.dateFmt.string(from: workout.startDate)) · \(TodoStore.summary(of: workout))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if askDepth {
                    Section("How deep was the session?") {
                        HStack(spacing: 6) {
                            ForEach(1...10, id: \.self) { i in
                                let on = (depth ?? 0) >= i
                                Button { depth = i } label: {
                                    Text("\(i)")
                                        .font(.caption.bold())
                                        .frame(maxWidth: .infinity, minHeight: 30)
                                        .background(on ? workout.type.color : Color.secondary.opacity(0.15),
                                                    in: RoundedRectangle(cornerRadius: 6))
                                        .foregroundStyle(on ? .white : .secondary)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .sensoryFeedback(.selection, trigger: depth)
                    }
                }

                if askGym {
                    Section {} header: { Text("Exercises") }
                    GymSetsEditor(sets: $sets)
                }

                if askImprove {
                    Section {
                        TextField("e.g. Start slower, take a gel at 45 min", text: $text, axis: .vertical)
                            .lineLimit(3...8)
                    } header: {
                        Text("Anything to improve next time?")
                    } footer: {
                        Text("One improvement per line. Each becomes a to-do in Log.")
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle("Nice work")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") {
                        todoStore.markAsked(workout.id)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!hasAnything)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        if askGym, sets.contains(where: { $0.weight > 0 }) {
            userStore.setGymSets(sets, for: workout.id)
        }
        if askDepth, let depth {
            userStore.setEffort(depth, for: workout.id)
        }
        for line in lines { todoStore.add(line, from: workout) }
        todoStore.markAsked(workout.id)
        dismiss()
    }
}
