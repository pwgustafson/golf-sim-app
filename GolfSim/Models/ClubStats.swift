import Foundation

/// Per-club averages for a session.
struct ClubStats: Identifiable {
    let club: Club
    let count: Int
    let avgBallSpeedMPH: Double
    let avgLaunchDeg: Double
    let avgCarryYards: Double
    let bestCarryYards: Double

    var id: String { club.rawValue }

    static func make(from shots: [Shot]) -> [ClubStats] {
        let groups = Dictionary(grouping: shots, by: { $0.club })
        return Club.allCases.compactMap { club in
            guard let list = groups[club], !list.isEmpty else { return nil }
            let n = Double(list.count)
            let speed = list.map { Units.mph($0.ballSpeedMPS) }.reduce(0, +) / n
            let launch = list.map { $0.launchAngleDeg }.reduce(0, +) / n
            let carries = list.map { Units.yards($0.carryMeters) }
            return ClubStats(club: club,
                             count: list.count,
                             avgBallSpeedMPH: speed,
                             avgLaunchDeg: launch,
                             avgCarryYards: carries.reduce(0, +) / n,
                             bestCarryYards: carries.max() ?? 0)
        }
    }
}
