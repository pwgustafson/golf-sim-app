import Foundation
import CoreGraphics

/// A read-only view of one frame's luma (Y) plane. The pointer is only valid
/// for the duration of the capture callback, so anything kept must be copied.
struct LumaFrame {
    let width: Int
    let height: Int
    let bytesPerRow: Int
    let base: UnsafePointer<UInt8>
    /// Presentation time in seconds.
    let time: Double

    @inline(__always)
    func at(_ x: Int, _ y: Int) -> Int {
        Int(base[y * bytesPerRow + x])
    }
}

/// Integer pixel rectangle, half-open: x0..<x1, y0..<y1.
struct IRect: Equatable {
    var x0: Int
    var y0: Int
    var x1: Int
    var y1: Int

    static let zero = IRect(x0: 0, y0: 0, x1: 0, y1: 0)

    var width: Int { max(0, x1 - x0) }
    var height: Int { max(0, y1 - y0) }
    var isEmpty: Bool { width == 0 || height == 0 }

    func clamped(width w: Int, height h: Int) -> IRect {
        let cx0 = max(0, min(w, x0))
        let cy0 = max(0, min(h, y0))
        let cx1 = max(cx0, min(w, x1))
        let cy1 = max(cy0, min(h, y1))
        return IRect(x0: cx0, y0: cy0, x1: cx1, y1: cy1)
    }

    func union(_ o: IRect) -> IRect {
        IRect(x0: min(x0, o.x0), y0: min(y0, o.y0), x1: max(x1, o.x1), y1: max(y1, o.y1))
    }

    var cgRect: CGRect {
        CGRect(x: x0, y: y0, width: width, height: height)
    }
}
