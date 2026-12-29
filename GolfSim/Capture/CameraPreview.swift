import AVFoundation
import SwiftUI
import UIKit

/// What to draw over the live picture, in pixel coordinates of the camera buffer.
struct OverlayState: Equatable {
    var frameSize: CGSize = .zero
    var ballCenter: CGPoint?
    var ballRadius: Double = 0
    var searchRect: CGRect?
    var track: [CGPoint] = []
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var overlay: OverlayState
    /// Tap location in normalized capture-device coordinates.
    var onTap: (CGPoint) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.onTap = onTap
        view.overlay = overlay
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.onTap = onTap
        uiView.overlay = overlay
        uiView.matchSensorOrientation()
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    var onTap: ((CGPoint) -> Void)?
    var overlay = OverlayState() {
        didSet { if overlay != oldValue { setNeedsLayout() } }
    }

    private let ballLayer = CAShapeLayer()
    private let searchLayer = CAShapeLayer()
    private let trackLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        backgroundColor = .black
        previewLayer.videoGravity = .resizeAspect

        searchLayer.strokeColor = UIColor.systemYellow.withAlphaComponent(0.7).cgColor
        searchLayer.fillColor = UIColor.clear.cgColor
        searchLayer.lineWidth = 1.5
        searchLayer.lineDashPattern = [6, 4]

        ballLayer.strokeColor = UIColor.systemGreen.cgColor
        ballLayer.fillColor = UIColor.clear.cgColor
        ballLayer.lineWidth = 2

        trackLayer.strokeColor = UIColor.clear.cgColor
        trackLayer.fillColor = UIColor.systemOrange.cgColor

        layer.addSublayer(searchLayer)
        layer.addSublayer(ballLayer)
        layer.addSublayer(trackLayer)

        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap(_:))))
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = previewLayer.captureDevicePointConverted(fromLayerPoint: gesture.location(in: self))
        onTap?(point)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        matchSensorOrientation()
        drawOverlay()
    }

    /// The UI is locked to landscape-right, which is the back camera's native
    /// orientation, so the preview must not be rotated. The connection only
    /// exists once the session is running, so this is called repeatedly.
    func matchSensorOrientation() {
        if let connection = previewLayer.connection,
           connection.isVideoRotationAngleSupported(0),
           connection.videoRotationAngle != 0 {
            connection.videoRotationAngle = 0
        }
    }

    private func layerPoint(_ pixel: CGPoint) -> CGPoint {
        guard overlay.frameSize.width > 0, overlay.frameSize.height > 0 else { return .zero }
        let device = CGPoint(x: pixel.x / overlay.frameSize.width, y: pixel.y / overlay.frameSize.height)
        return previewLayer.layerPointConverted(fromCaptureDevicePoint: device)
    }

    private func drawOverlay() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        for sub in [searchLayer, ballLayer, trackLayer] { sub.frame = bounds }

        if let c = overlay.ballCenter {
            let center = layerPoint(c)
            let edge = layerPoint(CGPoint(x: c.x + overlay.ballRadius, y: c.y))
            let r = max(6, hypot(edge.x - center.x, edge.y - center.y) * 1.6)
            ballLayer.path = UIBezierPath(ovalIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)).cgPath
        } else {
            ballLayer.path = nil
        }

        if let rect = overlay.searchRect {
            let a = layerPoint(rect.origin)
            let b = layerPoint(CGPoint(x: rect.maxX, y: rect.maxY))
            let box = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            searchLayer.path = UIBezierPath(rect: box).cgPath
        } else {
            searchLayer.path = nil
        }

        if overlay.track.isEmpty {
            trackLayer.path = nil
        } else {
            let path = UIBezierPath()
            for p in overlay.track {
                let q = layerPoint(p)
                path.append(UIBezierPath(ovalIn: CGRect(x: q.x - 4, y: q.y - 4, width: 8, height: 8)))
            }
            trackLayer.path = path.cgPath
        }
    }
}
