import SwiftUI
import UIKit

// 浮在内容上的控件是同一叠纸裁出来的：分段是一条连票，输入框是一张查询单，按钮是一枚圆纸片。
// 纸都有厚度（下沿、右沿露出一线侧面），撕线两头各咬一个小口，印的细框离纸边三点；没有投影、玻璃和模糊。
// 形状由 `TicketPiece` 算好，`Canvas` 照着画，和荷札（TagLabel）是一种画法。

// MARK: 颜色

/// 一张纸上的颜色：深色、增强对比度、平涂主题色都在这里定。纸和荷札是同一张。
struct PaperInks: Equatable {
    /// `stub` 是票根，`picked` 是选中的那一格；`gap` 是撕起来以后底下露出的那一道；`focus` 是正在填的框。
    var paper, stub, picked, side, gap, edge, frame, focus, tear, rule, ink, faded: Color

    /// `filled`：整张平涂主题色，印在上面的都是白的。
    init(brand: Color, dark: Bool, high: Bool, filled: Bool = false) {
        let fixed = ResolvedColors(dark: dark, high: high)
        let line = fixed(.ink), tone = fixed(.glyphTone), accent = fixed(brand)
        if filled {
            let ground = TagInks.ground(for: accent), deep = Color(ground.blended(with: .black, 0.4))
            paper = Color(ground); picked = paper; stub = Color(ground.blended(with: .black, 0.14))
            side = deep; gap = deep; edge = Color(ground.blended(with: .black, 0.18))
            frame = .white.opacity(high ? 0.6 : 0.3); focus = .white
            tear = .white.opacity(0.65); rule = .white.opacity(0.4); ink = .white; faded = .white.opacity(0.8)
        } else {
            // 深色下的纸比页面、比卡片都亮一层，浮在内容上才看得出边。
            let sheet = dark ? UIColor(Color.nightSheet) : fixed(.tile)
            paper = Color(sheet); stub = Color(sheet.blended(with: tone, dark ? 0.16 : 0.15)); picked = Color(sheet.blended(with: tone, dark ? 0.3 : 0.26))
            side = Color(sheet.blended(with: line, high ? 0.85 : 0.62)); gap = Color(sheet.blended(with: line, high ? 0.7 : 0.42))
            edge = Color(sheet.blended(with: line, high ? 0.6 : 0.3))
            frame = Color(accent.withAlphaComponent(high ? 0.7 : dark ? 0.36 : 0.22)); focus = Color(accent.withAlphaComponent(high ? 1 : 0.6))
            tear = Color(line.withAlphaComponent(high ? 0.75 : 0.5)); rule = Color(line.withAlphaComponent(high ? 0.6 : 0.28))
            ink = Color(line); faded = Color(line.withAlphaComponent(high ? 0.85 : 0.55))
        }
    }

    /// 票面的纸（邮票、定期券、回忆卡、明信片上贴的票）：浅色是白的票纸，深色用纸件共用的那张纸，不刺眼。
    func ticket(dark: Bool) -> Color { dark ? paper : .paperCard }
}

/// 某一种深浅、对比度下的定色。纸上的颜色是混出来的：先把会跟着系统变的颜色定成这一种情形下的值，再混。
struct ResolvedColors {
    private let traits: UITraitCollection

    init(dark: Bool, high: Bool) {
        traits = UITraitCollection { $0.userInterfaceStyle = dark ? .dark : .light; $0.accessibilityContrast = high ? .high : .normal }
    }

    func callAsFunction(_ color: Color) -> UIColor { UIColor(color).resolvedColor(with: traits) }
}

extension UIColor {
    /// 往另一个颜色混几成；不带透明度。
    func blended(with other: UIColor, _ amount: CGFloat) -> UIColor {
        var a = (CGFloat(0), CGFloat(0), CGFloat(0)), b = a
        getRed(&a.0, green: &a.1, blue: &a.2, alpha: nil)
        other.getRed(&b.0, green: &b.1, blue: &b.2, alpha: nil)
        return UIColor(red: a.0 + (b.0 - a.0) * amount, green: a.1 + (b.1 - a.1) * amount, blue: a.2 + (b.2 - a.2) * amount, alpha: 1)
    }
}

/// 照着环境（主题色、深浅、对比度）配好的一套颜色：`@Paper private var paper`，再取 `paper()` 或 `paper(filled: true)`。
@propertyWrapper struct Paper: DynamicProperty {
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var scale

    struct Stock {
        let brand: Color, dark: Bool, high: Bool
        /// 屏幕上的一个像素是几点。
        let pixel: CGFloat
        func callAsFunction(filled: Bool = false) -> PaperInks { PaperInks(brand: brand, dark: dark, high: high, filled: filled) }
    }

    var wrappedValue: Stock { Stock(brand: brand, dark: scheme == .dark, high: contrast == .increased, pixel: 1 / max(scale, 1)) }
}

// MARK: 画

/// 一张纸要画哪几笔、按什么顺序。只算不画，测试可以直接看。
protocol PaperDrawing {
    func marks(in size: CGSize) -> [TagDrawing.Mark]
}

extension GraphicsContext {
    /// 有 `line` 的描线，没有的填色。
    func draw(_ mark: TagDrawing.Mark) {
        if let line = mark.line { stroke(mark.path, with: .color(mark.color), style: line) } else { fill(mark.path, with: .color(mark.color)) }
    }
}

extension TicketPiece {
    /// 横着一排里的一格：靠头尾的一边是圆角，挨着别的格的一边是撕线。侧面另画。
    static func cell(_ size: CGSize, radius: CGFloat = 10, first: Bool = true, last: Bool = true) -> TicketPiece {
        var tears: Edge.Set = []
        if !first { tears.insert(.leading) }
        if !last { tears.insert(.trailing) }
        return TicketPiece(size: size, tears: tears, radius: radius, hasSide: false)
    }
}

/// 照着画；输入没变就不重画。
struct PaperCanvas<Drawing: PaperDrawing & Equatable>: View, Equatable {
    let drawing: Drawing

    var body: some View {
        Canvas { context, size in
            for mark in drawing.marks(in: size) { context.draw(mark) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 票条上的一格，三种画法叠着用：垫在底下的侧面、平常的纸面、选中的纸面。
struct CellDrawing: PaperDrawing, Equatable {
    enum Layer: Equatable { case under(Color), face, picked }
    let layer: Layer
    let first: Bool, last: Bool, radius: CGFloat
    let inks: PaperInks
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let cut = TicketPiece.cell(size, radius: radius, first: first, last: last)
        switch layer {
        case .under(let color):
            return [.init(name: "side", path: cut.outline(), color: color)]
        case .face:
            return [.init(name: "paper", path: cut.outline(), color: inks.paper),
                    .init(name: "edge", path: cut.outline(inset: pixel / 2, open: true), color: inks.edge, line: StrokeStyle(lineWidth: pixel))]
        case .picked:
            // 撕起来的一格：撕开的两边也看得见纸边。
            return [.init(name: "paper", path: cut.outline(), color: inks.picked),
                    .init(name: "edge", path: cut.outline(inset: pixel / 2), color: inks.side, line: StrokeStyle(lineWidth: pixel)),
                    .init(name: "frame", path: cut.outline(inset: TicketPiece.frameInset + pixel), color: inks.frame, line: StrokeStyle(lineWidth: pixel * 2, lineJoin: .round))]
        }
    }
}

/// 格与格之间的撕线。
struct TearDrawing: PaperDrawing, Equatable {
    let color: Color
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        [.init(name: "tear", path: TicketTear.column(x: size.width / 2, height: size.height), color: color, line: StrokeStyle(lineWidth: pixel * 2))]
    }
}

/// 一张横的单子：两端可以各带一截票根，中间是写字的地方。
struct SlipDrawing: PaperDrawing, Equatable {
    var radius: CGFloat = 6
    /// 票根占多宽；没有是 nil。
    var leading: CGFloat? = nil
    var trailing: CGFloat? = nil
    /// 中间印一道填写线，像单据上的下划线。
    var ruled = false
    /// 正在填：印框和填写线换成主题色。
    var focused = false
    var framed = true
    /// 选中：纸面带水色，和分段里撕起的那格一样。
    var picked = false
    let inks: PaperInks
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        // 右边、下边让出一像素给纸的侧面；撕线落在整像素上。
        let paper = CGSize(width: size.width - pixel, height: size.height - pixel)
        func snap(_ v: CGFloat) -> CGFloat { (v / pixel).rounded() * pixel }
        let left = leading.map(snap) ?? 0, right = trailing.map { snap(paper.width - $0) } ?? paper.width
        var out: [TagDrawing.Mark] = []
        func piece(_ x0: CGFloat, _ x1: CGFloat, first: Bool, last: Bool, fill: Color) -> TicketPiece {
            let cut = TicketPiece.cell(CGSize(width: x1 - x0, height: paper.height), radius: radius, first: first, last: last)
            let move = CGAffineTransform(translationX: x0, y: 0)
            out.append(.init(name: "side", path: cut.outline().applying(move.translatedBy(x: last ? pixel : 0, y: pixel)), color: inks.side))
            out.append(.init(name: "paper", path: cut.outline().applying(move), color: fill))
            out.append(.init(name: "edge", path: cut.outline(inset: pixel / 2, open: true).applying(move), color: inks.edge, line: StrokeStyle(lineWidth: pixel)))
            return cut
        }
        if leading != nil { _ = piece(0, left, first: true, last: false, fill: inks.stub) }
        let body = piece(left, right, first: leading == nil, last: trailing == nil, fill: picked ? inks.picked : inks.paper)
        if trailing != nil { _ = piece(right, paper.width, first: false, last: true, fill: inks.stub) }
        if framed {
            out.append(.init(name: "frame", path: body.outline(inset: TicketPiece.frameInset + pixel).applying(CGAffineTransform(translationX: left, y: 0)),
                             color: focused ? inks.focus : inks.frame, line: StrokeStyle(lineWidth: pixel * 2, lineJoin: .round)))
        }
        if ruled {
            let y = snap(size.height * 0.8)
            out.append(.init(name: "rule", path: Path { $0.move(to: CGPoint(x: left + 12, y: y)); $0.addLine(to: CGPoint(x: right - 10, y: y)) },
                             color: focused ? inks.focus : inks.rule, line: StrokeStyle(lineWidth: pixel * (focused ? 3 : 2), lineCap: .round)))
        }
        for x in [leading.map { _ in left }, trailing.map { _ in right }].compactMap({ $0 }) {
            out.append(.init(name: "tear", path: TicketTear.column(x: x, height: paper.height), color: inks.tear, line: StrokeStyle(lineWidth: pixel * 2)))
        }
        return out
    }
}

/// 一枚圆纸片，下沿露出一道厚度。`ring`：里面再套一道细环，像邮戳的双圈，只给盖下去就算数的按钮（“+”、完成）。
struct DiscDrawing: PaperDrawing, Equatable {
    /// 圆的直径；厚度在它下面。
    let diameter: CGFloat
    let thickness: CGFloat
    /// 按下去：贴着台面，看不见厚度。
    var pressed = false
    var ring: CGFloat? = nil
    let inks: PaperInks
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let face = CGRect(x: (size.width - diameter) / 2, y: (size.height - diameter) / 2 + (pressed ? thickness : 0), width: diameter, height: diameter)
        var out: [TagDrawing.Mark] = []
        if !pressed { out.append(.init(name: "side", path: Path(ellipseIn: face.offsetBy(dx: 0, dy: thickness)), color: inks.side)) }
        out.append(.init(name: "paper", path: Path(ellipseIn: face), color: inks.paper))
        out.append(.init(name: "edge", path: Path(ellipseIn: face.insetBy(dx: pixel / 2, dy: pixel / 2)), color: inks.edge, line: StrokeStyle(lineWidth: pixel)))
        if let ring { out.append(.init(name: "ring", path: Path(ellipseIn: face.insetBy(dx: ring, dy: ring)), color: inks.frame, line: StrokeStyle(lineWidth: max(1, pixel * 3)))) }
        return out
    }
}

// MARK: 票条上的一格

/// 票条（分段）上的一格。选中的那格被撕起一点：抬高两点，底下露出一道深的纸边；按下时沉下去一点。
struct TicketCellStyle: ButtonStyle {
    var selected = false
    var first = true
    var last = true
    var radius: CGFloat = 10

    static let lift: CGFloat = 2, sink: CGFloat = 1

    func makeBody(configuration: Configuration) -> some View {
        TicketCell(selected: selected, pressed: configuration.isPressed, first: first, last: last, radius: radius) { configuration.label }
    }
}

struct TicketCell<Label: View>: View {
    let selected: Bool
    var pressed = false
    var first = true
    var last = true
    var radius: CGFloat = 10
    @ViewBuilder let label: Label
    @Paper private var paper
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let inks = paper(), pixel = paper.pixel
        let lift = (selected ? TicketCellStyle.lift : 0) - (pressed ? TicketCellStyle.sink : 0)
        func layer(_ layer: CellDrawing.Layer) -> some View {
            PaperCanvas(drawing: CellDrawing(layer: layer, first: first, last: last, radius: radius, inks: inks, pixel: pixel)).equatable()
        }
        return label
            .offset(y: -lift)
            .background {
                ZStack {
                    // 沉到台面上时侧面跟着纸一起走，看不见。
                    layer(.under(lift > 0 ? inks.gap : inks.side))
                        .offset(x: last && lift >= 0 ? pixel : 0, y: lift >= 0 ? pixel : -lift)
                    layer(.face).offset(y: -lift)
                    layer(.picked).offset(y: -lift).opacity(selected ? 1 : 0)
                }
            }
            .overlay(alignment: .trailing) {
                if !last { PaperCanvas(drawing: TearDrawing(color: inks.tear, pixel: pixel)).equatable().frame(width: 2).offset(x: 1) }
            }
            .contentShape(.rect)
            .animation(reduceMotion ? nil : .ticket, value: lift)
            .animation(reduceMotion ? nil : .ticket, value: selected)
            // 撕起来的那格压在旁边的格上面。
            .zIndex(selected ? 1 : 0)
    }
}

extension Animation {
    /// 票条上的一格抬起、落回。
    static let ticket = Animation.spring(response: 0.22, dampingFraction: 0.78)
}
