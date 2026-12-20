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

/// A kind of training that several activities count towards. Display only: workouts keep
/// their own type.
enum ActivityGroup: String, CaseIterable, Identifiable, Codable {
    case cardio, strength, stretching, mind
    var id: String { rawValue }

    var name: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .cardio:     "heart.fill"
        case .strength:   "dumbbell.fill"
        case .stretching: "figure.flexibility"
        case .mind:       "brain.head.profile"
        }
    }

    var color: Color {
        switch self {
        case .cardio:     Color(hex: "#E8593A")
        case .strength:   Color(hex: "#7C4DCA")
        case .stretching: Color(hex: "#3F9A56")
        case .mind:       Color(hex: "#C2478A")
        }
    }

    /// Where an activity goes until it's moved in Settings.
    static func standard(for type: WorkoutType) -> ActivityGroup {
        switch type {
        case .run, .swim, .elliptical: .cardio
        case .gym:                     .strength
        case .yoga, .flexibility:      .stretching
        case .sit:                     .mind
        }
    }
}

/// A column in the Overview and quarterly tables: one activity, or a whole group.
struct ActivityColumn: Identifiable {
    let id: String
    let name: String
    let icon: String
    let color: Color
    let types: [WorkoutType]
    let group: ActivityGroup
    let isGroup: Bool

    /// A group with more than one activity can be opened into them.
    var canExpand: Bool { isGroup && types.count > 1 }

    init(type: WorkoutType, in group: ActivityGroup) {
        id = type.rawValue
        name = type.displayName.capitalized
        icon = type.icon
        color = type.color
        types = [type]
        self.group = group
        isGroup = false
    }

    init(group: ActivityGroup, types: [WorkoutType]) {
        id = "group-" + group.rawValue
        name = group.name
        icon = group.icon
        color = group.color
        self.types = types
        self.group = group
        isGroup = true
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
