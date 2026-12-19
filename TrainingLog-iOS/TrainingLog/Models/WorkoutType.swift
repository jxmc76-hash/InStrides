import SwiftUI
import HealthKit

enum WorkoutType: String, CaseIterable, Identifiable, Codable {
    case run = "RUN"
    case yoga = "YOGA"
    case gym = "GYM"
    case swim = "SWIM"
    case sit = "SIT"
    case flexibility = "FLEXIBILITY"
    case elliptical = "ELLIPTICAL"

    var id: String { rawValue }

    var displayName: String {
        self == .flexibility ? "FLEX" : rawValue
    }

    var icon: String {
        switch self {
        case .run:         "figure.run"
        case .yoga:        "figure.yoga"
        case .gym:         "dumbbell"
        case .swim:        "figure.pool.swim"
        case .sit:         "brain.head.profile"
        case .flexibility: "figure.flexibility"
        case .elliptical:  "figure.elliptical"
        }
    }

    var color: Color {
        switch self {
        case .run:  Color(hex: "#E8593A")
        case .yoga: Color(hex: "#E8A23A")
        case .gym:  Color(hex: "#7C4DCA")
        case .swim: Color(hex: "#2BB5C8")
        case .sit:          Color(hex: "#E85A5A")
        case .flexibility:  Color(hex: "#5BAD6F")
        case .elliptical:   Color(hex: "#3D7BE0")
        }
    }

    var hkWorkoutActivityType: HKWorkoutActivityType {
        switch self {
        case .run:  .running
        case .yoga: .yoga
        case .gym:  .traditionalStrengthTraining
        case .swim: .swimming
        case .sit:          .mindAndBody
        case .flexibility:  .flexibility
        case .elliptical:   .elliptical
        }
    }

    static func from(hkType: HKWorkoutActivityType) -> WorkoutType? {
        // Map both traditional and functional strength training to gym
        if hkType == .functionalStrengthTraining { return .gym }
        return WorkoutType.allCases.first { $0.hkWorkoutActivityType == hkType }
    }
}

/// The app's main colour, picked in Settings. Stored per device.
enum AppAccent: String, CaseIterable, Identifiable {
    case teal, blue, indigo, purple, pink, red, orange, green, graphite
    var id: String { rawValue }

    static let storageKey = "appAccent"
    static var current: AppAccent {
        AppAccent(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .teal
    }

    var name: String { rawValue.capitalized }

    /// Main shade, then a darker one for gradients.
    private var hexes: (String, String) {
        switch self {
        case .teal:     ("#0BB5AC", "#077A74")
        case .blue:     ("#2F7DE1", "#1D57A3")
        case .indigo:   ("#5856D6", "#3A38A0")
        case .purple:   ("#8E4EC6", "#63328F")
        case .pink:     ("#E0457B", "#A82E58")
        case .red:      ("#E5484D", "#A8303A")
        case .orange:   ("#EE7A1A", "#B0560F")
        case .green:    ("#30A46C", "#1F7049")
        case .graphite: ("#5B6573", "#3A414B")
        }
    }
    var color: Color { Color(hex: hexes.0) }
    var dark: Color { Color(hex: hexes.1) }
}

extension ShapeStyle where Self == Color {
    static var appTeal: Color { AppAccent.current.color }
}

extension Color {
    /// The app's main colour (teal unless changed in Settings).
    static var appTeal: Color { AppAccent.current.color }
    static var appTealDark: Color { AppAccent.current.dark }

    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
