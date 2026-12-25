import SwiftUI

extension EnvironmentValues {
    /// 一年的封面用哪种纸。回顾页和从它打开的一年回顾传同一个值：从票放大成全屏时纸不会突然变色
    /// （一年回顾整页固定深色，不能照环境取）。
    @Entry var stampScheme: ColorScheme = .light
}

/// 一年的封面上每样东西在哪，按 166 宽的尺寸写，整枚一起放大。
nonisolated struct YearStampLayout: Equatable {
    var width: CGFloat = 166

    static let tooth: CGFloat = 3.4
    var k: CGFloat { width / 166 }
    var size: CGSize { CGSize(width: width, height: 220 * k) }
    var tooth: CGFloat { Self.tooth * k }
    /// 照片那一版，外面一圈细的印框。
    var sheet: CGRect { CGRect(x: 12 * k, y: 45 * k, width: 142 * k, height: 142 * k) }
    var frame: CGRect { sheet.insetBy(dx: -2.5 * k, dy: -2.5 * k) }
    var gap: CGFloat { 5 * k }
    /// 上边印年份和篇数，下边印十二个月。
    var head: CGRect { CGRect(x: 12 * k, y: tooth + 2 * k, width: 142 * k, height: frame.minY - tooth - 2 * k) }
    var foot: CGRect { CGRect(x: 12 * k, y: frame.maxY, width: 142 * k, height: size.height - tooth - frame.maxY) }

    /// 十二个月的圆：写得越多越大，没写的只是一个小点。
    func months(_ counts: [Int]) -> [CGRect] {
        let most = max(counts.max() ?? 0, 1), pitch = foot.width / CGFloat(max(counts.count, 1))
        return counts.enumerated().map { i, n in
            let d = (n == 0 ? 2.2 : 3.6 + 5 * (Double(n) / Double(most)).squareRoot()) * k
            return CGRect(x: foot.minX + pitch * (CGFloat(i) + 0.5) - d / 2, y: foot.midY - d / 2, width: d, height: d)
        }
    }
}

/// 纸、印框、十二个月的圆。齿孔是真的咬掉的缺口，不描边（描了就读成一圈虚线），靠投影从页面上托出来。
struct YearStampDrawing: PaperDrawing, Equatable {
    let layout: YearStampLayout
    let months: [Int]
    /// 写得最多的月份，1…12。
    let busiest: Int
    let paper: Color
    let inks: PaperInks
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let sheet = StampEdge(radius: layout.tooth).path(in: CGRect(origin: .zero, size: layout.size))
        // 侧面只露在下沿的齿尖底下。
        let side = sheet.applying(CGAffineTransform(translationX: 0, y: pixel * 2))
            .intersection(Path(CGRect(x: 0, y: layout.size.height, width: layout.size.width, height: pixel * 4)))
        var out: [TagDrawing.Mark] = [
            .init(name: "side", path: side, color: inks.edge),
            .init(name: "paper", path: sheet, color: paper),
            .init(name: "frame", path: Path(layout.frame), color: inks.frame, line: StrokeStyle(lineWidth: max(pixel * 2, 0.67 * layout.k))),
        ]
        for (i, dot) in layout.months(months).enumerated() {
            out.append(.init(name: months[i] == 0 ? "month.empty" : i + 1 == busiest ? "month.busiest" : "month", path: Path(ellipseIn: dot),
                             color: months[i] == 0 ? inks.rule : i + 1 == busiest ? .sun : .glyphTone))
        }
        return out
    }
}

/// 一年的封面：一版纪念邮票。左上角是面值式的年份，右上角是篇数，中间那一年的照片排成四方连，
/// 下边的纸边上印着十二个月（写得最多的那个月是红日），像一版票边上的色标。
/// 回顾页和一年回顾的第一张是同一枚，只是大小不同（点开时从小的放大成大的），所以里面的尺寸都按宽度算。
struct YearStamp<Photo: View>: View {
    let review: YearInReview
    var width: CGFloat = 166
    /// 照片 id 和这一格的大小。
    @ViewBuilder let photo: (String, CGSize) -> Photo
    @Environment(\.stampScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.brand) private var brand

    /// 照片够四张就排成四方连，票与票之间一排齿孔；不够就一张大的。
    static func photos(in review: YearInReview) -> [String] {
        review.mosaic.count >= 4 ? Array(review.mosaic.prefix(4)) : [review.cover]
    }

    var body: some View {
        let layout = YearStampLayout(width: width), dark = scheme == .dark
        let inks = PaperInks(brand: brand, dark: dark, high: contrast == .increased), paper = PlaceStamp.paper(inks, dark: dark)
        ZStack(alignment: .topLeading) {
            PaperCanvas(drawing: YearStampDrawing(layout: layout, months: review.monthCounts, busiest: review.busiestMonth,
                                                  paper: paper, inks: inks, pixel: 1 / max(scale, 1))).equatable()
            photos(layout, paper: paper)
                .offset(x: layout.sheet.minX, y: layout.sheet.minY)
            head(layout.k, ink: inks.ink)
                .frame(width: layout.head.width, height: layout.head.height)
                .offset(x: layout.head.minX, y: layout.head.minY)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .environment(\.colorScheme, scheme)
        // 外面加的投影跟着整枚票走，不落在照片和字上。
        .compositingGroup()
    }

    private func photos(_ layout: YearStampLayout, paper: Color) -> some View {
        let ids = Self.photos(in: review), side = ids.count == 4 ? 2 : 1, size = layout.sheet.size, gap = layout.gap
        let cell = side == 1 ? size : CGSize(width: (size.width - gap) / 2, height: (size.height - gap) / 2)
        return Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(0..<side, id: \.self) { row in
                GridRow {
                    ForEach(0..<side, id: \.self) { column in
                        photo(ids[row * side + column], cell)
                            .frame(width: cell.width, height: cell.height)
                            .clipped()
                            .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5) }
                    }
                }
            }
        }
        .overlay { if side == 2 { PerforationLines(columns: 2, rows: 2, radius: gap * 0.24) } }
    }

    private func head(_ k: CGFloat, ink: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
            Text(verbatim: String(review.year))
                .font(.system(size: 27 * k, weight: .bold, design: .rounded))
                .foregroundStyle(ink)
                .layoutPriority(1)
            Spacer(minLength: 0)
            Text(FaceValue.text(String(localized: "\(review.count) 篇", bundle: .app, locale: .app), large: 15 * k, small: 9.5 * k))
                .foregroundStyle(ink)
        }
        // 印在固定大小的纸上，不跟着系统字号变；篇数读屏会念。
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}
