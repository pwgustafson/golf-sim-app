import Foundation

/// Clubs the app knows about. Spin can't be measured by the camera, so each club
/// carries a typical backspin value that the flight model uses.
enum Club: String, CaseIterable, Identifiable, Codable {
    case driver, threeWood, hybrid
    case fiveIron, sixIron, sevenIron, eightIron, nineIron
    case pitchingWedge, gapWedge, sandWedge

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .driver: return "Driver"
        case .threeWood: return "3 wood"
        case .hybrid: return "Hybrid"
        case .fiveIron: return "5 iron"
        case .sixIron: return "6 iron"
        case .sevenIron: return "7 iron"
        case .eightIron: return "8 iron"
        case .nineIron: return "9 iron"
        case .pitchingWedge: return "Pitching wedge"
        case .gapWedge: return "Gap wedge"
        case .sandWedge: return "Sand wedge"
        }
    }

    /// Typical amateur backspin (rpm). Replace with your own numbers if you ever
    /// hit on a real launch monitor.
    var assumedSpinRPM: Double {
        switch self {
        case .driver: return 2900
        case .threeWood: return 3700
        case .hybrid: return 4400
        case .fiveIron: return 5200
        case .sixIron: return 6000
        case .sevenIron: return 6800
        case .eightIron: return 7600
        case .nineIron: return 8400
        case .pitchingWedge: return 9000
        case .gapWedge: return 9500
        case .sandWedge: return 10000
        }
    }
}
