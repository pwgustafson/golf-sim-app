import Foundation
import simd

/// What leaves the clubface. Angles in degrees, speed in m/s.
struct LaunchConditions {
    var ballSpeed: Double
    var launchAngleDeg: Double
    /// + = starts right of the target line (seen from behind the golfer).
    var horizontalAngleDeg: Double = 0
    var backspinRPM: Double
    /// Spin axis tilt. + curves right, - curves left. 0 = straight.
    var spinAxisDeg: Double = 0
}

struct FlightResult {
    /// x = downrange, y = height, z = right of target (meters).
    var points: [SIMD3<Double>]
    var carry: Double
    var apex: Double
    var lateral: Double
    var flightTime: Double
}

/// Point-mass golf ball with drag, Magnus lift and slowly decaying spin.
/// Coefficients were tuned against published launch-monitor averages
/// (see tools/flight_model_check.py): within ~5% of TrackMan tour averages for
/// driver, 7 iron and wedge.
enum BallFlight {
    static let mass = 0.04593          // kg
    static let radius = 0.021335       // m
    static let airDensity = 1.204      // kg/m^3, sea level ~20 C
    static let gravity = 9.81
    static let spinDecaySeconds = 25.0

    static func dragCoefficient(spinRatio s: Double, speed: Double) -> Double {
        0.25 + 0.20 * s - 0.0012 * max(0, speed - 50)
    }

    static func liftCoefficient(spinRatio s: Double) -> Double {
        min(0.32, 0.02 + 1.5 * s)
    }

    static func simulate(_ launch: LaunchConditions,
                         dt: Double = 0.002,
                         sampleEvery: Double = 0.04) -> FlightResult {
        let area = Double.pi * radius * radius
        let la = launch.launchAngleDeg * .pi / 180
        let ha = launch.horizontalAngleDeg * .pi / 180
        let tilt = launch.spinAxisDeg * .pi / 180

        var p = SIMD3<Double>(0, 0, 0)
        var v = SIMD3<Double>(cos(la) * cos(ha), sin(la), cos(la) * sin(ha)) * launch.ballSpeed
        // Backspin axis points along +z; tilting it gives sidespin.
        let axis = SIMD3<Double>(0, -sin(tilt), cos(tilt))
        let omega0 = launch.backspinRPM * 2 * .pi / 60

        var points: [SIMD3<Double>] = [p]
        guard launch.ballSpeed > 1 else {
            return FlightResult(points: points, carry: 0, apex: 0, lateral: 0, flightTime: 0)
        }

        var t = 0.0
        var apex = 0.0
        var nextSample = sampleEvery
        while t < 20 {
            let speed = simd_length(v)
            let u = v / speed
            let omega = omega0 * exp(-t / spinDecaySeconds)
            let s = radius * omega / speed
            let cd = dragCoefficient(spinRatio: s, speed: speed)
            let cl = liftCoefficient(spinRatio: s)
            let q = 0.5 * airDensity * area * speed * speed

            var liftDir = simd_cross(axis, u)
            let liftLen = simd_length(liftDir)
            liftDir = liftLen > 1e-9 ? liftDir / liftLen : SIMD3<Double>(0, 0, 0)

            let drag = u * (-q * cd)
            let lift = liftDir * (q * cl)
            let weight = SIMD3<Double>(0, -mass * gravity, 0)
            let force = drag + lift + weight

            let nextP = p + v * dt
            let nextV = v + force * (dt / mass)
            t += dt

            if nextP.y < 0 && v.y < 0 {
                // Interpolate to the ground.
                let f = p.y / (p.y - nextP.y)
                p = p + (nextP - p) * f
                points.append(p)
                break
            }
            p = nextP
            v = nextV
            apex = max(apex, p.y)
            if t >= nextSample {
                points.append(p)
                nextSample += sampleEvery
            }
        }
        return FlightResult(points: points,
                            carry: (p.x * p.x + p.z * p.z).squareRoot(),
                            apex: apex,
                            lateral: p.z,
                            flightTime: t)
    }
}
