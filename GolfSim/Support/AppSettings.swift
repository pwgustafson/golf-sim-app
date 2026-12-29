import Foundation

enum SettingsKey {
    static let targetSide = "targetSide"
    static let shutter = "shutter"
    static let club = "selectedClub"
}

/// Which side of the screen the target is on. A left-handed golfer filmed
/// face-on (phone in front of you, looking at your chest) hits toward the left.
enum TargetSide: String, CaseIterable, Identifiable {
    case left, right
    var id: String { rawValue }
    /// -1 = ball moves toward smaller x in the image, +1 = larger x.
    var direction: Int { self == .left ? -1 : 1 }
}

enum ShutterSetting: String, CaseIterable, Identifiable {
    case auto, s1000, s2000, s4000
    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Auto"
        case .s1000: return "1/1000 s"
        case .s2000: return "1/2000 s"
        case .s4000: return "1/4000 s"
        }
    }

    var seconds: Double? {
        switch self {
        case .auto: return nil
        case .s1000: return 1.0 / 1000
        case .s2000: return 1.0 / 2000
        case .s4000: return 1.0 / 4000
        }
    }
}
