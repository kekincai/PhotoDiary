import SwiftUI

/// 一排孔怎么匀开。票边的齿孔、票和票之间的孔、附票和票根的那排孔都按这一条算，孔才对得齐。
nonisolated enum Perforation {
    /// 票边的齿孔：孔距约是半径的 3.2 倍。
    static let edge: CGFloat = 3.2
    /// 纸中间的小孔：孔距约是半径的 4.2 倍。
    static let inner: CGFloat = 4.2

    /// 沿一条 `length` 长的边，每个孔心离起点多远：孔距约是半径的 `spacing` 倍，凑成整数个（至少两个），
    /// 两头各留半个孔距——四个角正好落在两孔之间，相交的两排孔不咬在一起。
    static func centres(along length: CGFloat, radius: CGFloat, spacing: CGFloat = edge) -> [CGFloat] {
        let count = max(2, Int((length / (radius * spacing)).rounded()))
        return (0..<count).map { length * (CGFloat($0) + 0.5) / CGFloat(count) }
    }
}

/// 邮票的齿孔边：一张方纸，四边咬掉一排半圆。分享图的相纸、日历的整版、空状态的小票都用它。
struct StampEdge: Shape {
    /// 齿孔的半径；孔距见 `Perforation`。
    var radius: CGFloat = 4

    /// 顺着四条边走一圈，走到每个孔就往纸里拐一个半圆。
    /// 不用“方纸减去一排圆”（`Path.subtracting`）：那是一次多边形布尔运算，日历的一整版有两百来个孔，
    /// 每一版进屏都在主线程上现算一遍，两版同时进来就差不多是一帧。孔和孔、孔和角都不相碰，直接画出来的轮廓是同一个。
    nonisolated func path(in rect: CGRect) -> Path {
        let across = Perforation.centres(along: rect.width, radius: radius), down = Perforation.centres(along: rect.height, radius: radius)
        // 纸小到孔挨着孔（一条边放不下两个整孔）时轮廓会自己交叉，这种还是照减法算。
        guard rect.width / CGFloat(across.count) >= radius * 2, rect.height / CGFloat(down.count) >= radius * 2 else {
            var holes = Path()
            for at in across {
                holes.addEllipse(in: CGRect(x: rect.minX + at - radius, y: rect.minY - radius, width: radius * 2, height: radius * 2))
                holes.addEllipse(in: CGRect(x: rect.minX + at - radius, y: rect.maxY - radius, width: radius * 2, height: radius * 2))
            }
            for at in down {
                holes.addEllipse(in: CGRect(x: rect.minX - radius, y: rect.minY + at - radius, width: radius * 2, height: radius * 2))
                holes.addEllipse(in: CGRect(x: rect.maxX - radius, y: rect.minY + at - radius, width: radius * 2, height: radius * 2))
            }
            return Path(rect).subtracting(holes)
        }
        let half = Angle.degrees(-180)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        for at in across { path.addRelativeArc(center: CGPoint(x: rect.minX + at, y: rect.minY), radius: radius, startAngle: .degrees(180), delta: half) }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        for at in down { path.addRelativeArc(center: CGPoint(x: rect.maxX, y: rect.minY + at), radius: radius, startAngle: .degrees(270), delta: half) }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        for at in across.reversed() { path.addRelativeArc(center: CGPoint(x: rect.minX + at, y: rect.maxY), radius: radius, startAngle: .degrees(0), delta: half) }
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        for at in down.reversed() { path.addRelativeArc(center: CGPoint(x: rect.minX, y: rect.minY + at), radius: radius, startAngle: .degrees(90), delta: half) }
        path.closeSubpath()
        return path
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
                guard length > 0 else { return }
                for at in Perforation.centres(along: length, radius: radius, spacing: Perforation.inner) {
                    let t = at / length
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
