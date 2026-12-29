import Foundation
import CoreGraphics

struct TrackPoint: Codable, Equatable {
    var t: Double
    var x: Double
    var y: Double
    var area: Int
}

/// Everything the tracker saw for one shot, in pixel coordinates of the
/// camera's native (landscape) buffer.
struct ShotTrack {
    var points: [TrackPoint]
    var ballCenter: CGPoint
    var ballRadiusPx: Double
    var frameSize: CGSize
    var targetDirection: Int
}

struct LinearFit {
    var vx: Double   // px/s
    var vy: Double   // px/s
    var x0: Double   // px at t0
    var y0: Double
    var t0: Double
    var rms: Double  // px
}

struct ShotMeasurement {
    var ballSpeed: Double        // m/s
    var launchAngleDeg: Double
    var pointsUsed: Int
    var rmsPixels: Double
    var confidence: Double       // 0...1
    var pixelsPerMeter: Double
}

enum TrackFitter {
    static let ballDiameterMeters = 0.04267

    /// Least-squares straight line through x(t) and y(t). Over the ~40 ms the
    /// ball is in view, gravity and drag bend the path by well under a pixel.
    static func linearFit(_ pts: [TrackPoint]) -> LinearFit? {
        guard pts.count >= 2, let t0 = pts.first?.t else { return nil }
        let n = Double(pts.count)
        let ts = pts.map { $0.t - t0 }
        let mt = ts.reduce(0, +) / n
        let mx = pts.map { $0.x }.reduce(0, +) / n
        let my = pts.map { $0.y }.reduce(0, +) / n
        var stt = 0.0, stx = 0.0, sty = 0.0
        for (i, p) in pts.enumerated() {
            let dt = ts[i] - mt
            stt += dt * dt
            stx += dt * (p.x - mx)
            sty += dt * (p.y - my)
        }
        guard stt > 1e-12 else { return nil }
        let vx = stx / stt
        let vy = sty / stt
        let x0 = mx - vx * mt
        let y0 = my - vy * mt
        var sse = 0.0
        for (i, p) in pts.enumerated() {
            let ex = p.x - (x0 + vx * ts[i])
            let ey = p.y - (y0 + vy * ts[i])
            sse += ex * ex + ey * ey
        }
        return LinearFit(vx: vx, vy: vy, x0: x0, y0: y0, t0: t0, rms: (sse / n).squareRoot())
    }

    /// Converts a pixel track into ball speed and launch angle.
    /// Scale comes from the ball's own size: a golf ball is 42.67 mm across.
    static func measure(_ track: ShotTrack) -> ShotMeasurement? {
        guard track.points.count >= 3,
              track.ballRadiusPx > 1,
              let fit = linearFit(track.points) else { return nil }
        let dir = Double(track.targetDirection)
        let forward = dir * fit.vx
        guard forward > 0 else { return nil }

        let diameterPx = 2 * track.ballRadiusPx
        let pixelsPerMeter = diameterPx / ballDiameterMeters
        let speed = (fit.vx * fit.vx + fit.vy * fit.vy).squareRoot() / pixelsPerMeter
        // Image y grows downward, so a rising ball has negative vy.
        let launch = atan2(-fit.vy, forward) * 180 / .pi
        guard (3...100).contains(speed), (-15...70).contains(launch) else { return nil }

        let fitQuality = max(0, min(1, 1 - fit.rms / (0.5 * diameterPx)))
        let countQuality = min(1, Double(track.points.count) / 5)
        return ShotMeasurement(ballSpeed: speed,
                               launchAngleDeg: launch,
                               pointsUsed: track.points.count,
                               rmsPixels: fit.rms,
                               confidence: fitQuality * countQuality,
                               pixelsPerMeter: pixelsPerMeter)
    }
}
