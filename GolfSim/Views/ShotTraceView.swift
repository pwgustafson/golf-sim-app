import SwiftUI

/// Side view of the estimated flight: height against distance, with yardage
/// marks every 50 yards.
struct ShotTraceView: View {
    var flight: FlightResult?

    var body: some View {
        Canvas { context, size in
            let yard = 0.9144
            let maxX = max(250 * yard, (flight?.carry ?? 0) * 1.1)
            let maxY = max(40 * yard, (flight?.apex ?? 0) * 1.4)
            let ground = size.height - 14

            func point(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: 8 + x / maxX * (size.width - 16),
                        y: ground - y / maxY * (ground - 8))
            }

            var groundLine = Path()
            groundLine.move(to: CGPoint(x: 0, y: ground))
            groundLine.addLine(to: CGPoint(x: size.width, y: ground))
            context.stroke(groundLine, with: .color(.green.opacity(0.6)), lineWidth: 2)

            var marker = 50.0
            while marker * yard < maxX {
                let p = point(marker * yard, 0)
                context.draw(Text("\(Int(marker))").font(.system(size: 9)).foregroundColor(.gray),
                             at: CGPoint(x: p.x, y: ground + 7))
                marker += 50
            }

            guard let f = flight, f.points.count > 1 else { return }
            var path = Path()
            path.move(to: point(f.points[0].x, f.points[0].y))
            for p in f.points.dropFirst() {
                path.addLine(to: point(p.x, p.y))
            }
            context.stroke(path, with: .color(.orange), lineWidth: 2.5)
        }
        .background(Color.black.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
