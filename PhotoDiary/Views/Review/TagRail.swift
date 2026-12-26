import SwiftUI

// 回顾页的“标签”：柜台后面挂着的一排行李签。一根钉在墙上的横杆，荷札竖着系在上面；写得越多线放得越长、签也越大。
// 名字竖着写，撕线下面的票根是篇数。

// MARK: 尺寸

nonisolated struct TagRailLayout: Equatable {
    /// 每枚几篇，按挂的顺序。
    let counts: [Int]
    /// 一屏多宽：放得下时签匀开，放不下就横着滑。
    var room: CGFloat = 0
    var type: CGFloat = 1
    /// iPad 上杆长：签之间可以多匀开一些，不都挤在左边。
    var loose = false

    static let rod: CGFloat = 4, rodY: CGFloat = 9
    /// 第一枚的左边和节标题对齐。
    static let margin: CGFloat = 20
    /// 按下时往下坠多少。
    static let drop: CGFloat = 1.5
    /// 签自己歪多少度，不超过这么多。
    static let lean: Double = 2

    /// 和最多的比，占几成。都写得很少时谁也不算多。
    func weight(_ count: Int) -> CGFloat { min(CGFloat(count) / CGFloat(max(counts.max() ?? 0, 4)), 1) }
    func scale(_ count: Int) -> CGFloat { (0.86 + 0.3 * weight(count)) * type }
    /// 挂起来以后的一枚：高的一边是荷札的长。
    func tag(_ count: Int) -> CGSize { CGSize(width: (45 * scale(count)).rounded(), height: (98 * scale(count)).rounded()) }
    /// 签的顶端离杆的中线多远。
    func string(_ count: Int) -> CGFloat { (10 + 14 * weight(count)) * type }

    private var tagsWidth: CGFloat { counts.reduce(0) { $0 + tag($1).width } }
    /// 签和签的间隔都一样：正好排满时最后一枚的右边对着“全部”，只有几枚时不硬拉开。
    var gap: CGFloat {
        guard counts.count > 1 else { return 0 }
        return min(max((room - Self.margin * 2 - tagsWidth) / CGFloat(counts.count - 1), 15 * type), (loose ? 48 : 26) * type)
    }
    var size: CGSize {
        let width = Self.margin * 2 + tagsWidth + gap * CGFloat(max(counts.count - 1, 0))
        // 只到最长的那枚：下面留的是歪着的一角和影子。
        return CGSize(width: max(width, room), height: (counts.map { Self.rodY + string($0) + tag($0).height }.max() ?? 0) + 4)
    }

    // MARK: 一枚上的字，坐标从签的左上角算

    /// 票根多高，上面写篇数。
    func stub(_ count: Int) -> CGFloat { 27 * scale(count) }
    /// 写名字的地方：孔下面、撕线上面，印的细框里面。
    func name(_ count: Int) -> CGRect {
        let tag = tag(count), k = scale(count), top = TagShape.holeX(tag.width) + TagShape.patchRadius(tag.width) + 4 * k
        return CGRect(x: 5 * k, y: top, width: tag.width - 10 * k, height: tag.height - stub(count) - top - 4 * k)
    }

    /// 汉字、假名、谚文竖着一个个写；带别的文字的整行转过来。
    static func stands(_ name: String) -> Bool {
        !name.isEmpty && name.unicodeScalars.allSatisfy {
            switch $0.value { case 0x3000...0x30FF, 0x3400...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0x20000...0x3FFFF: true; default: false }
        }
    }
    /// 四个字以上分两行，从右往左读；最多写八个。
    static func columns(_ name: String) -> [String] {
        guard name.count > 4 else { return [name] }
        let shown = name.count > 8 ? name.prefix(7) + "…" : Substring(name), half = (shown.count + 1) / 2
        return [String(shown.prefix(half)), String(shown.dropFirst(half))]
    }
    /// 竖着写的字多大、一个字占多高。
    static let line: CGFloat = 1.12
    func letter(_ name: String, count: Int) -> CGFloat {
        let columns = Self.columns(name), box = self.name(count)
        return min(18 * scale(count), box.height / (CGFloat(max(columns[0].count, 1)) * Self.line), box.width / (CGFloat(columns.count) * 1.08))
    }
    /// 长音、省略号这些横着的，竖写时跟着转。
    static func turns(_ letter: Character) -> Bool { "ー〜～…—".contains(letter) }  // lint:allow 竖排时要转向的符号，不是界面文字
}

// MARK: 画法

/// 横杆和两头钉在墙上的托架。
struct TagRodDrawing: PaperDrawing, Equatable {
    let rod: Color, shade: Color
    let inks: PaperInks
    let pixel: CGFloat

    static let plate = CGSize(width: 7, height: 18)
    static let inset: CGFloat = 9

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let y = TagRailLayout.rodY, half = TagRailLayout.rod / 2, plate = Self.plate, ends = Self.inset + plate.width / 2
        let bar = CGRect(x: ends, y: y - half, width: max(size.width - ends * 2, 0), height: half * 2)
        var out: [TagDrawing.Mark] = [.init(name: "rod", path: Path(bar), color: rod),
                                      .init(name: "rod.shade", path: Path(CGRect(x: bar.minX, y: bar.maxY - 1, width: bar.width, height: 1)), color: shade)]
        for x in [Self.inset, size.width - Self.inset - plate.width] {
            let box = CGRect(x: x, y: y - plate.height / 2, width: plate.width, height: plate.height), path = Path(roundedRect: box, cornerRadius: 2)
            out.append(.init(name: "plate", path: path, color: inks.stub))
            out.append(.init(name: "plate.line", path: path, color: inks.ink, line: StrokeStyle(lineWidth: pixel * 2)))
            for nail in [box.minY + 4, box.maxY - 4] {
                out.append(.init(name: "nail", path: Path(ellipseIn: CGRect(x: box.midX - 1.1, y: nail - 1.1, width: 2.2, height: 2.2)), color: inks.ink))
            }
        }
        return out
    }
}

/// 一根线：在杆上绕两圈，杆下打一个小结，两股穿过孔。
struct TagStringDrawing: PaperDrawing, Equatable {
    /// 杆的中线到孔。
    let length: CGFloat
    let unit: CGFloat
    let color: Color
    static let width: CGFloat = 20, above: CGFloat = 4

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let x = size.width / 2, rod = Self.above, half = TagRailLayout.rod / 2, hole = CGPoint(x: x, y: rod + length), knot = CGPoint(x: x, y: rod + half + 2.4)
        let thin = StrokeStyle(lineWidth: max(1.1 * unit, 1), lineCap: .round, lineJoin: .round)
        let turns = Path { p in
            for dx in [-1.5, 1.5] as [CGFloat] {
                p.move(to: CGPoint(x: x + dx + 0.5, y: rod - half - 0.4))
                p.addLine(to: CGPoint(x: x + dx - 0.5, y: rod + half + 0.4))
            }
        }
        let strands = Path { p in
            for side in [-1, 1] as [CGFloat] {
                p.move(to: knot)
                p.addQuadCurve(to: hole, control: CGPoint(x: x + side * 3.6 * unit, y: (knot.y + hole.y) / 2))
            }
        }
        let ends = Path { p in
            p.move(to: knot); p.addLine(to: CGPoint(x: knot.x - 4.6, y: knot.y + 2.6))
            p.move(to: knot); p.addLine(to: CGPoint(x: knot.x + 4.2, y: knot.y + 3.4))
        }
        return [.init(name: "strands", path: strands, color: color, line: thin), .init(name: "ends", path: ends, color: color, line: thin),
                .init(name: "turns", path: turns, color: color, line: StrokeStyle(lineWidth: 1.6, lineCap: .round)),
                .init(name: "knot", path: Path(ellipseIn: CGRect(x: knot.x - 2, y: knot.y - 1.7, width: 4, height: 3.4)), color: color)]
    }
}

/// 竖着挂的荷札纸：和别处的荷札是同一份画法，沿对角线翻过来，尖头朝上。
private struct HangingTagPaper: View, Equatable {
    let shape: TagShape
    let inks: TagInks

    var body: some View {
        Canvas { context, _ in
            var context = context
            context.concatenate(CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
            TagDrawing(shape: shape, inks: inks, part: .stub).draw(in: context)
            TagDrawing(shape: shape, inks: inks, part: .face).draw(in: context)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: 一排

struct TagRail: View {
    let tags: [DiaryStore.TagCount]
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Environment(\.reviewGrowth) private var growth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 每次滚到眼前轻轻晃一次：数第几次。
    @State private var swings = 0

    var body: some View {
        // 高度和屏宽无关，先定下来。
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                HangingTags(tags: tags, room: proxy.size.width, swings: swings)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            // 签的投影不被滚动区域裁掉。
            .scrollClipDisabled()
        }
        .frame(height: TagRailLayout(counts: tags.map(\.count), type: CardType.scale(type) * growth).size.height)
        .onScrollVisibilityChange(threshold: 0.6) { if $0, !reduceMotion { swings += 1 } }
    }
}

/// 杆和挂在上面的签。
struct HangingTags: View {
    let tags: [DiaryStore.TagCount]
    let room: CGFloat
    var swings = 0
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Environment(\.reviewGrowth) private var growth
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme

    /// 米色的杆，深色下暗一档，不刺眼。
    private static func rod(dark: Bool) -> Color { dark ? Color(red: 0.70, green: 0.65, blue: 0.55) : Color(red: 0.89, green: 0.83, blue: 0.71) }
    private static func shade(dark: Bool) -> Color { dark ? Color(red: 0.38, green: 0.34, blue: 0.27) : Color(red: 0.55, green: 0.48, blue: 0.36) }

    var body: some View {
        let layout = TagRailLayout(counts: tags.map(\.count), room: room, type: CardType.scale(type) * growth, loose: growth > 1), dark = scheme == .dark
        HStack(alignment: .top, spacing: layout.gap) {
            ForEach(tags, id: \.name) { tag in
                NavigationLink(value: Route.tag(tag.name)) { HangingTag(tag: tag, layout: layout, swings: swings) }
                    .buttonStyle(HangingTagPress())
            }
        }
        .padding(.horizontal, TagRailLayout.margin)
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .background {
            PaperCanvas(drawing: TagRodDrawing(rod: Self.rod(dark: dark), shade: Self.shade(dark: dark), inks: stock(), pixel: stock.pixel)).equatable()
                .cardShadow(dark: dark)
        }
    }
}

/// 按下：只告诉那一枚，坠多少由它自己画，线头还系在杆上。减少动态效果时只变淡。
private struct HangingTagPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .environment(\.cardPressed, down && !reduceMotion)
            .opacity(down && reduceMotion ? 0.75 : 1)
            .animation(down ? nil : .ticket, value: down)
    }
}

// MARK: 一枚

private struct HangingTag: View {
    let tag: DiaryStore.TagCount
    let layout: TagRailLayout
    let swings: Int

    var body: some View {
        let top = TagRailLayout.rodY, height = top + layout.string(tag.count) + layout.tag(tag.count).height
        let lean = CardLean.value(tag.name) * TagRailLayout.lean, anchor = UnitPoint(x: 0.5, y: top / height)
        HangingTagBody(tag: tag, layout: layout)
        // 挂着的东西不会都一样正：每个名字歪的方向是固定的。滚到眼前时轻轻晃两下。
        .keyframeAnimator(initialValue: 0.0, trigger: swings) { content, swing in
            content.rotationEffect(.degrees(lean + swing), anchor: anchor)
        } keyframes: { _ in
            let side = lean < 0 ? -1.0 : 1
            CubicKeyframe(2.6 * side, duration: 0.24)
            CubicKeyframe(-1.7 * side, duration: 0.36)
            CubicKeyframe(0.8 * side, duration: 0.36)
            CubicKeyframe(0, duration: 0.4)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Spoken.tag(tag.name))，\(tag.count) 篇"))
    }
}

private struct HangingTagBody: View {
    let tag: DiaryStore.TagCount
    let layout: TagRailLayout
    @Paper private var stock
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.cardPressed) private var pressed

    var body: some View {
        let count = tag.count, size = layout.tag(count), k = layout.scale(count), string = layout.string(count), dark = scheme == .dark
        let inks = TagInks(brand: brand, dark: dark, high: contrast == .increased, selected: false, onPhoto: false)
        let box = layout.name(count), stub = layout.stub(count)
        ZStack(alignment: .topLeading) {
            // 荷札的长宽是横着量的。
            HangingTagPaper(shape: TagShape(size: CGSize(width: size.height, height: size.width), tear: size.height - stub, scale: 1 / stock.pixel), inks: inks).equatable()
                .frame(width: size.width, height: size.height)
                .cardShadow(dark: dark, pressed: pressed)
            HangingName(name: tag.name, letter: layout.letter(tag.name, count: count), room: box.size)
                .foregroundStyle(inks.name)
                .offset(x: box.minX, y: box.minY)
            Text(verbatim: "\(count)")
                .font(.system(size: 16 * k, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(stock().ink)
                .lineLimit(1).minimumScaleFactor(0.4)
                .frame(width: size.width - 8 * k, height: stub)
                .offset(x: 4 * k, y: size.height - stub)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .offset(y: pressed ? TagRailLayout.drop : 0)
        .padding(.top, TagRailLayout.rodY + string)
        .overlay(alignment: .top) {
            let length = string + TagShape.holeX(size.width) + (pressed ? TagRailLayout.drop : 0)
            PaperCanvas(drawing: TagStringDrawing(length: length, unit: k, color: inks.thread)).equatable()
                .frame(width: TagStringDrawing.width, height: length + TagStringDrawing.above * 2)
                .offset(y: TagRailLayout.rodY - TagStringDrawing.above)
        }
    }
}

/// 签上的名字：能竖写的竖写，长的分两行从右往左；别的文字顺着签转过来，长的在空格处折成两行。
private struct HangingName: View {
    let name: String
    let letter: CGFloat
    let room: CGSize

    var body: some View {
        if TagRailLayout.stands(name) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(TagRailLayout.columns(name).enumerated().reversed()), id: \.offset) { _, column in
                    VStack(spacing: 0) {
                        ForEach(Array(column.enumerated()), id: \.offset) { _, character in
                            Text(verbatim: String(character))
                                .font(.system(size: letter, weight: .semibold))
                                .fixedSize()
                                .rotationEffect(.degrees(TagRailLayout.turns(character) ? 90 : 0))
                                .frame(width: letter * 1.08, height: letter * TagRailLayout.line)
                        }
                    }
                }
            }
            .frame(width: room.width, height: room.height)
        } else {
            let lines = Self.lines(name), size = Self.fit(lines, in: room)
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { Text(verbatim: $1).font(.system(size: size, weight: .semibold)).lineLimit(1) }
            }
            .frame(width: room.height, height: room.width)
            .rotationEffect(.degrees(90))
            .frame(width: room.width, height: room.height)
        }
    }

    /// 在最靠中间的空格处折成两行，不把一个词拆开。
    private static func lines(_ name: String) -> [String] {
        let words = name.split(separator: " ").map(String.init)
        guard words.count > 1, name.count > 8 else { return [name] }
        let halves = (1..<words.count).map { [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")] }
        return halves.min { max($0[0].count, $0[1].count) < max($1[0].count, $1[1].count) }!
    }
    /// 最长的一行写得下的字号；太小就不再缩，末尾省略。
    private static func fit(_ lines: [String], in room: CGSize) -> CGFloat {
        let full = room.width * (lines.count > 1 ? 0.38 : 0.44), font = UIFont.systemFont(ofSize: full, weight: .semibold)
        let widest = lines.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return widest > room.height ? max(full * room.height / widest * 0.98, room.width * 0.22) : full
    }
}
