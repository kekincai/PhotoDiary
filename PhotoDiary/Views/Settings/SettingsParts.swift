import SwiftUI

// 设置和它的三个子页共用的件。设置页是一间邮局的大厅：一排编了号的窗口，每个窗口下面压着一张单据，
// 单据上左边印着栏目，右边是填写的格子。全是自己画的，不用系统的表单、开关、菜单和滚轮。
// 样张、主题色的一版票、取件时间牌、页尾的日戳在 SettingsStationery.swift。

// MARK: 页和单据

/// 四页共用的尺寸。
enum SettingsMetrics {
    /// 格子里的字到格线。
    static let inset: CGFloat = 12
    static let rowHeight: CGFloat = 48
    static let cardRadius: CGFloat = 3
    /// 表格线的粗细：半点，凑成整数个像素，不然一条深一条浅。
    static var rule: CGFloat {
        let scale = max(UITraitCollection.current.displayScale, 1)
        return (0.5 * scale).rounded(.up) / scale
    }
    /// 宽屏上单据最宽这么多，居中。
    static let maxWidth: CGFloat = 640
    /// 一页够这么宽（iPad 上横着时那张大表单）就分左右两栏，中间隔这么多。
    static let spreadWidth: CGFloat = 840
    static let gutter: CGFloat = 24
    /// 栏目格的宽度，按界面语言最长的词定，跟着字号放大。放不下的行名折成两行，不截断。
    static var column: CGFloat {
        switch AppLanguage.current {
        case .japanese: 126
        case .english: 118
        default: 112
        }
    }
}

extension Color {
    /// 单据上印的格线和外框；“增强对比度”时加深。
    static let formRule: Color = {
        let base = UIColor(Color.ink)
        return Color(UIColor { @Sendable trait in
            base.resolvedColor(with: trait).withAlphaComponent(trait.accessibilityContrast == .high ? 0.45 : 0.18)
        })
    }()
}

/// 一页：纸色底上从上到下几张单据。顶栏那条纸由用它的地方加：首页是 `paperBar`，子页的 `paperBackButton` 里就带着。
struct SettingsPage<Content: View>: View {
    var spacing: CGFloat = Metrics.Spacing.xl
    var top: CGFloat = Metrics.Spacing.l
    var maxWidth: CGFloat = SettingsMetrics.maxWidth
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content }
                .frame(maxWidth: maxWidth)
                .padding(.horizontal, Metrics.page)
                .padding(.top, top)
                .padding(.bottom, Metrics.Spacing.xxl)
                .frame(maxWidth: .infinity)
        }
        .background(Color.canvas)
    }
}

/// 分两栏的一页，设置和它的三个子页都是：够宽（iPad 上横着时那张大表单）左右并排，一眼看全，不用滚；
/// 窄的时候左栏在上、右栏接在下面，就是手机上那一列。两种排法是同一棵视图：转屏时展开着的行、打到一半的字都还在。
/// 两个闭包拿到的是这一页现在分没分栏：页尾的日戳这类东西，分栏时跟左栏，不分时放最后。
struct SettingsSpread<Leading: View, Trailing: View>: View {
    var spacing: CGFloat = Metrics.Spacing.xl
    var top: CGFloat = Metrics.Spacing.l
    /// 右栏没有东西的时候传 false：不分栏，一列居中。
    var splits = true
    @ViewBuilder let leading: (_ wide: Bool) -> Leading
    @ViewBuilder let trailing: (_ wide: Bool) -> Trailing
    @State private var width: CGFloat = 0

    var body: some View {
        let wide = splits && width >= SettingsMetrics.spreadWidth
        SettingsPage(spacing: 0, top: top, maxWidth: wide ? SettingsMetrics.maxWidth * 2 + SettingsMetrics.gutter : SettingsMetrics.maxWidth) {
            SpreadColumns(wide: wide, gap: wide ? SettingsMetrics.gutter : spacing) {
                VStack(alignment: .leading, spacing: spacing) { leading(wide) }
                VStack(alignment: .leading, spacing: spacing) { trailing(wide) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// 两栏的摆法。并排时两栏一样宽、顶对齐：栏里的东西再宽也撑不动栏（说明格式页的明信片是按栏宽画的，栏跟着它变宽就没完了）。
/// 不并排时上下接着排，空的那一栏不占间距。
private struct SpreadColumns: Layout {
    var wide: Bool
    var gap: CGFloat

    private func column(_ width: CGFloat) -> CGFloat { wide ? max((width - gap) / 2, 0) : width }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: column(width), height: nil)).height }
        let filled = heights.filter { $0 > 0 }
        let height = wide ? heights.max() ?? 0 : filled.reduce(0, +) + gap * CGFloat(max(filled.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = column(bounds.width)
        var x = bounds.minX, y = bounds.minY
        for subview in subviews {
            let size = ProposedViewSize(width: column, height: nil)
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: size)
            if wide {
                x += column + gap
            } else {
                let height = subview.sizeThatFits(size).height
                if height > 0 { y += height + gap }
            }
        }
    }
}

extension ContainerValues {
    /// 这一项和上一项是一件事（展开出来的内容）：中间不画线。
    @Entry var joinsPreviousRow = false
}

extension View {
    func joinsPreviousRow() -> some View { containerValue(\.joinsPreviousRow, true) }
}

/// 一组：标题、一张单据、单据下面的小字。行与行之间一道通栏的格线。
/// 设置主页的组是编了号的窗口（`window`），号牌挂在单据的上沿；子页只有标题。
struct SettingsCard<Content: View>: View {
    var window: Int? = nil
    var title: Text? = nil
    var footer: Text? = nil
    var fill: Color = .paperCard
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Group {
                    if let window {
                        WindowSign(number: window, title: title)
                    } else {
                        SettingsHeader(title: title).padding(.bottom, Metrics.Spacing.s)
                    }
                }
                .padding(.horizontal, SettingsMetrics.inset)
                .accessibilityAddTraits(.isHeader)
                // 号牌压在单据上面。
                .zIndex(1)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id, !row.containerValues.joinsPreviousRow {
                            Color.formRule.frame(height: SettingsMetrics.rule)
                        }
                        row
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .background(fill)
            .clipShape(.rect(cornerRadius: SettingsMetrics.cardRadius))
            .overlay {
                RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius)
                    .strokeBorder(Color.formRule, lineWidth: SettingsMetrics.rule)
                    .allowsHitTesting(false)
            }
            if let footer {
                footer
                    .font(.footnote)
                    .foregroundStyle(Color.meta)
                    .padding(.horizontal, SettingsMetrics.inset)
                    .padding(.top, Metrics.Spacing.s)
            }
        }
    }
}

/// 子页的分组标题。
struct SettingsHeader: View {
    let title: Text

    var body: some View {
        title
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.inkSecondary)
            .textCase(nil)
    }
}

/// 窗口号牌：一块藏青的搪瓷小牌，下沿压着单据，右边是这个窗口办什么。旁白只读名字。
struct WindowSign: View {
    let number: Int
    let title: Text
    @ScaledMetric(relativeTo: .subheadline) private var scale: CGFloat = 1

    /// 牌子压进单据多少。
    static let overlap: CGFloat = 6

    var body: some View {
        HStack(alignment: .center, spacing: Metrics.Spacing.s) {
            Text(verbatim: "\(number)")
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(Color.paperCard)
                .frame(width: 24 * scale, height: 26 * scale)
                .background(Color.ink, in: .rect(cornerRadius: SettingsMetrics.cardRadius))
                .overlay {
                    // 搪瓷牌里面一圈细白线。
                    RoundedRectangle(cornerRadius: 1.5)
                        .strokeBorder(Color.paperCard.opacity(0.55), lineWidth: 0.5)
                        .padding(2)
                }
                .accessibilityHidden(true)
            title
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.ink)
                .padding(.bottom, Self.overlap)
        }
        .padding(.bottom, -Self.overlap)
    }
}

// MARK: 行

extension Font {
    /// 填写格里带数字的值：圆体、等宽的数字，和时间牌一样。
    static var formNumber: Font { .system(.body, design: .rounded).monospacedDigit() }
}

/// 单据上的一行：左边栏目格，一道竖线，右边填写格，行尾是说明动作的小符号。辅助功能的大字号下改成上下排。
struct FormCells<Label: View, Value: View, Trailing: View>: View {
    @ViewBuilder let label: Label
    @ViewBuilder let value: Value
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.formPressed) private var pressed
    @ScaledMetric(relativeTo: .subheadline) private var scale: CGFloat = 1

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                fields {
                    VStack(alignment: .leading, spacing: Metrics.Spacing.xs) {
                        name
                        content
                    }
                }
            } else {
                HStack(spacing: 0) {
                    // 栏目空着的行（展开出来的内容），这一格也留着，竖线不挪。
                    ZStack(alignment: .leading) {
                        Color.clear.frame(height: 0)
                        name
                    }
                    .padding(.leading, SettingsMetrics.inset)
                    .padding(.trailing, 6)
                    .padding(.vertical, Metrics.Spacing.s)
                    .frame(width: SettingsMetrics.column * scale, alignment: .leading)
                    Color.formRule.frame(width: SettingsMetrics.rule)
                    fields { content }
                }
                // 竖线和这一行一样高。
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(.rect)
    }

    private var name: some View {
        label
            .font(.subheadline)
            .foregroundStyle(Color.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var content: some View {
        value
            .font(.body)
            .foregroundStyle(Color.ink)
    }

    /// 填写格：按下时轻轻变暗。
    private func fields(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: Metrics.Spacing.s) {
            // 没有值的行，这一格也占满，行尾的符号还在最右边。
            ZStack(alignment: .leading) {
                Color.clear.frame(height: 0)
                content()
            }
            trailing
        }
        .padding(.horizontal, SettingsMetrics.inset)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: SettingsMetrics.rowHeight, maxHeight: .infinity)
        .background(pressed ? Color.tile : .clear)
    }
}

extension FormCells where Trailing == EmptyView {
    init(@ViewBuilder label: () -> Label, @ViewBuilder value: () -> Value) {
        self.init(label: label, value: value) { EmptyView() }
    }
}

extension EnvironmentValues {
    /// 这一行正按着。
    @Entry var formPressed = false
}

/// 整行可点，按下时只有填写格变暗。
struct FormRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .environment(\.formPressed, configuration.isPressed)
    }
}

extension ButtonStyle where Self == FormRowStyle {
    static var formRow: FormRowStyle { FormRowStyle() }
}

/// 最常见的一行：栏目名、值、行尾的符号。
struct SettingsRow<Value: View>: View {
    let title: Text
    var symbol: String? = nil
    /// 这一行的事正在做：行尾的符号转起来。
    var working = false
    @ViewBuilder let value: Value

    var body: some View {
        FormCells { title } value: { value } trailing: {
            if working {
                InkSpinner(.small, color: .meta).accessibilityHidden(true)
            } else if let symbol {
                RowSymbol(symbol)
            }
        }
    }
}

extension SettingsRow where Value == Text? {
    init(title: Text, value: Text? = nil, symbol: String? = nil, working: Bool = false) {
        self.init(title: title, symbol: symbol, working: working) { value }
    }
}

/// 通栏的一行：栏目名在上，填写的内容占满下一行，没有竖线。内容长、又要看全的才用（说明格式的示例）。
struct SpanningRow<Value: View>: View {
    let title: Text
    var symbol: String? = nil
    @ViewBuilder let value: Value
    @Environment(\.formPressed) private var pressed

    var body: some View {
        HStack(spacing: Metrics.Spacing.s) {
            VStack(alignment: .leading, spacing: 5) {
                title
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                value
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let symbol { RowSymbol(symbol) }
        }
        .padding(.horizontal, SettingsMetrics.inset)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: SettingsMetrics.rowHeight)
        .background(pressed ? Color.tile : .clear)
        .contentShape(.rect)
    }
}

/// 行尾说明动作的小符号：› 进下一页，↗ 去系统设置，分享、↻。`›` 不用系统自带的，和别的图标同一支笔。
struct RowSymbol: View {
    let name: String
    init(_ name: String) { self.name = name }

    var body: some View {
        Image(name)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.meta)
            .accessibilityHidden(true)
    }
}

/// 点了在行下展开的一行：右边是现在的值，行尾一个箭头。
struct ExpandingRow<Value: View>: View {
    let title: Text
    /// 旁白读的值。
    let spoken: String
    @Binding var isOpen: Bool
    @ViewBuilder let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { isOpen.toggle() }
        } label: {
            SettingsRow(title: title, symbol: isOpen ? "glyph.chevron.up" : "glyph.chevron.down") { value }
        }
        .buttonStyle(.formRow)
        .accessibilityLabel(title)
        .accessibilityValue(Text(verbatim: spoken))
        .accessibilityHint(isOpen ? Text("收起") : Text("展开"))
    }
}

/// 行下展开出来的内容：还在填写格里，竖线接着往下走。
struct ExpandedCell<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        FormCells { EmptyView() } value: { content.padding(.bottom, 6) }
            // 外面那一行按着时，这里不跟着变暗。
            .environment(\.formPressed, false)
    }
}

/// 展开出来的一列选项：选中的行尾一个主题色的レ。
struct OptionList<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    @Environment(\.brand) private var brand

    var body: some View {
        VStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    selection = option
                } label: {
                    HStack(spacing: Metrics.Spacing.m) {
                        Text(verbatim: title(option))
                            .foregroundStyle(selected ? Color.ink : Color.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image("glyph.checkmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(brand)
                            .opacity(selected ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.row)
                .accessibilityLabel(Text(verbatim: title(option)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

// MARK: 开关

/// 一行开关：整行都能点。旁白和界面测试把它当系统开关（开关的种类、开或关、双击切换）。
struct SunSwitchRow: View {
    let title: Text
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            SettingsRow(title: title) { SunSwitch(isOn: isOn) }
        }
        .buttonStyle(.formRow)
        .sensoryFeedback(.impact(weight: .light), trigger: isOn)
        .accessibilityRepresentation { Toggle(isOn: $isOn) { title } }
    }
}

/// 开关的样子：窗口上的一块推牌。一道凹下去的滑槽，槽里一枚小圆牌。推到右边，圆牌是一轮日（主题色，里面一圈白线），
/// 身后露出一片水；推回左边，是一枚空的纸牌。
struct SunSwitch: View {
    let isOn: Bool
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let size = SwitchDrawing.size

    var body: some View {
        SwitchPlate(progress: isOn ? 1 : 0, brand: brand, dark: scheme == .dark, high: contrast == .increased, scale: scale)
            .frame(width: Self.size.width, height: Self.size.height)
            .animation(SwitchDrawing.motion(still: reduceMotion), value: isOn)
    }
}

/// 圆牌走到哪画到哪：滑的时候每一帧重画这一小块。
private struct SwitchPlate: View, Animatable {
    var progress: Double
    let brand: Color
    let dark: Bool
    let high: Bool
    let scale: CGFloat
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let drawing = SwitchDrawing(progress: progress, brand: brand, dark: dark, high: high, scale: scale)
        Canvas { context, _ in drawing.draw(in: context) }
    }
}

/// 推牌要画哪几笔。只算不画，测试可以直接看。
struct SwitchDrawing {
    typealias Mark = TagDrawing.Mark

    /// 0 是关，1 是开；弹簧会稍微过头。
    let progress: Double
    let brand: Color
    let dark: Bool
    let high: Bool
    var scale: CGFloat = 3

    static let size = CGSize(width: 54, height: 28)
    /// 槽比圆牌高一点；圆牌两头离槽口一样远。
    static let slot = CGRect(x: 0, y: 1, width: 54, height: 26)
    static let slotRadius: CGFloat = 5
    static let coin: CGFloat = 10
    static let margin: CGFloat = 3
    /// 滑到一半时压扁多少。
    static let squash: CGFloat = 0.14

    static func motion(still: Bool) -> Animation? { still ? nil : .spring(response: 0.2, dampingFraction: 0.7) }

    private var px: CGFloat { 1 / scale }
    private var on: Double { min(max(progress, 0), 1) }
    static func center(_ progress: Double) -> CGPoint {
        let from = slot.minX + margin + coin, to = slot.maxX - margin - coin
        return CGPoint(x: from + (to - from) * progress, y: slot.midY)
    }

    /// 圆牌此刻的外形：走到半路压得最扁。
    private func disc(_ radius: CGFloat) -> Path {
        let c = Self.center(progress), flat = Self.squash * sin(.pi * on)
        let w = radius * (1 + flat * 0.6), h = radius * (1 - flat)
        return Path(ellipseIn: CGRect(x: c.x - w, y: c.y - h, width: w * 2, height: h * 2))
    }

    var marks: [Mark] {
        let fixed = ResolvedColors(dark: dark, high: high)
        let ink = fixed(.ink), sheet = UIColor(NoteSlip.inks(.plain, brand: brand, dark: dark, high: high).paper), tone = fixed(.glyphTone), ground = TagInks.ground(for: fixed(brand))
        let floor = dark ? fixed(.canvas) : fixed(.tile).blended(with: ink, 0.06)
        let slot = Path(roundedRect: Self.slot, cornerRadius: Self.slotRadius)
        let c = Self.center(progress)
        var out = [Mark(name: "slot", path: slot, color: Color(floor))]
        if on > 0 {
            let water = Path(CGRect(x: Self.slot.minX, y: Self.slot.minY, width: c.x - Self.slot.minX, height: Self.slot.height)).intersection(slot)
            out.append(Mark(name: "water", path: water, color: Color(tone)))
            // 两道水纹，圆牌走过去才露出来。
            let waves = Path { path in
                for (x, y, w) in [(7.0, -3.0, 9.0), (10.0, 3.0, 11.0)] as [(CGFloat, CGFloat, CGFloat)] {
                    path.addRoundedRect(in: CGRect(x: Self.slot.minX + x, y: Self.slot.midY + y - 0.6, width: w, height: 1.2), cornerSize: CGSize(width: 0.6, height: 0.6))
                }
            }
            out.append(Mark(name: "waves", path: waves.intersection(water), color: .white.opacity(0.85)))
        }
        // 槽的内沿：上边、左边深一档，看得出是凹下去的。
        let rim = Path(roundedRect: Self.slot.insetBy(dx: px / 2, dy: px / 2), cornerRadius: Self.slotRadius - px / 2)
        out.append(Mark(name: "lip", path: slot.subtracting(slot.applying(CGAffineTransform(translationX: px * 2, y: px * 4))), color: dark ? .black.opacity(0.4) : Color(ink.withAlphaComponent(0.3))))
        out.append(Mark(name: "rim", path: rim, color: Color(ink.withAlphaComponent(high ? 0.85 : 0.55)), line: StrokeStyle(lineWidth: px)))
        // 圆牌：底下一道厚度线，纸面上慢慢印出主题色。
        let deep = sheet.blended(with: ink, high ? 0.85 : 0.62)
        let side = disc(Self.coin).applying(CGAffineTransform(translationX: px, y: px * 2))
        out.append(Mark(name: "coinSide", path: side, color: Color(on < 0.5 ? deep : ground.blended(with: .black, 0.4))))
        out.append(Mark(name: "coin", path: disc(Self.coin), color: Color(sheet.blended(with: ground, on))))
        out.append(Mark(name: "coinEdge", path: disc(Self.coin - px / 2), color: Color(deep.blended(with: ground.blended(with: .black, 0.18), on)), line: StrokeStyle(lineWidth: px)))
        out.append(Mark(name: "ring", path: disc(Self.coin - 3), color: Color(sheet.blended(with: ink, 0.3).blended(with: .white, on)), line: StrokeStyle(lineWidth: on > 0.5 ? 1 : px * 2)))
        return out
    }

    func draw(in context: GraphicsContext) {
        for mark in marks {
            if let line = mark.line { context.stroke(mark.path, with: .color(mark.color), style: line) } else { context.fill(mark.path, with: .color(mark.color)) }
        }
    }
}

// MARK: 分段

/// 两三个选项的分段：一排连票（`TicketCell`）。选中的那张被抽出一点，底下露出一道深的纸边，票面平涂淡淡的水色，印一圈框。
/// 一行放不下先收起图标，还放不下就撕开，一张一行。
struct SettingsSegments<Option: Hashable>: View {
    let name: Text
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    var glyph: ((Option) -> String)? = nil
    var identifier: ((Option) -> String)? = nil
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if glyph != nil { row(.glyphs) }
            row(.titles)
            VStack(spacing: 6) { segments(.stacked) }
        }
        // 抽出来的那张往上走，地方先留好。
        .padding(.top, TicketCellStyle.lift)
        // 整条一起淡，不然底下那层纸边会透上来。
        .compositingGroup()
        .opacity(isEnabled ? 1 : 0.45)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }

    private enum Arrangement: Hashable { case glyphs, titles, stacked }

    private func row(_ arrangement: Arrangement) -> some View { FittedRow { segments(arrangement) } }

    private func segments(_ arrangement: Arrangement) -> some View {
        ForEach(options, id: \.self) { option in
            let selected = option == selection, apart = arrangement == .stacked
            Button {
                selection = option
            } label: {
                SegmentLabel(title: title(option), glyph: arrangement == .titles ? nil : glyph?(option), selected: selected)
                    // 名字不缩、不截：放不下由外面换排法。
                    .fixedSize()
                    .foregroundStyle(selected ? Color.ink : Color.inkSecondary)
                    .padding(.horizontal, 7)
                    .frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(TicketCellStyle(selected: selected, first: apart || option == options.first, last: apart || option == options.last, radius: 4))
            .accessibilityLabel(Text(verbatim: title(option)))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier(identifier?(option) ?? "")
        }
    }
}

/// 深浅色：自动、浅色、深色三段，每段一个小图标加名字。
struct AppearanceSegments: View {
    @Binding var selection: Appearance

    var body: some View {
        SettingsSegments(name: Text("外观"), options: Appearance.allCases, selection: $selection, title: \.name, glyph: \.symbol) {
            "appearance-\($0.rawValue)"
        }
    }
}

// MARK: 时间

/// 两列数字滚轮：时、分，转一圈接着转（23 之后是 0，59 之后是 0）。选中的那行夹在两道墨线之间。停稳了才写回去。
struct TimeWheels: View {
    /// 从零点算起的分钟数。
    @Binding var minutes: Int
    @ScaledMetric(relativeTo: .title3) private var rowHeight: CGFloat = 36

    var body: some View {
        let half = Self.usesHalfDays
        HStack(spacing: 0) {
            WheelColumn(name: Text("小时"), count: 24, rowHeight: rowHeight, selection: Binding {
                minutes / 60
            } set: {
                minutes = Self.replacing(hour: $0, in: minutes)
            }, title: Self.hourTitle)
            .accessibilityIdentifier("reminder-hour")
            if !half {
                Text(verbatim: ":")
                    .font(.system(.title3, design: .rounded, weight: .medium))
                    .foregroundStyle(Color.ink)
                    .accessibilityHidden(true)
            }
            WheelColumn(name: Text("分钟"), count: 60, rowHeight: rowHeight, selection: Binding {
                minutes % 60
            } set: {
                minutes = Self.replacing(minute: $0, in: minutes)
            }, title: Self.twoDigits)
            .accessibilityIdentifier("reminder-minute")
        }
        .frame(maxWidth: 280)
        .overlay {
            VStack(spacing: rowHeight) {
                Rectangle().frame(height: 1)
                Rectangle().frame(height: 1)
            }
            .foregroundStyle(Color.ink)
            .allowsHitTesting(false)
        }
        // 滚轮一屏五行，字再大就顶出去了。
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    static func replacing(hour: Int? = nil, minute: Int? = nil, in minutes: Int) -> Int {
        (hour ?? minutes / 60) * 60 + (minute ?? minutes % 60)
    }

    /// 界面语言的地区用不用上午、下午。
    static var usesHalfDays: Bool {
        DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: DiaryDates.locale)?.contains("a") == true
    }

    static func hourTitle(_ hour: Int) -> String {
        guard usesHalfDays, let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) else { return twoDigits(hour) }
        return DateFormatter.localized("j").string(from: date)
    }

    static func twoDigits(_ value: Int) -> String { String(format: "%02d", value) }

    /// 这个时刻写给人看的样子：21:00 / 9:00 PM。
    static func text(_ minutes: Int) -> String {
        DiaryDates.time(Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now)
    }
}

/// 一列数字：上下滑，停在格子上，转完一圈接着转。旁白上是可调的，上下轻扫一格一格走。
///
/// 循环是同一列数排了很多圈，从正中那一圈开始，手滑不到头。真画出来的只有正中附近的几行。
private struct WheelColumn: View {
    let name: Text
    let count: Int
    let rowHeight: CGFloat
    @Binding var selection: Int
    let title: (Int) -> String
    @State private var position: ScrollPosition
    /// 正中的是第几行（从第一圈的头上数起）。
    @State private var middle: Int
    /// 停在、或正要滚到第几行：旁白连着调几格时从这里算，不等滚完。
    @State private var target: Int
    /// 用手滑过：没滑过就不写回去。
    @State private var touched = false

    private static let turns = 101
    /// 正中上下各画几行：看得见的是两行，多的给快滑时垫着。
    private static let drawn = 5

    init(name: Text, count: Int, rowHeight: CGFloat, selection: Binding<Int>, title: @escaping (Int) -> String) {
        self.name = name
        self.count = count
        self.rowHeight = rowHeight
        self.title = title
        _selection = selection
        let start = Self.turns / 2 * count + selection.wrappedValue
        _middle = State(initialValue: start)
        _target = State(initialValue: start)
        _position = State(initialValue: ScrollPosition(y: CGFloat(start) * rowHeight))
    }

    var body: some View {
        let row = rowHeight, last = count * Self.turns - 1
        ScrollView(.vertical, showsIndicators: false) {
            ZStack(alignment: .top) {
                Color.clear.frame(height: row * CGFloat(last + 1))
                ForEach(max(middle - Self.drawn, 0)...min(middle + Self.drawn, last), id: \.self) { index in
                    Text(verbatim: title(index % count))
                        .font(.system(.title3, design: .rounded, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .frame(height: row)
                        .contentShape(.rect)
                        // 离正中越远越淡。
                        .visualEffect { content, proxy in
                            let away = (proxy.bounds(of: .scrollView)?.midY ?? 0) - proxy.size.height / 2
                            return content.opacity(max(1 - abs(away) / (row * 2.4), 0.12))
                        }
                        .onTapGesture { move(to: index) }
                        .offset(y: CGFloat(index) * row)
                }
            }
            // 上下各空两行：滚动的距离正好是第几行乘行高。
            .padding(.vertical, row * 2)
        }
        .scrollTargetBehavior(RowSnap(row: row))
        .scrollPosition($position)
        .frame(height: row * 5)
        .onScrollGeometryChange(for: Int.self) { geometry in
            min(max(Int((geometry.contentOffset.y / row).rounded()), 0), last)
        } action: { _, new in
            middle = new
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting { touched = true }
            if phase == .idle { commit() }
        }
        .sensoryFeedback(.selection, trigger: middle) { _, _ in touched }
        .onDisappear(perform: commit)
        .onChange(of: rowHeight) { position.scrollTo(y: CGFloat(target) * rowHeight) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(Text(verbatim: title(selection)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(to: target + 1)
            case .decrement: move(to: target - 1)
            @unknown default: break
            }
        }
    }

    private func commit() {
        guard touched else { return }
        touched = false
        target = middle
        if middle % count != selection { selection = middle % count }
    }

    private func move(to index: Int) {
        guard (0..<count * Self.turns).contains(index) else { return }
        touched = false
        target = index
        withAnimation(.snappy) { position.scrollTo(y: CGFloat(index) * rowHeight) }
        selection = index % count
    }
}

/// 松手后停在整行上。
private struct RowSnap: ScrollTargetBehavior {
    let row: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.y = (target.rect.minY / row).rounded() * row
    }
}
