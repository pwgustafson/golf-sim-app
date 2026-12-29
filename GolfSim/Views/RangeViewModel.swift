import AVFoundation
import Combine
import CoreGraphics
import Foundation
import SwiftData

struct ShotResult: Identifiable {
    let id = UUID()
    let club: Club
    let measurement: ShotMeasurement
    let flight: FlightResult
    let spinRPM: Double
}

/// Glue between the camera, the tracker and storage. Published values are
/// only changed on the main queue; the detector only runs on the video queue.
final class RangeViewModel: ObservableObject {
    @Published var status: ShotDetector.Status = .needsBall
    @Published var lastShot: ShotResult?
    @Published var fps: Double = 0
    @Published var overlay = OverlayState()
    @Published var banner: String?
    @Published var shotsThisSession = 0
    @Published var cameraDenied = false
    @Published var cameraProblem: String?
    @Published var formatSummary = ""

    var club: Club = .driver

    let camera = CameraManager()
    private let detector = ShotDetector()
    private var context: ModelContext?
    private var session: PracticeSession?

    init() {
        camera.frameHandler = { [weak self] buffer in self?.process(buffer) }
        detector.onEvent = { [weak self] event in
            DispatchQueue.main.async { self?.handle(event) }
        }
        camera.$permissionDenied.receive(on: DispatchQueue.main).assign(to: &$cameraDenied)
        camera.$problem.receive(on: DispatchQueue.main).assign(to: &$cameraProblem)
        camera.$formatSummary.receive(on: DispatchQueue.main).assign(to: &$formatSummary)
    }

    func attach(_ context: ModelContext) {
        self.context = context
    }

    func start(targetSide: TargetSide, shutter: ShutterSetting) {
        apply(targetSide: targetSide)
        camera.start(shutter: shutter.seconds)
    }

    func stop() {
        camera.stop()
    }

    func apply(targetSide: TargetSide) {
        let direction = targetSide.direction
        let detector = self.detector
        camera.videoQueue.async {
            detector.config.targetDirection = direction
            detector.reset()
        }
        overlay = OverlayState()
    }

    func apply(shutter: ShutterSetting) {
        camera.setShutter(shutter.seconds)
    }

    /// Tap on the preview, in normalized capture-device coordinates.
    func tap(devicePoint: CGPoint) {
        camera.focus(at: devicePoint)
        let detector = self.detector
        camera.videoQueue.async { detector.setBall(normalized: devicePoint) }
    }

    func resetBall() {
        let detector = self.detector
        camera.videoQueue.async { detector.reset() }
        overlay = OverlayState()
    }

    func newSession() {
        session = nil
        shotsThisSession = 0
        lastShot = nil
        overlay.track = []
    }

    // MARK: Frames (video queue)

    private func process(_ sampleBuffer: CMSampleBuffer) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else { return }
        let frame = LumaFrame(width: CVPixelBufferGetWidthOfPlane(pixelBuffer, 0),
                              height: CVPixelBufferGetHeightOfPlane(pixelBuffer, 0),
                              bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0),
                              base: UnsafePointer(base.assumingMemoryBound(to: UInt8.self)),
                              time: time)
        detector.process(frame)
    }

    // MARK: Events (main queue)

    private func handle(_ event: ShotDetector.Event) {
        switch event {
        case .status(let s):
            status = s
        case let .ballLocked(center, radius, frameSize, searchRect):
            overlay = OverlayState(frameSize: frameSize, ballCenter: center, ballRadius: radius,
                                   searchRect: searchRect, track: [])
            banner = nil
        case .ballNotFound:
            banner = "I couldn't find a ball there. Tap right on the ball."
        case .frameRate(let rate):
            fps = rate
        case .missed(let found):
            banner = found == 0
                ? "Saw movement, but no ball flight. Ready for the next one."
                : "Only caught \(found) frames of the ball. Try again."
        case .shot(let track):
            overlay.track = track.points.map { CGPoint(x: $0.x, y: $0.y) }
            record(track)
        }
    }

    private func record(_ track: ShotTrack) {
        guard let m = TrackFitter.measure(track) else {
            banner = "That read didn't look like a real shot, so I skipped it."
            return
        }
        let spin = club.assumedSpinRPM
        let flight = BallFlight.simulate(LaunchConditions(ballSpeed: m.ballSpeed,
                                                          launchAngleDeg: m.launchAngleDeg,
                                                          backspinRPM: spin))
        let result = ShotResult(club: club, measurement: m, flight: flight, spinRPM: spin)
        lastShot = result
        banner = m.confidence < 0.5 ? "Low-confidence read. Check lighting and the ball circle." : nil
        save(result)
    }

    private func save(_ result: ShotResult) {
        guard let context else { return }
        if session == nil {
            let newSession = PracticeSession()
            context.insert(newSession)
            session = newSession
        }
        let shot = Shot(club: result.club,
                        ballSpeedMPS: result.measurement.ballSpeed,
                        launchAngleDeg: result.measurement.launchAngleDeg,
                        assumedSpinRPM: result.spinRPM,
                        carryMeters: result.flight.carry,
                        apexMeters: result.flight.apex,
                        lateralMeters: result.flight.lateral,
                        trackPoints: result.measurement.pointsUsed,
                        confidence: result.measurement.confidence)
        context.insert(shot)
        shot.session = session
        try? context.save()
        shotsThisSession += 1
    }
}
