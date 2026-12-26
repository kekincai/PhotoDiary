import SwiftUI
import UIKit

// 照片视图是一整版邮票：每篇一枚，一样大、一样朝向，排在同一张孔网上；换月的地方夹一枚印着月份的附票。
// 一版很长时也只画看得见的：上边纸、一排票、下边纸各是一条，条与条的接缝落在两个孔的正中间，拼起来看不出。
// 每一排的纸和孔都是同一张画好的图（`SheetPaper`），格子里只有照片、面值和角标。

// MARK: 尺寸

/// 一版怎么排，和滚到哪儿了是哪个月。每一条的高度都是算好的，不用每格报自己的位置。
/// 所有尺寸都落在整像素上，条与条之间才没有缝。
nonisolated struct AlbumLayout: Hashable {
    let width: CGFloat
    /// iPhone 4 列；宽屏上能放几列放几列。
    let wide: Bool
    /// 辅助功能大字号：手机上退到 3 列。
    var large = false
    /// 面值、题字跟着字号长多少，默认字号是 1。
    var type: CGFloat = 1
    var scale: CGFloat = 3

    /// 版纸离屏幕边、边纸最窄多少。
    static let page: CGFloat = 16, ear: CGFloat = 0
    /// 孔距的目标值；实际的由票宽除出来，差不出百分之三。孔径是孔距的 `bore`。
    static let pitch: CGFloat = 4.6, bore: CGFloat = 0.6
    /// 第一版上面、一版到下一版。
    static let top: CGFloat = 52
    /// 宽屏上一枚票大约多宽：11 寸的 iPad 横着 7 枚、竖着 5 枚。再小就和手机上差不多大，白放着那么大一块屏。
    static let wideStamp: CGFloat = 160
    /// 附票上的字按这么宽的一枚票定的大小（手机上的一枚）。
    static let labelStamp: CGFloat = 89.5

    private func snap(_ value: CGFloat, _ rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> CGFloat { (value * scale).rounded(rule) / scale }

    var sheet: CGFloat { max(width - Self.page * 2, 1) }
    private var room: CGFloat { max(sheet - Self.ear * 2, 1) }
    var columns: Int { wide ? max(4, Int(room / (large ? 200 : Self.wideStamp))) : large ? 3 : 4 }

    // MARK: 孔网

    /// 一枚票从孔心到孔心多宽、横着几个孔距。
    var stamp: CGFloat { snap(room / CGFloat(columns), .down) }
    var across: Int { max(1, Int((stamp / Self.pitch).rounded())) }
    var pitch: CGFloat { stamp / CGFloat(across) }
    var hole: CGFloat { pitch * Self.bore }
    /// 左右的边纸。
    var side: CGFloat { snap((sheet - stamp * CGFloat(columns)) / 2, .down) }

    // MARK: 票面

    /// 一道细线：内框、版号框。
    var hair: CGFloat { 1 / scale }
    /// 照片离孔心、内框离照片。
    var border: CGFloat { snap(6.2) }
    var gap: CGFloat { snap(1.7) }
    var photo: CGFloat { max(stamp - border * 2, 1) }
    /// 面值的字号和数字的高。
    var value: CGFloat { (wide ? 15 : 12) * min(max(type, 0.9), 2) }
    var digit: CGFloat { value * 0.705 }
    /// 一排票竖着几个孔距、多高：照片下面留出两个数字高的票白，凑成整数个孔。
    var down: Int { Int(((border + photo + gap + digit * 2 + hole / 2) / pitch - 0.2).rounded(.up)) }
    var row: CGFloat { snap(CGFloat(down) * pitch) }
    /// 内框的下沿和它下面那一条票白。
    var frameBottom: CGFloat { border + photo + gap }
    var strip: CGFloat { row - frameBottom - hole / 2 }
    /// 面值的左缘（和内框对齐）和基线，从孔心量起。
    var valueX: CGFloat { border - gap }
    var baseline: CGFloat { frameBottom + (strip + digit) / 2 - 0.5 }
    /// 今天的红日印多大。字高是印面的 46%，和别的面值坐在同一条基线上。
    var seal: CGFloat { snap(min(digit * 1.72, strip - 2)) }
    var sealTop: CGFloat { baseline - seal * 0.23 - seal / 2 }

    // MARK: 边纸

    /// 附票上的字放大多少：跟着字号长到一倍半为止；票大了（宽屏）也跟着大，到一倍四为止。再大也不比票宽长得多，一格里放得下。
    var titleScale: CGFloat {
        let fit = stamp / Self.labelStamp
        return min(fit, max(min(fit, 1.4), min(max(type, 1), 1.5)))
    }

    // MARK: 滚到哪儿

    /// 月份纸签离可见区域顶上多远、多高。
    static let pillTop: CGFloat = 4, pillHeight: CGFloat = 36

    /// 可见区域的顶边在 `y`（从整版上沿量）时，月份纸签该写第几个月；不该出现是 nil。
    /// `counts` 是每个月几张，每个月前面还有一枚附票。`above` 是可见区域上面还露着的那一截（状态栏底下）。
    /// 头一枚附票整个滚出去了才出现。
    func pillMonth(at y: CGFloat, above: CGFloat = 0, counts: [Int]) -> Int? {
        guard !counts.isEmpty, width > 0, y - above >= row else { return nil }
        var cell = Int(y / row) * columns
        for (i, count) in counts.enumerated() {
            if cell <= count { return i }
            cell -= count + 1
        }
        return counts.count - 1
    }
}

// MARK: 版纸

/// 票纸的颜色。浅色是比页面亮一档的白纸，深色是深一档的墨纸。
nonisolated struct SheetInks {
    let paper, rim: UIColor
    let shadow: CGFloat

    init(dark: Bool) {
        func c(_ hex: UInt32, _ a: CGFloat = 1) -> UIColor { UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a) }
        // 孔是打穿的，里面就是页面；上缘一线是纸的断面落下的影。
        (paper, rim) = dark ? (c(0x243247), c(0x000000, 0.45)) : (c(0xFFFFFE), c(0x4A4336, 0.42))
        shadow = dark ? 0.5 : 0.24
    }
}

/// 一排票的纸：从整版上撕下来的一块，有几枚就多宽，外缘是撕开的齿孔。
/// 上下各挨着几枚也画进去，影子才接得上；每种排法、每种外观只画一次，所有的月份共用。
@MainActor
enum SheetPaper {
    /// 图比这一排四边各多出这么多，放投影和半个孔。
    static let bleed: CGFloat = 8

    private struct Key: Hashable { let layout: AlbumLayout; let dark: Bool; let count, above, below: Int }
    private static var drawn: [Key: UIImage] = [:]

    /// `count` 是这一排几枚，`above`、`below` 是上一排、下一排几枚（没有是 0）。
    static func band(_ layout: AlbumLayout, dark: Bool, count: Int, above: Int, below: Int) -> UIImage {
        let key = Key(layout: layout, dark: dark, count: count, above: above, below: below)
        if let hit = drawn[key] { return hit }
        if drawn.count > 48 { drawn.removeAll() }
        let image = draw(layout, SheetInks(dark: dark), count: count, above: above, below: below)
        drawn[key] = image
        return image
    }

    /// 图的上面多出多少：头一排上面有投影和半个孔，中间的排接着上一排。
    static func top(above: Int) -> CGFloat { above == 0 ? bleed : 0 }

    private static func draw(_ l: AlbumLayout, _ inks: SheetInks, count: Int, above: Int, below: Int) -> UIImage {
        let up = top(above: above), down = below == 0 ? bleed : 0
        let size = CGSize(width: l.stamp * CGFloat(l.columns) + bleed * 2, height: l.row + up + down)
        let format = UIGraphicsImageRendererFormat()
        format.scale = l.scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: bleed, y: up)
            var sheets = [CGRect(x: 0, y: 0, width: l.stamp * CGFloat(count), height: l.row)]
            if above > 0 { sheets.append(CGRect(x: 0, y: -l.row, width: l.stamp * CGFloat(above), height: l.row)) }
            if below > 0 { sheets.append(CGRect(x: 0, y: l.row, width: l.stamp * CGFloat(below), height: l.row)) }

            // 横竖两排孔在十字交点上是同一个。竖着的孔距按凑成整像素的排高来，和横着的差不到百分之一。
            let holes = CGMutablePath(), r = l.hole / 2, tall = l.row / CGFloat(l.down)
            for j in -l.down...(l.down * 2) {
                for i in 0...(l.across * l.columns) where i % l.across == 0 || j % l.down == 0 {
                    holes.addEllipse(in: CGRect(x: CGFloat(i) * l.pitch - r, y: CGFloat(j) * tall - r, width: r * 2, height: r * 2))
                }
            }

            // 纸和孔先合成一层再落影：影子跟着齿边走。
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 0.6 * l.scale), blur: 3 * l.scale, color: UIColor.black.withAlphaComponent(inks.shadow).cgColor)
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            cg.setFillColor(inks.paper.cgColor)
            cg.fill(sheets)
            cg.setBlendMode(.clear)
            cg.addPath(holes)
            cg.fillPath()
            cg.endTransparencyLayer()
            cg.restoreGState()

            // 每个孔上缘一弯细影：纸有厚度。
            cg.saveGState()
            cg.clip(to: sheets)
            cg.addPath(holes)
            cg.clip()
            cg.setFillColor(inks.rim.cgColor)
            cg.fill(CGRect(x: -bleed, y: -l.row, width: size.width, height: l.row * 3))
            cg.setBlendMode(.clear)
            cg.translateBy(x: 0, y: 0.7)
            cg.addPath(holes)
            cg.fillPath()
            cg.restoreGState()
        }
    }
}

// MARK: 一版一版

struct AlbumContent: View {
    let layout: AlbumLayout
    @Environment(DiaryStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                SheetRow(cells: row.cells, layout: layout,
                         paper: SheetPaper.band(layout, dark: dark, count: row.cells.count, above: row.above, below: row.below),
                         top: SheetPaper.top(above: row.above)) { ahead(of: row.cells) }
            }
        }
    }

    private struct Row: Identifiable {
        let cells: [SheetCell]
        /// 上一排、下一排几枚，没有是 0。
        let above, below: Int
        var id: String { cells[0].id }
    }

    /// 所有的月份接成一版：每个月前面一枚附票，后面是它的票。
    private var rows: [Row] {
        var cells: [SheetCell] = []
        for month in store.months {
            cells.append(.label(month.start, month.entries.count))
            cells.append(contentsOf: month.entries.map(SheetCell.stamp))
        }
        let n = layout.columns
        return stride(from: 0, to: cells.count, by: n).map { start in
            Row(cells: Array(cells[start..<min(start + n, cells.count)]),
                above: start == 0 ? 0 : n, below: max(0, min(n, cells.count - start - n)))
        }
    }

    /// 一排出现时，让后面几排的照片先解好。尺寸要和格子里请求的一模一样。
    private func ahead(of cells: [SheetCell]) {
        guard let last = cells.reversed().lazy.compactMap(\.entry).first else { return }
        let next = store.entries(after: last.id, count: layout.columns * 4)
        guard !next.isEmpty else { return }
        AssetImages.shared.startCaching(ids: next.map(\.id),
                                        pixelSize: AssetImages.pixelSize(points: CGSize(width: layout.photo, height: layout.photo), scale: layout.scale))
    }
}

/// 版上的一格：一枚票，或者换月处的附票。
enum SheetCell: Identifiable {
    case label(Date, Int)
    case stamp(DiaryEntry)

    var id: String {
        switch self {
        case .label(let date, _): "month-\(date.timeIntervalSinceReferenceDate)"
        case .stamp(let entry): entry.id
        }
    }

    var entry: DiaryEntry? { if case .stamp(let entry) = self { entry } else { nil } }
}

/// 附票：和票一样大的一格白纸，印着月份和年。
struct SheetLabel: View {
    let date: Date
    let count: Int
    let layout: AlbumLayout

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(month)
                .foregroundStyle(Color.ink)
            Text(verbatim: DiaryDates.year(date))
                .font(.system(size: 14 * layout.titleScale, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.ink.opacity(0.5))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.leading, layout.valueX + 2)
        .padding(.trailing, layout.valueX)
        .frame(width: layout.stamp, height: layout.row, alignment: .leading)
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(DiaryDates.yearMonth(date))，\(count) 篇", bundle: .app, locale: .app))
        .accessibilityAddTraits(.isHeader)
    }

    /// “12月”数字大、字小；英文的月份没有数字，整个词一样大。
    private var month: AttributedString {
        let name = DiaryDates.monthName(date), k = layout.titleScale
        var out = AttributedString(name)
        guard let first = name.firstIndex(where: \.isNumber), let last = name.lastIndex(where: \.isNumber), let digits = Range(first...last, in: out) else {
            out.font = .system(size: 21 * k, weight: .bold, design: .rounded)
            return out
        }
        out.font = .system(size: 16 * k, weight: .semibold, design: .rounded)
        out[digits].font = .system(size: 38 * k, weight: .bold, design: .rounded)
        return out
    }
}

/// 一排票。纸、孔、内框一排画一次。
private struct SheetRow: View {
    let cells: [SheetCell]
    let layout: AlbumLayout
    let paper: UIImage
    /// 纸的图上面多出多少。
    let top: CGFloat
    let onAppear: () -> Void
    @Environment(\.zoomNamespace) private var namespace

    var body: some View {
        StampRow(stamp: CGSize(width: layout.stamp, height: layout.row)) {
            ForEach(cells) { cell in
                switch cell {
                case .label(let date, let count):
                    SheetLabel(date: date, count: count, layout: layout)
                case .stamp(let entry):
                    NavigationLink(value: Route.entry(entry.id)) {
                        SheetStamp(entry: entry, layout: layout, today: entry.day == .today, namespace: namespace) {
                            AssetImage(id: entry.id, pointSize: CGSize(width: layout.photo, height: layout.photo), blank: .sheetBlank)
                        }
                    }
                    .buttonStyle(StampPress(inset: layout.hole / 2))
                    .entryContextMenu(entry)
                    .accessibilityLabel(entry.spokenSummary)
                }
            }
        }
        .background(alignment: .topLeading) {
            SheetFrames(slots: cells.indices.filter { cells[$0].entry != nil }, layout: layout).stroke(Color.ink.opacity(0.7), lineWidth: layout.hair).accessibilityHidden(true)
        }
        .padding(.leading, AlbumLayout.page + layout.side)
        .frame(width: layout.width, height: layout.row, alignment: .topLeading)
        .background(alignment: .topLeading) {
            Image(uiImage: paper).offset(x: AlbumLayout.page + layout.side - SheetPaper.bleed, y: -top).accessibilityHidden(true)
        }
        .onAppear(perform: onAppear)
    }
}

/// 一枚挨一枚，大小都是定的：不像 `HStack` 那样每枚量几遍，滚得快时省一截。
private nonisolated struct StampRow: Layout {
    let stamp: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: stamp.width * CGFloat(subviews.count), height: stamp.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(i) * stamp.width, y: bounds.minY), proposal: ProposedViewSize(stamp))
        }
    }

    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? { nil }
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? { nil }
}

/// 一排票的内框。
private nonisolated struct SheetFrames: Shape {
    let slots: [Int]
    let layout: AlbumLayout

    func path(in rect: CGRect) -> Path {
        let inset = layout.border - layout.gap - layout.hair / 2, side = layout.photo + (layout.gap + layout.hair / 2) * 2
        return Path { path in
            for i in slots { path.addRect(CGRect(x: CGFloat(i) * layout.stamp + inset, y: inset, width: side, height: side)) }
        }
    }
}

/// 一枚票上印的：照片、角标、面值（几号）。
struct SheetStamp<Photo: View>: View {
    let entry: DiaryEntry
    let layout: AlbumLayout
    var today = false
    var namespace: Namespace.ID? = nil
    @ViewBuilder let photo: Photo

    var body: some View {
        ZStack(alignment: .topLeading) {
            photo
                .frame(width: layout.photo, height: layout.photo)
                .clipped()
                .overlay(alignment: .topTrailing) { SheetBadges(kind: entry.mediaKind, several: entry.segments.count > 1).padding(4) }
                .zoomSource(entry.id, in: namespace, cornerRadius: 0)
                .offset(x: layout.border, y: layout.border)
            face
        }
        .frame(width: layout.stamp, height: layout.row, alignment: .topLeading)
    }

    @ViewBuilder private var face: some View {
        let day = entry.day.day
        if today {
            DateSeal("\(day)", width: layout.seal).offset(x: layout.valueX, y: layout.sealTop)
        } else {
            let ink = SheetDigits.of(day, size: layout.value)
            Text(verbatim: "\(day)")
                .font(.system(size: layout.value, weight: .bold, design: .rounded))
                .foregroundStyle(Color.ink)
                .fixedSize()
                // 数字的墨迹顶着内框的左缘，不是字框。
                .offset(x: layout.valueX - ink.bearing, y: layout.baseline - ink.ascent)
                .accessibilityHidden(true)
        }
    }
}

/// 数字的字框和墨迹差多少：左边的空、顶到基线的高。
@MainActor enum SheetDigits {
    private struct Key: Hashable { let first: Int; let size: CGFloat }
    private static var measured: [Key: (bearing: CGFloat, ascent: CGFloat)] = [:]

    static func of(_ day: Int, size: CGFloat) -> (bearing: CGFloat, ascent: CGFloat) {
        let key = Key(first: day >= 10 ? day / 10 : day, size: size)
        if let hit = measured[key] { return hit }
        let base = UIFont.systemFont(ofSize: size, weight: .bold)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        var letter = Array("\(key.first)".utf16), glyph = [CGGlyph(0)]
        CTFontGetGlyphsForCharacters(font, &letter, &glyph, 1)
        let box = CTFontGetBoundingRectsForGlyphs(font, .horizontal, glyph, nil, 1)
        let out = (box.minX, font.ascender)
        measured[key] = out
        return out
    }
}

/// 照片右上角的小圆：写了几段、视频、实况。一样大，隔开一样远。
struct SheetBadges: View {
    let kind: MediaKind
    let several: Bool

    static let size: CGFloat = 15, gap: CGFloat = 3

    var body: some View {
        if several || kind != .photo {
            HStack(spacing: Self.gap) {
                if several { disc("glyph.doc") }
                switch kind {
                case .video: disc("glyph.video")
                case .livePhoto: disc("glyph.live")
                case .photo: EmptyView()
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func disc(_ name: String) -> some View {
        Image(name)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Color.sheetBadgeInk)
            .frame(width: Self.size, height: Self.size)
            .background(.white, in: .circle)
            .overlay { Circle().strokeBorder(Color.sheetBadgeInk.opacity(0.34), lineWidth: 0.5) }
    }
}

/// 按住时那枚票面暗一点，不缩放：票是印在纸上的。长按的菜单开着时一直暗着。
private struct StampPress: ButtonStyle {
    let inset: CGFloat

    func makeBody(configuration: Configuration) -> some View { Face(label: configuration.label, pressed: configuration.isPressed, inset: inset) }

    private struct Face: View {
        let label: Configuration.Label
        let pressed: Bool
        let inset: CGFloat
        @Environment(\.paperMenuOpen) private var held

        var body: some View {
            let on = pressed || held
            label
                .contentShape(.rect)
                .overlay { Color.black.opacity(on ? 0.16 : 0).padding(inset).allowsHitTesting(false) }
                .animation(on ? nil : .easeOut(duration: 0.18), value: on)
        }
    }
}

extension Color {
    /// 照片还没到时：比版纸暗一档。
    static let sheetBlank = pair(0xEFECE4, 0x1B2737)
    /// 角标上的墨，浅色深色都压在白圆上。
    static let sheetBadgeInk = pair(0x14243A, 0x14243A)

    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        func rgb(_ hex: UInt32) -> UIColor { UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }
        let (day, night) = (rgb(light), rgb(dark))
        return Color(UIColor { @Sendable trait in trait.userInterfaceStyle == .dark ? night : day })
    }
}
