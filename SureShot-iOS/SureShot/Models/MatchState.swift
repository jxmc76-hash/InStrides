import Foundation

final class MatchState {
    var homeScore = 0
    var awayScore = 0
    var timeElapsed: Double = 0
    static let matchDuration: Double = 180.0

    enum Phase: Equatable {
        case kickOff(team: Int)
        case inPlay
        case goalScored(team: Int)
        case fullTime
    }

    var phase: Phase = .kickOff(team: 0)

    var isLive: Bool {
        if case .inPlay = phase { return true }
        return false
    }

    var timeString: String {
        let total = Int(timeElapsed)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    func goal(byTeam team: Int) {
        if team == 0 { homeScore += 1 } else { awayScore += 1 }
        phase = .goalScored(team: team)
    }

    func startKickOff(team: Int) {
        phase = .kickOff(team: team)
    }

    func startPlay() {
        phase = .inPlay
    }

    func endMatch() {
        phase = .fullTime
    }
}
