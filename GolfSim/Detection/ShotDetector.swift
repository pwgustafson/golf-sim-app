import Foundation
import CoreGraphics

/// Classic computer vision ball tracker. Runs on the camera's video queue.
///
/// 1. You tap the ball. It measures the ball's size and brightness and keeps a
///    reference copy of the area around and ahead of the ball.
/// 2. Armed: it watches a small patch on the ball. When that patch changes a
///    lot (club arrives, ball leaves) it starts tracking.
/// 3. Tracking: each frame it looks ahead of the ball for pixels that are
///    bright and much brighter than the reference, groups them into
///    ball-sized clusters, and picks the leading one (the ball is always ahead
///    of the club). After two points it follows a straight-line prediction.
/// 4. When the ball leaves the search area, hits the net, or enough points are
///    in, it reports the track, cools down, and waits for the next ball.
final class ShotDetector {
    enum Status: String {
        case needsBall = "Tap the ball on screen"
        case settling = "Hold still, reading the ball"
        case armed = "Ready. Hit away"
        case tracking = "Tracking"
        case cooldown = "Got it"
        case waitingForBall = "Set up the next ball (tap it if it moved)"
    }

    enum Event {
        case status(Status)
        case ballLocked(center: CGPoint, radius: Double, frameSize: CGSize, searchRect: CGRect)
        case ballNotFound
        case shot(ShotTrack)
        case missed(pointsFound: Int)
        case frameRate(Double)

        var endsShot: Bool {
            switch self {
            case .shot, .missed: return true
            default: return false
            }
        }
    }

    struct Config {
        var targetDirection = -1
        /// A tracked pixel must be this much brighter than the reference.
        var brightDelta = 35.0
        /// Mean change on the ball patch that counts as impact.
        var impactThreshold = 22.0
        /// Mean change below which the ball counts as still.
        var settleThreshold = 8.0
        var settleFrames = 60
        var searchLengthDiameters = 45.0
        var searchUpDiameters = 18.0
        var searchDownDiameters = 2.0
        var maxTrackSeconds = 0.25
        var maxPoints = 12
        var cooldownSeconds = 1.0
    }

    private struct Candidate {
        var x: Double
        var y: Double
        var count: Int
    }

    var config = Config()
    var onEvent: ((Event) -> Void)?

    private(set) var status: Status = .needsBall {
        didSet { if status != oldValue { onEvent?(.status(status)) } }
    }

    private var pendingTap: CGPoint?
    private var ballX = 0.0
    private var ballY = 0.0
    private var ballR = 0.0
    private var searchRect = IRect.zero
    private var patchRect = IRect.zero
    private var refRect = IRect.zero
    private var reference: [UInt8] = []
    private var ballLuma = 200.0
    private var stableFrames = 0
    private var triggerTime = 0.0
    private var points: [TrackPoint] = []
    private var misses = 0
    private var cooldownUntil = 0.0
    private var frameSize = CGSize.zero
    private var fpsWindowStart = -1.0
    private var fpsFrames = 0

    // MARK: Public

    /// Point in normalized capture-device coordinates (0...1, native landscape).
    func setBall(normalized point: CGPoint) {
        pendingTap = point
    }

    func reset() {
        pendingTap = nil
        reference = []
        points = []
        status = .needsBall
    }

    func process(_ frame: LumaFrame) {
        updateFrameRate(frame.time)

        if let tap = pendingTap {
            pendingTap = nil
            lockBall(frame, tap: tap)
            return
        }

        switch status {
        case .needsBall:
            return
        case .settling, .waitingForBall:
            let gain = brightnessGain(frame)
            if patchDifference(frame, gain: gain) < config.settleThreshold {
                stableFrames += 1
            } else {
                stableFrames = 0
            }
            if stableFrames >= config.settleFrames {
                reference = copyRegion(frame, refRect)
                ballLuma = meanBallLuma(frame)
                status = .armed
            }
        case .armed:
            let gain = brightnessGain(frame)
            if patchDifference(frame, gain: gain) > config.impactThreshold {
                triggerTime = frame.time
                points = []
                misses = 0
                status = .tracking
            }
        case .tracking:
            track(frame, gain: brightnessGain(frame))
        case .cooldown:
            if frame.time >= cooldownUntil {
                stableFrames = 0
                status = .waitingForBall
            }
        }
    }

    // MARK: Ball lock

    private func lockBall(_ f: LumaFrame, tap: CGPoint) {
        frameSize = CGSize(width: f.width, height: f.height)
        let cx = Int((Double(tap.x) * Double(f.width)).rounded())
        let cy = Int((Double(tap.y) * Double(f.height)).rounded())
        guard let m = measureBall(f, cx: cx, cy: cy) else {
            reference = []
            status = .needsBall
            onEvent?(.ballNotFound)
            return
        }
        ballX = m.x
        ballY = m.y
        ballR = m.r
        computeRects(width: f.width, height: f.height)
        reference = copyRegion(f, refRect)
        ballLuma = meanBallLuma(f)
        stableFrames = 0
        status = .settling
        onEvent?(.ballLocked(center: CGPoint(x: ballX, y: ballY),
                             radius: ballR,
                             frameSize: frameSize,
                             searchRect: searchRect.cgRect))
    }

    /// Finds the bright blob under the tap: threshold halfway between the
    /// brightest nearby pixel and the local background, then flood fill.
    private func measureBall(_ f: LumaFrame, cx: Int, cy: Int) -> (x: Double, y: Double, r: Double)? {
        guard cx >= 0, cy >= 0, cx < f.width, cy < f.height else { return nil }
        let win = 48
        let x0 = max(0, cx - win), x1 = min(f.width, cx + win + 1)
        let y0 = max(0, cy - win), y1 = min(f.height, cy + win + 1)

        var ring: [Int] = []
        for a in stride(from: 0.0, to: 360.0, by: 15.0) {
            let rx = cx + Int(36 * cos(a * .pi / 180))
            let ry = cy + Int(36 * sin(a * .pi / 180))
            if rx >= 0, ry >= 0, rx < f.width, ry < f.height { ring.append(f.at(rx, ry)) }
        }
        ring.sort()
        let background = ring.isEmpty ? 0 : ring[ring.count / 2]

        var best = -1, bx = cx, by = cy
        for y in max(0, cy - 8)..<min(f.height, cy + 9) {
            for x in max(0, cx - 8)..<min(f.width, cx + 9) {
                let v = f.at(x, y)
                if v > best { best = v; bx = x; by = y }
            }
        }
        guard best - background >= 25 else { return nil }
        let threshold = (best + background) / 2

        let ww = x1 - x0
        let wh = y1 - y0
        var visited = [Bool](repeating: false, count: ww * wh)
        var stack: [(Int, Int)] = [(bx, by)]
        visited[(by - y0) * ww + (bx - x0)] = true
        var n = 0, sx = 0, sy = 0
        while let p = stack.popLast() {
            let x = p.0, y = p.1
            n += 1; sx += x; sy += y
            let neighbors = [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
            for q in neighbors {
                let nx = q.0, ny = q.1
                guard nx >= x0, nx < x1, ny >= y0, ny < y1 else { continue }
                let i = (ny - y0) * ww + (nx - x0)
                if !visited[i] && f.at(nx, ny) > threshold {
                    visited[i] = true
                    stack.append((nx, ny))
                }
            }
        }
        guard n >= 12 else { return nil }
        let r = (Double(n) / .pi).squareRoot()
        guard r < Double(win) * 0.9 else { return nil }  // too big to be a ball
        return (Double(sx) / Double(n), Double(sy) / Double(n), r)
    }

    private func computeRects(width w: Int, height h: Int) {
        let d = 2 * ballR
        let sx0: Double, sx1: Double
        if config.targetDirection < 0 {
            sx0 = ballX - config.searchLengthDiameters * d
            sx1 = ballX - 0.5 * d
        } else {
            sx0 = ballX + 0.5 * d
            sx1 = ballX + config.searchLengthDiameters * d
        }
        searchRect = IRect(x0: Int(sx0),
                           y0: Int(ballY - config.searchUpDiameters * d),
                           x1: Int(sx1),
                           y1: Int(ballY + config.searchDownDiameters * d)).clamped(width: w, height: h)
        patchRect = IRect(x0: Int(ballX - 1.5 * ballR),
                          y0: Int(ballY - 1.5 * ballR),
                          x1: Int(ballX + 1.5 * ballR) + 1,
                          y1: Int(ballY + 1.5 * ballR) + 1).clamped(width: w, height: h)
        refRect = searchRect.union(patchRect)
    }

    // MARK: Pixel helpers

    private func copyRegion(_ f: LumaFrame, _ r: IRect) -> [UInt8] {
        guard !r.isEmpty else { return [] }
        var out = [UInt8](repeating: 0, count: r.width * r.height)
        out.withUnsafeMutableBufferPointer { dst in
            guard let d = dst.baseAddress else { return }
            for y in r.y0..<r.y1 {
                memcpy(d + (y - r.y0) * r.width, f.base + y * f.bytesPerRow + r.x0, r.width)
            }
        }
        return out
    }

    /// Ratio of current to reference brightness, sampled sparsely. Cancels
    /// light flicker and auto-exposure drift.
    private func brightnessGain(_ f: LumaFrame) -> Double {
        guard reference.count == refRect.width * refRect.height, !refRect.isEmpty else { return 1 }
        let w = refRect.width
        let rr = refRect
        var a = 0, b = 0
        reference.withUnsafeBufferPointer { ref in
            var y = rr.y0
            while y < rr.y1 {
                var x = rr.x0
                while x < rr.x1 {
                    a += f.at(x, y)
                    b += Int(ref[(y - rr.y0) * w + (x - rr.x0)])
                    x += 8
                }
                y += 8
            }
        }
        guard b > 0 else { return 1 }
        return min(2, max(0.5, Double(a) / Double(b)))
    }

    /// Mean absolute change inside 0.8 of the ball radius.
    private func patchDifference(_ f: LumaFrame, gain: Double) -> Double {
        guard reference.count == refRect.width * refRect.height, !patchRect.isEmpty else { return 0 }
        let rr = (0.8 * ballR) * (0.8 * ballR)
        let w = refRect.width
        let ref0 = refRect
        let pr = patchRect
        var total = 0.0
        var n = 0
        reference.withUnsafeBufferPointer { ref in
            for y in pr.y0..<pr.y1 {
                let dy = Double(y) - ballY
                for x in pr.x0..<pr.x1 {
                    let dx = Double(x) - ballX
                    if dx * dx + dy * dy <= rr {
                        let r = Double(ref[(y - ref0.y0) * w + (x - ref0.x0)]) * gain
                        total += abs(Double(f.at(x, y)) - r)
                        n += 1
                    }
                }
            }
        }
        return n > 0 ? total / Double(n) : 0
    }

    private func meanBallLuma(_ f: LumaFrame) -> Double {
        let rr = (0.6 * ballR) * (0.6 * ballR)
        var total = 0, n = 0
        for y in patchRect.y0..<patchRect.y1 {
            let dy = Double(y) - ballY
            for x in patchRect.x0..<patchRect.x1 {
                let dx = Double(x) - ballX
                if dx * dx + dy * dy <= rr { total += f.at(x, y); n += 1 }
            }
        }
        return n > 0 ? Double(total) / Double(n) : 200
    }

    // MARK: Tracking

    /// Bright, changed pixels (every 2nd pixel) binned into ball-sized cells;
    /// each local-maximum cell plus its neighbors becomes one candidate.
    private func findCandidates(_ f: LumaFrame, gain: Double) -> [Candidate] {
        let sr = searchRect
        guard !sr.isEmpty, reference.count == refRect.width * refRect.height else { return [] }
        let d = 2 * ballR
        let cell = max(4, Int(d.rounded()))
        let gw = (sr.width + cell - 1) / cell
        let gh = (sr.height + cell - 1) / cell
        var counts = [Int](repeating: 0, count: gw * gh)
        var sumX = [Int](repeating: 0, count: gw * gh)
        var sumY = [Int](repeating: 0, count: gw * gh)

        let minLuma = max(60.0, ballLuma * 0.55)
        let exclude = d * d
        let delta = config.brightDelta
        let w = refRect.width
        let ref0 = refRect

        reference.withUnsafeBufferPointer { ref in
            var y = sr.y0
            while y < sr.y1 {
                let dy = Double(y) - ballY
                let rowRef = (y - ref0.y0) * w - ref0.x0
                let row = (y - sr.y0) / cell * gw
                var x = sr.x0
                while x < sr.x1 {
                    let v = Double(f.at(x, y))
                    if v >= minLuma && v - Double(ref[rowRef + x]) * gain >= delta {
                        let dx = Double(x) - ballX
                        if dx * dx + dy * dy >= exclude {
                            let i = row + (x - sr.x0) / cell
                            counts[i] += 1
                            sumX[i] += x
                            sumY[i] += y
                        }
                    }
                    x += 2
                }
                y += 2
            }
        }

        let expected = Double.pi * ballR * ballR / 4   // sampled pixels in a still ball
        let minCount = max(3.0, 0.25 * expected)
        let maxCount = 6 * expected
        var out: [Candidate] = []
        for gy in 0..<gh {
            for gx in 0..<gw {
                let i = gy * gw + gx
                let c = counts[i]
                if c == 0 { continue }
                var isMax = true
                var tc = 0, tx = 0, ty = 0
                for oy in -1...1 {
                    for ox in -1...1 {
                        let nx = gx + ox, ny = gy + oy
                        guard nx >= 0, nx < gw, ny >= 0, ny < gh else { continue }
                        let j = ny * gw + nx
                        if counts[j] > c || (counts[j] == c && j < i) { isMax = false }
                        tc += counts[j]
                        tx += sumX[j]
                        ty += sumY[j]
                    }
                }
                if isMax, Double(tc) >= minCount, Double(tc) <= maxCount {
                    out.append(Candidate(x: Double(tx) / Double(tc), y: Double(ty) / Double(tc), count: tc))
                }
            }
        }
        return out
    }

    private func track(_ f: LumaFrame, gain: Double) {
        let d = 2 * ballR
        let dir = Double(config.targetDirection)
        let elapsed = f.time - triggerTime
        let candidates = findCandidates(f, gain: gain)
        let startX = ballX, startY = ballY
        func ahead(_ x: Double) -> Double { dir * (x - startX) }

        var pick: Candidate?
        if points.isEmpty {
            // First sighting: the leading ball-sized cluster in a sensible cone.
            let ok = candidates.filter { ahead($0.x) > 0.5 * d && abs($0.y - startY) < 0.6 * ahead($0.x) + 2 * d }
            pick = ok.max { ahead($0.x) < ahead($1.x) }
        } else if points.count == 1 {
            // Second sighting: further ahead, close to the line start -> first point.
            let p1 = points[0]
            let dx = p1.x - startX, dy = p1.y - startY
            let len = max(1e-6, (dx * dx + dy * dy).squareRoot())
            var bestPerp = Double.infinity
            for c in candidates where dir * (c.x - p1.x) >= 0.5 * d {
                let perp = abs((c.x - startX) * dy - (c.y - startY) * dx) / len
                if perp < 3 * d && perp < bestPerp {
                    bestPerp = perp
                    pick = c
                }
            }
        } else if let fit = TrackFitter.linearFit(points), let prev = points.last {
            let px = fit.x0 + fit.vx * (f.time - fit.t0)
            let py = fit.y0 + fit.vy * (f.time - fit.t0)
            let speed = (fit.vx * fit.vx + fit.vy * fit.vy).squareRoot()
            let gate = max(3 * d, 0.6 * speed * (f.time - prev.t))
            var bestErr = Double.infinity
            var best: Candidate?
            for c in candidates {
                let e = ((c.x - px) * (c.x - px) + (c.y - py) * (c.y - py)).squareRoot()
                if e < gate && e < bestErr { bestErr = e; best = c }
            }
            if let c = best {
                if dir * (c.x - prev.x) < 0.25 * abs(fit.vx) * (f.time - prev.t) {
                    misses = 99   // ball stalled: it hit the net
                } else {
                    pick = c
                }
            }
        }

        if let c = pick {
            points.append(TrackPoint(t: f.time, x: c.x, y: c.y, area: c.count * 4))
            misses = 0
        } else if !points.isEmpty {
            misses += 1
        }

        let done = points.count >= config.maxPoints || misses >= 2 || elapsed > config.maxTrackSeconds
        guard done else { return }

        if points.count >= 3 {
            onEvent?(.shot(ShotTrack(points: points,
                                     ballCenter: CGPoint(x: ballX, y: ballY),
                                     ballRadiusPx: ballR,
                                     frameSize: frameSize,
                                     targetDirection: config.targetDirection)))
        } else {
            onEvent?(.missed(pointsFound: points.count))
        }
        cooldownUntil = f.time + config.cooldownSeconds
        status = .cooldown
    }

    private func updateFrameRate(_ t: Double) {
        if fpsWindowStart < 0 { fpsWindowStart = t; fpsFrames = 0; return }
        fpsFrames += 1
        let span = t - fpsWindowStart
        if span >= 0.5 {
            onEvent?(.frameRate(Double(fpsFrames) / span))
            fpsWindowStart = t
            fpsFrames = 0
        }
    }
}
