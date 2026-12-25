import SwiftUI

// 一联票里的一张：四边里任何一边都可以是撕线，撕线两头各咬一个小半圆，两道撕线碰头的地方是一个齿孔。
// 分段、查询单、便笺的单据和票根都用它；菜单的连票是 `TicketShape`，荷札是 `TagShape`。颜色在 `PaperInks`。

/// 撕线：点划有多长、两头的缺口有多大。荷札的撕线也是它画的。
nonisolated enum TicketTear {
    /// 撕线两头的缺口。
    static let notch: CGFloat = 3
    /// 两道撕线碰头的地方是一个齿孔。
    static let cross = TicketShape.hole
    static let dash: CGFloat = 2.2
    /// 点划离缺口多远。
    static let clearance: CGFloat = 1.6

    /// 横着一排的票条上，两格之间竖着的那一道。
    static func column(x: CGFloat, height: CGFloat) -> Path {
        line(from: CGPoint(x: x, y: notch + clearance), to: CGPoint(x: x, y: height - notch - clearance))
    }

    /// 一段一段的点划，头尾都是实的，两头对称。
    static func line(from: CGPoint, to: CGPoint) -> Path {
        let length = hypot(to.x - from.x, to.y - from.y)
        guard length > dash * 3 else { return Path() }
        let count = max(2, Int(((length + dash) / (dash * 2)).rounded())), step = dash + (length - dash * CGFloat(count)) / CGFloat(count - 1)
        let d = CGVector(dx: (to.x - from.x) / length, dy: (to.y - from.y) / length)
        return Path { path in
            for i in 0..<count {
                let at = CGFloat(i) * step
                path.move(to: CGPoint(x: from.x + d.dx * at, y: from.y + d.dy * at))
                path.addLine(to: CGPoint(x: from.x + d.dx * (at + dash), y: from.y + d.dy * (at + dash)))
            }
        }
    }
}

/// 一联里的一张。`tears` 是和旁边那张连着的边，别的边是纸自己的边：右边、下边各让出一像素给纸的侧面。
nonisolated struct TicketPiece: Equatable {
    /// 印框离纸边。
    static let frameInset: CGFloat = 3

    let size: CGSize
    var tears: Edge.Set = []
    var radius: CGFloat = 3
    var notch = TicketTear.notch
    /// 屏幕一点有几个像素。
    var scale: CGFloat = 3
    /// 给侧面让出一像素。侧面由外面另画一层的（票条上会抬起来的一格、查询单的一截）不用让，纸就是 `size` 那么大。
    var hasSide = true

    var pixel: CGFloat { 1 / scale }

    var paper: CGRect {
        guard hasSide else { return CGRect(origin: .zero, size: size) }
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        return CGRect(x: 0, y: 0, width: max(snap(size.width) - (tears.contains(.trailing) ? 0 : pixel), 1),
                      height: max(snap(size.height) - (tears.contains(.bottom) ? 0 : pixel), 1))
    }

    /// 从左上角起顺时针的四个角：先到的那条边、接着的那条边、它们各往哪边走。
    private static let corners: [(before: Edge.Set, after: Edge.Set, x: CGFloat, y: CGFloat, out: CGVector, back: CGVector)] = [
        (.leading, .top, 0, 0, CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1)),
        (.top, .trailing, 1, 0, CGVector(dx: 0, dy: 1), CGVector(dx: -1, dy: 0)),
        (.trailing, .bottom, 1, 1, CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: -1)),
        (.bottom, .leading, 0, 1, CGVector(dx: 0, dy: -1), CGVector(dx: 1, dy: 0)),
    ]

    /// 这个角被咬掉多大一口；不挨着撕线的角是 nil。
    private func bite(_ a: Edge.Set, _ b: Edge.Set) -> CGFloat? {
        switch (tears.contains(a), tears.contains(b)) {
        case (false, false): nil
        case (true, true): TicketTear.cross
        default: notch
        }
    }

    /// 纸的外形往里收 `inset`。缺口是同心的弧，印框走到那里也绕着缺口拐。`open` 时撕线那几边不画。
    func outline(inset d: CGFloat = 0, open: Bool = false) -> Path {
        let r = paper, radius = min(radius, r.width / 2, r.height / 2)
        return Path { path in
            var start: CGPoint?
            for corner in Self.corners {
                let at = CGPoint(x: r.minX + r.width * corner.x, y: r.minY + r.height * corner.y)
                func point(_ along: CGFloat, _ away: CGFloat) -> CGPoint {
                    CGPoint(x: at.x + corner.out.dx * along + corner.back.dx * away, y: at.y + corner.out.dy * along + corner.back.dy * away)
                }
                let center: CGPoint, entry: CGPoint, exit: CGPoint, arc: CGFloat, inward: Bool
                let bite = bite(corner.before, corner.after), reach = bite.map { (($0 + d) * ($0 + d) - d * d).squareRoot() } ?? 0
                // 往里收得比缺口还深（齿孔很小）时，弧绕不过去，就是一个普通的角。
                if let bite, reach > d {
                    (center, entry, exit, arc, inward) = (at, point(d, reach), point(reach, d), bite + d, true)
                } else {
                    let round = max((bite == nil ? radius : 0) - d, 0.8), side = round + d
                    (center, entry, exit, arc, inward) = (point(side, side), point(d, side), point(side, d), round, false)
                }
                if start == nil || (open && tears.contains(corner.before)) { path.move(to: entry) } else { path.addLine(to: entry) }
                if start == nil { start = entry }
                func angle(_ p: CGPoint) -> Angle { .radians(atan2(p.y - center.y, p.x - center.x)) }
                path.addArc(center: center, radius: arc, startAngle: angle(entry), endAngle: angle(exit), clockwise: inward)
            }
            if !(open && tears.contains(.leading)), let start { path.addLine(to: start) }
            if !open || tears.isEmpty { path.closeSubpath() }
        }
    }

    /// 只画到撕线为止；纸自己的边外面留出侧面的地方。
    var region: CGRect {
        let r = paper, reach: CGFloat = 20
        let left = tears.contains(.leading) ? r.minX : r.minX - reach, right = tears.contains(.trailing) ? r.maxX : r.maxX + reach
        let top = tears.contains(.top) ? r.minY : r.minY - reach, bottom = tears.contains(.bottom) ? r.maxY : r.maxY + reach
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// 撕线。线压在两张票的接缝上，两边各画自己的一半。
    var tearLine: Path {
        let r = paper
        func gap(_ a: Edge.Set, _ b: Edge.Set) -> CGFloat { (bite(a, b) ?? 0) + TicketTear.clearance }
        return Path { path in
            for (edge, y) in [(Edge.Set.top, r.minY), (.bottom, r.maxY)] where tears.contains(edge) {
                path.addPath(TicketTear.line(from: CGPoint(x: r.minX + gap(edge, .leading), y: y), to: CGPoint(x: r.maxX - gap(edge, .trailing), y: y)))
            }
            for (edge, x) in [(Edge.Set.leading, r.minX), (.trailing, r.maxX)] where tears.contains(edge) {
                path.addPath(TicketTear.line(from: CGPoint(x: x, y: r.minY + gap(edge, .top)), to: CGPoint(x: x, y: r.maxY - gap(edge, .bottom))))
            }
        }
    }

    static func circle(_ center: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)) }
}

// MARK: 画法

/// 一张票要画哪几笔、按什么顺序，和哪里是真镂空的。只算不画，测试可以直接看。
struct TicketDrawing: Equatable {
    typealias Mark = TagDrawing.Mark

    var piece: TicketPiece
    var inks: PaperInks
    /// 印框离纸边多远；nil 不印。
    var frame: CGFloat? = nil
    var frameWidth: CGFloat? = nil
    /// 印在纸上、框下面的：便笺的表头带。
    var print: [Mark] = []
    /// 印框上面的：装订孔的补强圈。
    var patches: [Mark] = []
    /// 真镂空的地方。撕线两头的缺口不用列，它们在外形里。
    var cutouts = Path()
    /// 压在孔上面的。
    var front: [Mark] = []
    var pressed = false

    var sheet: [Mark] {
        let px = piece.pixel, whole = piece.outline()
        var out = [
            // 纸的侧面：同一张纸往右下错开一像素，垫在底下。
            Mark(name: "side", path: whole.applying(CGAffineTransform(translationX: px, y: px)), color: inks.side),
            Mark(name: "paper", path: whole, color: inks.paper),
        ] + print
        out.append(Mark(name: "edge", path: piece.outline(inset: px / 2, open: true), color: inks.edge, line: StrokeStyle(lineWidth: px)))
        if let frame { out.append(Mark(name: "frame", path: piece.outline(inset: frame), color: inks.frame, line: StrokeStyle(lineWidth: frameWidth ?? px * 2, lineJoin: .round))) }
        if !piece.tears.isEmpty { out.append(Mark(name: "tear", path: piece.tearLine, color: inks.tear, line: StrokeStyle(lineWidth: px * 2))) }
        if pressed { out.append(Mark(name: "press", path: whole, color: .black.opacity(0.08))) }
        return out + patches
    }

    func draw(in context: GraphicsContext) {
        func put(_ marks: [Mark], in context: GraphicsContext) {
            for mark in marks { context.draw(mark) }
        }
        var context = context
        context.clip(to: Path(piece.region))
        context.drawLayer { layer in
            put(sheet, in: layer)
            guard !cutouts.isEmpty else { return }
            layer.blendMode = .destinationOut
            layer.fill(cutouts, with: .color(.black))
        }
        put(front, in: context)
    }
}

/// 一次画完的纸面。输入没变就不重画。
struct TicketPaper: View, Equatable {
    let drawing: TicketDrawing

    var body: some View {
        Canvas { context, _ in drawing.draw(in: context) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// 这一张（菜单的一格、便笺的一截票根）正被按着：票面自己深一档。
    @Entry var piecePressed = false
}

/// 按住时那一张下沉一点，并把“正按着”写进环境。
struct PiecePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.piecePressed, configuration.isPressed)
            .offset(y: configuration.isPressed ? 1 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// 高度取整：两张票的接缝落在整像素上，线不发虚。
struct WholeHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(proposal) ?? .zero
        return CGSize(width: size.width, height: size.height.rounded(.up))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
