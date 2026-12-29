import Foundation
import SwiftData

/// One measured swing. Stored in SI units (meters, m/s); the UI converts.
@Model
final class Shot {
    var timestamp: Date
    var clubRaw: String
    var ballSpeedMPS: Double
    var launchAngleDeg: Double
    /// Left/right start direction. Stays 0 until a down-the-line view exists (phase 3).
    var horizontalLaunchDeg: Double
    var assumedSpinRPM: Double
    /// Spin axis tilt used for curve. 0 = straight (phase 1 can't measure it).
    var spinAxisDeg: Double
    var carryMeters: Double
    var apexMeters: Double
    var lateralMeters: Double
    var trackPoints: Int
    var confidence: Double
    var session: PracticeSession?

    init(timestamp: Date = .now,
         club: Club,
         ballSpeedMPS: Double,
         launchAngleDeg: Double,
         horizontalLaunchDeg: Double = 0,
         assumedSpinRPM: Double,
         spinAxisDeg: Double = 0,
         carryMeters: Double,
         apexMeters: Double,
         lateralMeters: Double = 0,
         trackPoints: Int,
         confidence: Double) {
        self.timestamp = timestamp
        self.clubRaw = club.rawValue
        self.ballSpeedMPS = ballSpeedMPS
        self.launchAngleDeg = launchAngleDeg
        self.horizontalLaunchDeg = horizontalLaunchDeg
        self.assumedSpinRPM = assumedSpinRPM
        self.spinAxisDeg = spinAxisDeg
        self.carryMeters = carryMeters
        self.apexMeters = apexMeters
        self.lateralMeters = lateralMeters
        self.trackPoints = trackPoints
        self.confidence = confidence
        self.session = nil
    }

    var club: Club { Club(rawValue: clubRaw) ?? .driver }
}
