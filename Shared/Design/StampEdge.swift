import SwiftUI

/// 邮票的齿孔边：一张方纸，四边咬掉一排半圆。分享图的相纸、日历的整版、空状态的小票都用它。
struct StampEdge: Shape {
    /// 齿孔的半径；孔距约是它的 3.2 倍，按边长匀开，四个角正好落在两孔之间。
    var radius: CGFloat = 4

    nonisolated func path(in rect: CGRect) -> Path {
        var holes = Path()
        func bite(along length: CGFloat, _ point: (CGFloat) -> CGPoint) {
            let count = max(2, Int((length / (radius * 3.2)).rounded()))
            let pitch = length / CGFloat(count)
            for i in 0..<count {
                let c = point(pitch * (CGFloat(i) + 0.5))
                holes.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            }
        }
        bite(along: rect.width) { CGPoint(x: rect.minX + $0, y: rect.minY) }
        bite(along: rect.width) { CGPoint(x: rect.minX + $0, y: rect.maxY) }
        bite(along: rect.height) { CGPoint(x: rect.minX, y: rect.minY + $0) }
        bite(along: rect.height) { CGPoint(x: rect.maxX, y: rect.minY + $0) }
        return Path(rect).subtracting(holes)
    }
}

/// 整版邮票里票和票之间的那排孔：`columns × rows` 的格子，沿每条格线打一排小孔。
struct PerforationLines: View {
    let columns: Int
    let rows: Int
    var radius: CGFloat = 1.3

    var body: some View {
        Canvas { context, size in
            let w = size.width / CGFloat(columns), h = size.height / CGFloat(max(rows, 1))
            var holes = Path()
            func row(from a: CGPoint, to b: CGPoint) {
                let length = hypot(b.x - a.x, b.y - a.y)
                let count = max(2, Int((length / (radius * 4.2)).rounded()))
                for i in 0..<count {
                    let t = (CGFloat(i) + 0.5) / CGFloat(count)
                    let c = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                    holes.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
                }
            }
            for column in 1..<columns {
                row(from: CGPoint(x: w * CGFloat(column), y: 0), to: CGPoint(x: w * CGFloat(column), y: size.height))
            }
            for line in 1..<max(rows, 1) {
                row(from: CGPoint(x: 0, y: h * CGFloat(line)), to: CGPoint(x: size.width, y: h * CGFloat(line)))
            }
            context.fill(holes, with: .color(.perforation))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
