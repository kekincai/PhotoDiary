import SwiftUI

// 零散的纸件：一页里最主要的那枚按钮、文字按钮、浮在内容上的小纸条、读取进度。
// 画法和 Paper.swift 是一套：平涂、有厚度、印细框，没有玻璃、模糊和投影。

// MARK: 主按钮

/// 一页里最主要的动作：一张厚纸，平涂主题色，里面印一道细框；按下去沉一点，下沿的厚度看不见了。
/// `filled` 为假是一张白纸，给压在深色照片上、又不是主题色的地方（一年回顾的分享）。
struct PaperPrimaryStyle: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, filled: filled) }

    private struct Face: View {
        let configuration: Configuration
        let filled: Bool
        @Environment(\.isEnabled) private var enabled
        @Paper private var paper

        var body: some View {
            let inks = paper(filled: filled && enabled), down = configuration.isPressed
            configuration.label
                .foregroundStyle(enabled ? inks.ink : Color.meta)
                .offset(y: down ? PlateDrawing.depth : 0)
                .background { PaperCanvas(drawing: PlateDrawing(pressed: down, inks: inks, pixel: paper.pixel)).equatable() }
                .contentShape(.rect)
                .animation(down ? nil : .ticket, value: down)
        }
    }
}

extension ButtonStyle where Self == PaperPrimaryStyle {
    static var paperPrimary: PaperPrimaryStyle { PaperPrimaryStyle() }
}

/// 主按钮的纸：比单子厚，右沿、下沿露出整一点的侧面。
struct PlateDrawing: PaperDrawing, Equatable {
    static let depth: CGFloat = 1
    var radius: CGFloat = 10
    var pressed = false
    let inks: PaperInks
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let cut = TicketPiece.cell(CGSize(width: size.width - Self.depth, height: size.height - Self.depth), radius: radius)
        let face = CGAffineTransform(translationX: 0, y: pressed ? Self.depth : 0)
        return [.init(name: "side", path: cut.outline().applying(CGAffineTransform(translationX: Self.depth, y: Self.depth)), color: inks.side),
                .init(name: "paper", path: cut.outline().applying(face), color: inks.paper),
                .init(name: "edge", path: cut.outline(inset: pixel / 2).applying(face), color: inks.edge, line: StrokeStyle(lineWidth: pixel)),
                .init(name: "frame", path: cut.outline(inset: TicketPiece.frameInset + pixel).applying(face), color: inks.frame, line: StrokeStyle(lineWidth: pixel * 3, lineJoin: .round))]
    }
}

// MARK: 文字按钮

/// 只有几个字的按钮：墨色的字，下面一道主题色的细线，像单据上划了线的一栏。按下变淡。
struct PaperTextStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @Environment(\.brand) private var brand
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .foregroundStyle(enabled ? Color.ink : Color.meta)
                .padding(.bottom, 3)
                .overlay(alignment: .bottom) { Rectangle().fill(enabled ? brand : Color.hairline).frame(height: 1) }
                .opacity(configuration.isPressed ? 0.45 : 1)
                // 字小，手指够得着的地方要大一圈，不占排版。
                .contentShape(Rectangle().inset(by: -12))
                .animation(configuration.isPressed ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == PaperTextStyle {
    static var paperText: PaperTextStyle { PaperTextStyle() }
}

// MARK: 小纸条

/// 浮在照片、地图上的一小条字。`paper` 是一张纸，有边有厚度；`ink` 是盖在照片上的一块墨，给密密麻麻的角标。
enum PaperChip {
    case paper, ink

    /// 墨底要多实：再淡的话，压在白的照片上白字的对比度不到 4.5。
    static func inkOpacity(high: Bool) -> Double { high ? 0.85 : 0.66 }
    static let inkColor = Color(UIColor(Color.ink).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)))
}

extension View {
    /// 垫一张小纸条，字的颜色跟着底走。`framed`：高一点的纸条里再印一道细框。
    func paperChip(_ kind: PaperChip = .paper, radius: CGFloat = 5, framed: Bool = false) -> some View {
        modifier(ChipSheet(kind: kind, radius: radius, framed: framed))
    }
}

private struct ChipSheet: ViewModifier {
    let kind: PaperChip, radius: CGFloat, framed: Bool
    @Paper private var paper

    func body(content: Content) -> some View {
        switch kind {
        case .paper:
            content
                .foregroundStyle(Color.ink)
                .background { PaperCanvas(drawing: SlipDrawing(radius: radius, framed: framed, inks: paper(), pixel: paper.pixel)).equatable() }
        case .ink:
            content
                .foregroundStyle(.white)
                .background(PaperChip.inkColor.opacity(PaperChip.inkOpacity(high: paper.high)), in: .rect(cornerRadius: radius))
        }
    }
}

// MARK: 进度

/// 读到哪儿了：纸上压出来的一道槽，走过的平涂主题色，前端是一轮小小的圆；没走到的地方隔一段一个空着的点，
/// 和一年回顾顶上那排小日是一个意思。
struct PaperProgress: View {
    /// 0…1
    let value: Double

    var body: some View {
        ProgressGroove(value: min(max(value, 0), 1))
            .frame(height: ProgressDrawing.height)
            .accessibilityElement(children: .ignore)
            .accessibilityValue(Self.spoken(value))
            .accessibilityAddTraits(.updatesFrequently)
    }

    static func spoken(_ value: Double) -> Text { Text(min(max(value, 0), 1), format: .percent.precision(.fractionLength(0)).locale(.app)) }
}

/// 往前走的时候每一帧重画这一条。
private struct ProgressGroove: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    @Paper private var paper

    var body: some View {
        PaperCanvas(drawing: ProgressDrawing(value: value, fill: paper.brand, inks: paper(), pixel: paper.pixel)).equatable()
    }
}

struct ProgressDrawing: PaperDrawing, Equatable {
    static let height: CGFloat = 14
    private static let groove: CGFloat = 8, bar: CGFloat = 4, sun: CGFloat = 12, dot: CGFloat = 2, pitch: CGFloat = 16

    let value: Double
    let fill: Color
    let inks: PaperInks
    let pixel: CGFloat

    /// 前端那轮圆的圆心：两头都整个留在槽里。
    static func front(_ value: Double, width: CGFloat) -> CGFloat { sun / 2 + (width - sun) * value }

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let y = size.height / 2, x = Self.front(value, width: size.width)
        func bar(_ rect: CGRect) -> Path { Path(roundedRect: rect, cornerRadius: rect.height / 2) }
        let slot = CGRect(x: 0, y: y - Self.groove / 2, width: size.width, height: Self.groove)
        // 凹下去的：上沿内侧是深的一线，下沿内侧露出槽底的纸。
        var out: [TagDrawing.Mark] = [.init(name: "shade", path: bar(slot), color: inks.gap),
                                      .init(name: "groove", path: bar(CGRect(x: pixel, y: slot.minY + 1, width: slot.width - pixel * 2, height: slot.height - 1 - pixel)), color: inks.stub)]
        let dots = Path { path in
            for at in stride(from: size.width - Self.sun / 2, to: x + Self.sun, by: -Self.pitch) {
                path.addEllipse(in: CGRect(x: at - Self.dot / 2, y: y - Self.dot / 2, width: Self.dot, height: Self.dot))
            }
        }
        out.append(.init(name: "dots", path: dots, color: inks.rule))
        let left = (Self.groove - Self.bar) / 2
        if x > left + Self.bar { out.append(.init(name: "bar", path: bar(CGRect(x: left, y: y - Self.bar / 2, width: x - left, height: Self.bar)), color: fill)) }
        let sun = CGRect(x: x - Self.sun / 2, y: y - Self.sun / 2, width: Self.sun, height: Self.sun)
        // 圆外面留一圈纸色，和槽、和条都分得开。
        out.append(.init(name: "rim", path: Path(ellipseIn: sun), color: inks.paper))
        out.append(.init(name: "sun", path: Path(ellipseIn: sun.insetBy(dx: 1.5, dy: 1.5)), color: fill))
        return out
    }
}
