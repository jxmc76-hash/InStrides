import SwiftUI
import SwiftData

struct EnergyPickerSheet: View {
    let date: Date
    @EnvironmentObject var userStore: UserStore
    @Environment(HealthKitManager.self) private var hk
    @Query private var injuries: [Injury]
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Int = 6
    /// After saving today's score, show today's readiness before closing.
    @State private var readiness: ComposedScore? = nil

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateStyle = .medium; return f
    }()

    var body: some View {
        NavigationStack {
            Group {
                if let readiness {
                    readinessResult(readiness)
                } else {
                    picker
                }
            }
            .navigationTitle("Energy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if readiness == nil {
                        Button("Save") {
                            userStore.setEnergy(selected, for: date)
                            if Calendar.current.isDateInToday(date) {
                                withAnimation {
                                    readiness = TrainingScores.readiness(
                                        days: hk.dailyData, energy: { userStore.energy(for: $0) }, injuries: injuries)
                                }
                            } else {
                                dismiss()
                            }
                        }
                    } else {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .onAppear {
                selected = userStore.energy(for: date) ?? 6
            }
        }
    }

    private var picker: some View {
        VStack(spacing: 40) {
            Text("How's your energy today?")
                .font(.title2.bold())
                .multilineTextAlignment(.center)

            Text(Self.dateFmt.string(from: date))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(spacing: 20) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5),
                          spacing: 16) {
                    ForEach(1...10, id: \.self) { i in
                        Button {
                            selected = i
                        } label: {
                            Circle()
                                .fill(i <= selected ? Color.appTeal : Color.secondary.opacity(0.25))
                                .frame(width: 48, height: 48)
                                .overlay(
                                    Text("\(i)")
                                        .font(.headline)
                                        .foregroundStyle(i <= selected ? .white : .secondary)
                                )
                                .scaleEffect(selected == i ? 1.15 : 1.0)
                                .animation(.spring(response: 0.2), value: selected)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 360)
                .sensoryFeedback(.selection, trigger: selected)

                Text(label(for: selected))
                    .font(.headline)
                    .foregroundStyle(Color.appTeal)
            }

            Spacer()
        }
        .padding(32)
    }

    /// Today's readiness, shown once the energy score is saved.
    private func readinessResult(_ score: ComposedScore) -> some View {
        let color = ScoreCards.readinessColor(score.total)
        return VStack(spacing: 20) {
            Text("Readiness today")
                .font(.title2.bold())
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: Double(score.total ?? 0) / 100)
                    .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(score.total.map(String.init) ?? "–")
                    .font(.system(size: 44, weight: .bold))
                    .monospacedDigit()
            }
            .frame(width: 130, height: 130)
            Text(ScoreCards.readinessVerdict(score.total))
                .font(.headline)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(score.parts) { part in
                    HStack {
                        Text(part.name).font(.subheadline.bold())
                        Spacer()
                        Text(part.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
            Spacer()
        }
        .padding(24)
        .transition(.opacity)
    }

    private func label(for i: Int) -> String {
        switch i {
        case ...2: "Drained"
        case 3...4: "Low"
        case 5...6: "Okay"
        case 7...8: "Good"
        default: "Great"
        }
    }
}
