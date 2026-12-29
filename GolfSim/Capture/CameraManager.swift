import AVFoundation
import Combine
import UIKit

/// Owns the AVCaptureSession: back wide camera, the highest-frame-rate format
/// (240 fps on iPhone 8 and later), a fast fixed shutter, and a video data
/// output whose frames go to `frameHandler` on `videoQueue`.
final class CameraManager: NSObject, ObservableObject {
    @Published var isRunning = false
    @Published var permissionDenied = false
    @Published var problem: String?
    @Published var formatSummary = ""

    let session = AVCaptureSession()
    /// Frames arrive here. Anything that touches the detector runs on this queue.
    let videoQueue = DispatchQueue(label: "golfsim.video", qos: .userInteractive)
    /// Called on `videoQueue` for every frame.
    var frameHandler: ((CMSampleBuffer) -> Void)?

    private let sessionQueue = DispatchQueue(label: "golfsim.session")
    private let output = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private var configured = false
    private var desiredShutter: Double? = 1.0 / 2000

    // MARK: Lifecycle

    func start(shutter: Double?) {
        desiredShutter = shutter
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            sessionQueue.async { self.configureAndRun() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.sessionQueue.async { self.configureAndRun() }
                } else {
                    DispatchQueue.main.async { self.permissionDenied = true }
                }
            }
        default:
            permissionDenied = true
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    func setShutter(_ seconds: Double?) {
        sessionQueue.async {
            self.desiredShutter = seconds
            self.applyShutter(seconds)
        }
    }

    /// Point in normalized capture-device coordinates.
    func focus(at devicePoint: CGPoint) {
        sessionQueue.async {
            guard let device = self.device else { return }
            do { try device.lockForConfiguration() } catch { return }
            if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.autoFocus) {
                device.focusPointOfInterest = devicePoint
                device.focusMode = .autoFocus   // focuses once, then holds
            }
            device.unlockForConfiguration()
        }
    }

    // MARK: Setup

    private func configureAndRun() {
        if !configured {
            configured = configure()
        }
        guard configured else { return }
        if !session.isRunning { session.startRunning() }
        let running = session.isRunning
        DispatchQueue.main.async { self.isRunning = running }
        // Let auto exposure settle on the scene, then switch to the fast shutter
        // with ISO raised to keep the same brightness.
        sessionQueue.asyncAfter(deadline: .now() + 1.0) {
            self.applyShutter(self.desiredShutter)
        }
    }

    private func configure() -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .inputPriority

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            report("No back camera found. The Simulator has no camera; run on your iPhone.")
            return false
        }
        self.device = device

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { report("Couldn't use the camera."); return false }
            session.addInput(input)
        } catch {
            report("Couldn't open the camera: \(error.localizedDescription)")
            return false
        }

        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(output) else { report("Couldn't read camera frames."); return false }
        session.addOutput(output)

        if let connection = output.connection(with: .video) {
            // Keep frames in the sensor's native landscape orientation. The app's
            // UI is locked to landscape-right so the preview matches.
            if connection.isVideoRotationAngleSupported(0) { connection.videoRotationAngle = 0 }
            // Stabilization warps and delays frames, which hurts measurement.
            if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .off }
        }

        selectHighFrameRateFormat(device)
        return true
    }

    /// Picks a format that supports 240 fps, preferring 1920x1080, then 1280x720.
    private func selectHighFrameRateFormat(_ device: AVCaptureDevice) {
        var best: AVCaptureDevice.Format?
        var bestRate = 0.0
        var bestScore = -1
        for format in device.formats {
            // Stick to 8-bit 4:2:0 formats; the tracker reads the luma plane directly.
            let subtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
            guard subtype == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange ||
                  subtype == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange else { continue }
            let maxRate = format.videoSupportedFrameRateRanges.map { $0.maxFrameRate }.max() ?? 0
            let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let sizeScore: Int
            switch dims.width {
            case 1920: sizeScore = 3
            case 1280: sizeScore = 2
            default: sizeScore = 1
            }
            // Frame rate matters most; resolution breaks ties.
            let score = Int(min(maxRate, 240)) * 10 + sizeScore
            if score > bestScore {
                best = format
                bestScore = score
                bestRate = min(maxRate, 240)
            }
        }
        guard let format = best else { return }
        do {
            try device.lockForConfiguration()
            device.activeFormat = format
            let frameDuration = CMTime(value: 1, timescale: CMTimeScale(bestRate.rounded()))
            device.activeVideoMinFrameDuration = frameDuration
            device.activeVideoMaxFrameDuration = frameDuration
            device.unlockForConfiguration()
        } catch {
            report("Couldn't set the high frame rate: \(error.localizedDescription)")
            return
        }
        let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        let summary = "\(dims.width)x\(dims.height) at \(Int(bestRate)) fps"
        DispatchQueue.main.async { self.formatSummary = summary }
    }

    private func applyShutter(_ seconds: Double?) {
        guard let device else { return }
        do { try device.lockForConfiguration() } catch { return }
        defer { device.unlockForConfiguration() }

        guard let seconds else {
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            return
        }
        guard device.isExposureModeSupported(.custom) else { return }
        let format = device.activeFormat
        let wanted = CMTime(seconds: seconds, preferredTimescale: 1_000_000)
        let duration = CMTimeClampToRange(wanted, range: CMTimeRange(start: format.minExposureDuration,
                                                                     end: format.maxExposureDuration))
        let current = max(device.exposureDuration.seconds, 1e-6)
        let factor = Float(current / max(duration.seconds, 1e-6))
        let iso = min(max(device.iso * factor, format.minISO), format.maxISO)
        device.setExposureModeCustom(duration: duration, iso: iso, completionHandler: nil)
    }

    private func report(_ message: String) {
        DispatchQueue.main.async { self.problem = message }
    }
}

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        frameHandler?(sampleBuffer)
    }
}
