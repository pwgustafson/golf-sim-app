import CoreGraphics
import Foundation

/// Renders fake 240 fps frames of a ball sitting still and then flying off,
/// and runs them through the real ShotDetector, TrackFitter and BallFlight.
/// Lets you check the pipeline without a camera (Simulator, unit tests).
enum SyntheticShot {
    static func runSelfTest(speed: Double = 58.1, launchDeg: Double = 13) -> String {
        let w = 1280, h = 720
        let r = 8.0
        let ppm = 2 * r / TrackFitter.ballDiameterMeters
        let bx = Double(w) * 0.75, by = Double(h) * 0.65
        let dt = 1.0 / 240

        var background = [UInt8](repeating: 70, count: w * h)
        for i in 0..<background.count {
            background[i] = UInt8(64 + Int.random(in: 0...12))
        }

        let detector = ShotDetector()
        detector.config.targetDirection = -1
        var events: [ShotDetector.Event] = []
        detector.onEvent = { events.append($0) }

        var frame = background
        func render(x: Double, y: Double, vx: Double, vy: Double) {
            frame = background
            let speedPx = (vx * vx + vy * vy).squareRoot()
            let smear = speedPx * 0.0005               // 1/2000 s shutter
            let lum = smear < 1 ? 225.0 : 70 + 155 * min(1, 2 * r / (2 * r + smear))
            let ux = speedPx > 0 ? vx / speedPx : 0
            let uy = speedPx > 0 ? vy / speedPx : 0
            let ext = Int(r + smear) + 1
            for py in stride(from: max(0, Int(y) - ext), through: min(h - 1, Int(y) + ext), by: 1) {
                for px in stride(from: max(0, Int(x) - ext), through: min(w - 1, Int(x) + ext), by: 1) {
                    let ox = Double(px) - x, oy = Double(py) - y
                    let s = max(-smear / 2, min(smear / 2, ox * ux + oy * uy))
                    let ex = ox - s * ux, ey = oy - s * uy
                    if ex * ex + ey * ey <= r * r { frame[py * w + px] = UInt8(lum) }
                }
            }
        }
        func feed(_ t: Double) {
            frame.withUnsafeBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                detector.process(LumaFrame(width: w, height: h, bytesPerRow: w, base: base, time: t))
            }
        }

        var t = 0.0
        render(x: bx, y: by, vx: 0, vy: 0)
        detector.setBall(normalized: CGPoint(x: bx / Double(w), y: by / Double(h)))
        feed(t)
        for _ in 0..<80 {
            t += dt
            feed(t)
        }
        guard detector.status == .armed else {
            return "Failed: the tracker never got ready (\(detector.status.rawValue))."
        }

        let impact = t
        let la = launchDeg * .pi / 180
        let vx = -speed * cos(la) * ppm
        let vy = -speed * sin(la) * ppm
        for _ in 0..<60 {
            t += dt
            let e = t - impact
            render(x: bx + vx * e, y: by + vy * e, vx: vx, vy: vy)
            feed(t)
            if events.contains(where: { $0.endsShot }) { break }
        }

        for event in events {
            switch event {
            case .shot(let track):
                guard let m = TrackFitter.measure(track) else { return "Failed: track didn't fit." }
                let flight = BallFlight.simulate(LaunchConditions(ballSpeed: m.ballSpeed,
                                                                  launchAngleDeg: m.launchAngleDeg,
                                                                  backspinRPM: Club.driver.assumedSpinRPM))
                return String(format: "Passed. Sent %.0f mph at %.1f°, read %.1f mph at %.1f° from %d frames. Estimated carry %.0f yd.",
                              Units.mph(speed), launchDeg, Units.mph(m.ballSpeed), m.launchAngleDeg,
                              m.pointsUsed, Units.yards(flight.carry))
            case .missed(let n):
                return "Failed: only \(n) ball frames found."
            default:
                continue
            }
        }
        return "Failed: no shot detected."
    }
}
