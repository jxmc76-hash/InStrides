import SwiftUI
import FoundationModels

/// Weekly coaching tips from Apple Intelligence, kept on the device so they're only
/// rewritten once a week (or when asked).
@Observable
@MainActor
final class InsightViewModel {
    var text: String = UserDefaults.standard.string(forKey: InsightViewModel.textKey) ?? ""
    var generatedAt: Date? = UserDefaults.standard.object(forKey: InsightViewModel.dateKey) as? Date
    var isLoading = false
    var error: String? = nil

    private static let textKey = "coachInsightText"
    private static let dateKey = "coachInsightDate"

    var isStale: Bool {
        guard let generatedAt, !text.isEmpty else { return true }
        return Date().timeIntervalSince(generatedAt) > 7 * 24 * 3600
    }

    /// Keeps just the bullet points, in case the model adds an introduction or sign-off.
    static func tips(from reply: String) -> String {
        let lines = reply.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        let bullets = lines.filter { $0.hasPrefix("•") || $0.hasPrefix("-") || $0.hasPrefix("*") }
            .map { "• " + $0.drop(while: { "•-* ".contains($0) }) }
        return bullets.isEmpty ? reply.trimmingCharacters(in: .whitespacesAndNewlines)
                               : bullets.prefix(3).joined(separator: "\n")
    }

    func refresh(summary: String) async {
        guard !isLoading else { return }
        switch SystemLanguageModel.default.availability {
        case .available: break
        case .unavailable(.appleIntelligenceNotEnabled):
            error = "Turn on Apple Intelligence in Settings to get coaching tips."
            return
        case .unavailable(.modelNotReady):
            error = "Apple Intelligence is still getting ready. Try again later."
            return
        default:
            error = "Coaching tips need Apple Intelligence, which isn't available on this device."
            return
        }

        isLoading = true
        error = nil
        defer { isLoading = false }

        do {
            let session = LanguageModelSession(instructions: """
                You are a practical running and fitness coach. Write in British English, speaking to \
                the athlete as "you". Reply with exactly 3 tips, each on its own line starting with "• ", \
                and nothing else: no greeting, introduction or sign-off. Each tip is one sentence of at \
                most 20 words. Only use the numbers given; never invent targets, paces or distances, and \
                never suggest more sessions than the athlete's weekly target. No medical advice.
                """)
            let response = try await session.respond(to: """
                Here is the athlete's training summary. Give 3 tips for the coming week.

                \(summary)
                """)
            text = Self.tips(from: response.content)
            generatedAt = Date()
            UserDefaults.standard.set(text, forKey: Self.textKey)
            UserDefaults.standard.set(generatedAt, forKey: Self.dateKey)
        } catch {
            self.error = "Couldn't write coaching tips just now. Tap ↻ to try again."
        }
    }
}

struct InsightCard: View {
    let summary: String
    @State private var vm = InsightViewModel()

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Coach's Tips", systemImage: "sparkles")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Spacer()
                Text("On-device")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.2), in: Capsule())
                    .foregroundStyle(.white)
                Button {
                    Task { await vm.refresh(summary: summary) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
                .disabled(vm.isLoading)
            }

            if vm.isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(.white)
                    Text("Analysing your training…")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }
            } else if let err = vm.error {
                Text(err)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            } else if vm.text.isEmpty {
                Text("Tap ↻ to generate insights from your recent training data.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                Text(vm.text)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineSpacing(4)
                if let at = vm.generatedAt {
                    Text("Written \(Self.dateFmt.string(from: at)) · refreshes weekly")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .task(id: summary.isEmpty) {
            if !summary.isEmpty && vm.isStale { await vm.refresh(summary: summary) }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color.appTeal, Color(hex: "#076E69")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }
}
