import SwiftUI

// 便笺的纸：邮局的一张通知单。上面一条表头带，正中两个装订孔；中间是正文和填写线；下面一道撕线，每个动作是一截票根。
// 用法和行为在 NoteDialog.swift，这里只管画和动。

/// 通知单上每样东西的尺寸。
enum NoteSlip {
    static let maxWidth: CGFloat = 304
    static let radius: CGFloat = 4
    /// 印框离纸边，走到装订孔的补强圈那里断开。
    static let frame = TicketPiece.frameInset
    /// 装订孔：圆心离纸的上边多远、离正中多远。
    static let holeY: CGFloat = 11, holeX: CGFloat = 22
    static let holeRadius: CGFloat = 3.2, ringRadius: CGFloat = 7.5
    /// 标题从孔下面开始。
    static let titleTop: CGFloat = 27
    /// 填写线在一行字的下边再往下多远；行距也按它留。
    static let ruleDrop: CGFloat = 3, lineSpacing: CGFloat = 9
    static let inset: CGFloat = 20

    /// 正文那一截：到撕线为止。`band` 是表头带的高，`crossings` 是下面竖撕线碰上来的地方。
    static func body(size: CGSize, band: CGFloat, crossings: [CGFloat], brand: Color, dark: Bool, high: Bool, scale: CGFloat) -> TicketDrawing {
        let piece = TicketPiece(size: size, tears: .bottom, radius: radius, scale: scale), inks = inks(.plain, brand: brand, dark: dark, high: high)
        let traits = UITraitCollection { $0.userInterfaceStyle = dark ? .dark : .light; $0.accessibilityContrast = high ? .high : .normal }
        let ink = UIColor(Color.ink).resolvedColor(with: traits), sheet = UIColor(inks.paper)
        let deep = dark ? sheet.blended(with: ink, 0.12) : UIColor(Color.tile).resolvedColor(with: traits).blended(with: ink, 0.05)
        let px = piece.pixel, paper = piece.paper
        let headed = Color(sheet.blended(with: deep, 0.6)), line = Color(ink.withAlphaComponent(high ? 0.45 : 0.18))
        func across(_ y: CGFloat, _ inset: CGFloat) -> Path {
            // 线落在整像素上。
            let y = (y * scale).rounded() / scale + px / 2
            return Path { $0.move(to: CGPoint(x: paper.minX + inset, y: y)); $0.addLine(to: CGPoint(x: paper.maxX - inset, y: y)) }
        }
        var print = [TicketDrawing.Mark(name: "band", path: piece.outline().intersection(Path(CGRect(x: 0, y: 0, width: size.width, height: band))), color: headed)]
        if band < size.height {
            // 表头带的下沿是一粗一细两道线。
            print.append(.init(name: "bandEdge", path: across(band - px, frame + px), color: Color(ink.withAlphaComponent(high ? 0.8 : 0.5)), line: StrokeStyle(lineWidth: px * 2)))
            print.append(.init(name: "bandHair", path: across(band + 1.5, frame + px), color: line, line: StrokeStyle(lineWidth: px)))
        }

        var out = TicketDrawing(piece: piece, inks: inks, frame: frame + px, print: print)
        let centers = holes(width: size.width)
        for center in centers {
            // 印框在补强圈外面 1.2 点断开。
            out.patches.append(.init(name: "frameGap", path: TicketPiece.circle(center, ringRadius + 1.2).intersection(piece.outline(inset: px)), color: headed))
            out.patches.append(.init(name: "ring", path: TicketPiece.circle(center, ringRadius), color: Color(deep)))
            out.patches.append(.init(name: "ringEdge", path: TicketPiece.circle(center, ringRadius), color: inks.edge, line: StrokeStyle(lineWidth: px)))
            // 描两倍宽，里面那一半随着孔被挖掉。
            out.patches.append(.init(name: "holeEdge", path: TicketPiece.circle(center, holeRadius), color: inks.edge, line: StrokeStyle(lineWidth: px * 2)))
            out.cutouts.addPath(TicketPiece.circle(center, holeRadius))
            // 孔的上内沿：看得到的那点纸的厚度。
            out.front.append(.init(name: "lip", path: Path { $0.addArc(center: center, radius: holeRadius - px / 2, startAngle: .degrees(210), endAngle: .degrees(330), clockwise: false) },
                                   color: dark ? .white.opacity(0.4) : Color(ink.withAlphaComponent(0.8)), line: StrokeStyle(lineWidth: px)))
        }
        for x in crossings { out.cutouts.addPath(TicketPiece.circle(CGPoint(x: x, y: paper.maxY), TicketTear.cross)) }
        return out
    }

    /// 填写线在哪：每一行字的下边再往下一点，落在整像素上。
    static func rules(_ bottoms: [CGFloat], scale: CGFloat) -> [CGFloat] { bottoms.map { (($0 + ruleDrop) * scale).rounded() / scale } }

    static func holes(width: CGFloat) -> [CGPoint] { [-holeX, holeX].map { CGPoint(x: width / 2 + $0, y: holeY) } }

    /// 一截票根。主动作平涂主题色；不能撤销的和菜单里那张一样，淡红的底、红的框。
    static func stub(_ kind: NoteAction.Kind, size: CGSize, tears: Edge.Set, pressed: Bool, brand: Color, dark: Bool, high: Bool, scale: CGFloat) -> TicketDrawing {
        let inks = inks(kind, brand: brand, dark: dark, high: high, stub: true)
        let piece = TicketPiece(size: size, tears: tears, radius: radius, scale: scale)
        let boxed = kind == .primary || kind == .destructive
        return TicketDrawing(piece: piece, inks: inks, frame: boxed ? frame + piece.pixel : nil, frameWidth: kind == .destructive ? 0.75 : nil, pressed: pressed)
    }

    /// 单据的颜色：白纸，比别处的纸亮一层；深色下和荷札是同一张。
    /// 深色下背后压暗的屏幕几乎是黑的：纸边画亮一点；没有颜色的票根（`stub`）再亮半档，和表头带一样，不和正文、背景糊在一起。
    static func inks(_ kind: NoteAction.Kind, brand: Color, dark: Bool, high: Bool, stub: Bool = false) -> PaperInks {
        var out = PaperInks(brand: brand, dark: dark, high: high, filled: kind == .primary)
        guard kind != .primary else { return out }
        let traits = UITraitCollection { $0.userInterfaceStyle = dark ? .dark : .light; $0.accessibilityContrast = high ? .high : .normal }
        if dark {
            let sheet = UIColor(out.paper), ink = UIColor(out.ink)
            out.edge = Color(sheet.blended(with: ink, high ? 0.7 : 0.45))
            if stub, kind != .destructive { out.paper = Color(sheet.blended(with: ink, 0.08)) }
        } else {
            out.paper = Color(UIColor(Color.paperCard).resolvedColor(with: traits))
        }
        if kind == .destructive {
            let sheet = UIColor(out.paper), red = UIColor(Color.red).resolvedColor(with: traits)
            out.paper = Color(sheet.blended(with: red, 0.12)); out.side = Color(sheet.blended(with: red, 0.62)); out.edge = Color(sheet.blended(with: red, 0.4))
            out.frame = Color(red); out.ink = Color(red)
        }
        return out
    }
}

// MARK: 动作

/// 通知单（或一截票根）此刻的姿势。
nonisolated struct NotePose: Equatable {
    var angle: Double = 0
    var shift: CGSize = .zero
    var opacity: Double = 1
}

/// 挂上、撕下的角度和时长。每个动作是“走到几成”的函数。“减少动态效果”（`still`）时不动，只淡入淡出。
enum NoteMotion {
    static let hangTime = 0.3, leaveTime = 0.22
    static let hangAngle: Double = 2.2, hangDrop: CGFloat = 46
    /// 收的时候前一半撕票根，后一半单据往上走。
    static let tearShare = 0.5
    static let tearShift: CGFloat = 9, tearAngle: Double = 3, lift: CGFloat = 30

    /// 从上面落下来，挂到钉子上，绕着装订孔荡一小下再停住。
    static func hang(_ t: Double, still: Bool) -> NotePose {
        guard !still else { return NotePose(opacity: t) }
        let fall = min(1, t / 0.55), left = (1 - fall) * (1 - fall)
        return NotePose(angle: t >= 1 ? 0 : hangAngle * exp(-2.6 * t) * cos(2.5 * .pi * t), shift: CGSize(width: 0, height: -hangDrop * left), opacity: min(1, t / 0.35))
    }

    /// 单据收走：等票根撕下来再往上走。往下拖着松手的（`down`）接着往下走。
    static func leave(_ t: Double, still: Bool, down: Bool = false) -> NotePose {
        guard !still else { return NotePose(opacity: 1 - t) }
        let go = down ? t : max(0, (t - tearShare) / (1 - tearShare))
        return NotePose(shift: CGSize(width: 0, height: (down ? 1 : -1) * lift * go * go), opacity: 1 - go)
    }

    /// 被点的那截：并排的往下撕，外面那一头先掉下去（最左边那截是 `leading`，反着歪）；一行一个的往右撕。
    static func tear(_ t: Double, still: Bool, stacked: Bool, leading: Bool = false) -> NotePose {
        guard !still else { return NotePose() }
        let go = min(1, t / tearShare), out = 1 - (1 - go) * (1 - go)
        return NotePose(angle: (leading ? -1 : 1) * tearAngle * out, shift: stacked ? CGSize(width: tearShift, height: 1) * out : CGSize(width: 0, height: tearShift) * out, opacity: 1 - go * go)
    }
}

private extension CGSize {
    nonisolated static func * (size: CGSize, amount: CGFloat) -> CGSize { CGSize(width: size.width * amount, height: size.height * amount) }
}

/// 把一个动作走到 `progress`。`anchor` 是绕着哪一点转，按自己的坐标量，横向从正中算起。
struct NoteMove: ViewModifier, Animatable {
    var progress: Double
    var anchorY: CGFloat = 0
    let pose: (Double) -> NotePose
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let pose = pose(progress), anchorY = anchorY
        content
            .opacity(pose.opacity)
            .visualEffect { effect, proxy in
                effect
                    .rotationEffect(.degrees(pose.angle), anchor: UnitPoint(x: 0.5, y: anchorY / max(proxy.size.height, 1)))
                    .offset(pose.shift)
            }
    }
}
