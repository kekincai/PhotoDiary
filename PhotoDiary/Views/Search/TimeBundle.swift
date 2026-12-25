import SwiftUI

// 搜索页的一段时间：一捆用纸带扎着的明信片。最上面一张是那段时间里的照片，底下两张是空白的明信片，绕着纸带错开；
// 纸带（帯封）横扎在中间偏下，写着是哪一段时间、有几篇，两端折到背面去。

// MARK: 尺寸

nonisolated struct TimeBundleLayout: Equatable {
    let size: CGSize
    var type: CGFloat = 1
    /// 哪一段时间：底下两张歪多少由它定，几捆不一模一样。
    var key = ""

    static func height(_ type: CGFloat) -> CGFloat { 122 * (1 + (type - 1) * 0.6) }

    /// 最上面那张，端正地放着。四周留出底下两张露头的地方。
    var card: CGRect { CGRect(x: 7, y: 9, width: max(size.width - 14, 1), height: max(size.height - 15, 1)) }
    /// 照片四周的白边。
    static let margin: CGFloat = 5
    var picture: CGRect { card.insetBy(dx: Self.margin, dy: Self.margin) }

    /// 纸带比明信片宽一点点：它是绕过去的。
    static let overhang: CGFloat = 2
    var bandHeight: CGFloat { 32 * type }
    var band: CGRect {
        CGRect(x: card.minX - Self.overhang, y: (card.minY + card.height * 0.64 - bandHeight / 2).rounded(), width: card.width + Self.overhang * 2, height: bandHeight)
    }
    /// 两端折到背面的那一截。
    static let fold: CGFloat = 5
    /// 写字的地方。
    var label: CGRect { band.insetBy(dx: Self.fold + 6, dy: 0) }

    /// 底下两张的角度：最底下的往右歪，中间的往左歪，各自再差一点。
    var angles: (back: Double, middle: Double) {
        // 一行一捆时很宽，同样的角度两头会翘出去：跟着收小。
        let narrow = Double(min(1, 160 / card.width))
        return ((2.8 + CardLean.value(key) * 0.2) * narrow, (-2.4 + CardLean.value(key, salt: 7) * 0.2) * narrow)
    }

    /// 除了歪，还各往外错一点：左上、右上各露出四五点的白边。横着错的比纸带多出来的少，扎着的地方不散。
    static let backShift = CGSize(width: 1.5, height: -2), middleShift = CGSize(width: -1.5, height: -1)
    var back: Path { sheet.applying(turned(angles.back, shift: Self.backShift)) }
    var middle: Path { sheet.applying(turned(angles.middle, shift: Self.middleShift)) }

    /// 绕着纸带的正中转，再错开。
    private func turned(_ degrees: Double, shift: CGSize) -> CGAffineTransform {
        let pivot = CGPoint(x: band.midX, y: band.midY)
        return CGAffineTransform(translationX: pivot.x + shift.width, y: pivot.y + shift.height).rotated(by: degrees * .pi / 180).translatedBy(x: -pivot.x, y: -pivot.y)
    }

    static let corner: CGFloat = 1.5
    var sheet: Path { Path(roundedRect: card, cornerRadius: Self.corner) }

    // MARK: 空白的明信片

    /// 右上角贴邮票的框。
    var stampBox: CGRect { CGRect(x: card.maxX - 11 - 17, y: card.minY + 9, width: 17, height: 21) }
    /// 左边三道地址线，最后一道短。都在纸带上面。
    var addressLines: [CGRect] {
        let top = card.minY + 15, room = band.minY - top - 8
        return [0.44, 0.52, 0.3].enumerated().map { i, share in
            CGRect(x: card.minX + 13, y: top + room * CGFloat(i) / 2, width: card.width * share, height: 0)
        }
    }
}

// MARK: 画法

/// 一张明信片：最底下的、中间的，或最上面的。一张一层，各有各的投影，叠着才分得出是几张。
struct TimeCardDrawing: PaperDrawing, Equatable {
    enum Layer { case back, middle, top }
    let layer: Layer
    let layout: TimeBundleLayout
    /// 没有照片：最上面一张印上邮票框和地址线。
    var blank = false
    let paper: Color
    let inks: PaperInks
    let pixel: CGFloat
    var pressed = false

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        switch layer {
        case .back: return card("back", layout.back, side: !pressed)
        case .middle: return card("middle", layout.middle, side: true)
        case .top:
            var out = card("top", layout.sheet, side: true)
            guard blank else { return out }
            out.append(.init(name: "stampBox", path: Path(layout.stampBox), color: inks.rule, line: StrokeStyle(lineWidth: pixel * 2)))
            for line in layout.addressLines {
                out.append(.init(name: "address", path: Path { $0.move(to: line.origin); $0.addLine(to: CGPoint(x: line.maxX, y: line.minY)) },
                                 color: inks.rule, line: StrokeStyle(lineWidth: pixel * 2, lineCap: .round)))
            }
            return out
        }
    }

    /// 一张纸：侧面往右下错开一点垫着，再是纸和纸边。
    private func card(_ name: String, _ path: Path, side: Bool) -> [TagDrawing.Mark] {
        var out: [TagDrawing.Mark] = []
        if side { out.append(.init(name: "\(name).side", path: path.applying(CGAffineTransform(translationX: pixel, y: pixel * 2)), color: inks.side)) }
        out.append(.init(name: name, path: path, color: paper))
        out.append(.init(name: "\(name).edge", path: path, color: inks.edge, line: StrokeStyle(lineWidth: pixel)))
        return out
    }
}

/// 扎着的纸带：上下两道细线，两端折过去的地方深一线。
struct TimeBandDrawing: PaperDrawing, Equatable {
    let layout: TimeBundleLayout
    let paper: Color
    /// 折过去的那一截压暗多少。
    let shade: Color
    let inks: PaperInks
    let pixel: CGFloat

    static let ruleInset: CGFloat = 2.5

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let band = layout.band, fold = TimeBundleLayout.fold
        func across(_ y: CGFloat) -> Path { Path { $0.move(to: CGPoint(x: band.minX, y: y)); $0.addLine(to: CGPoint(x: band.maxX, y: y)) } }
        var out: [TagDrawing.Mark] = [
            .init(name: "band.side", path: Path(band.offsetBy(dx: 0, dy: pixel * 2)), color: inks.side),
            .init(name: "band", path: Path(band), color: paper),
        ]
        // 折过去的一截：暗一点，折痕是一道细线。
        for (x, crease) in [(band.minX, band.minX + fold), (band.maxX - fold, band.maxX - fold)] {
            out.append(.init(name: "fold", path: Path(CGRect(x: x, y: band.minY, width: fold, height: band.height)), color: shade))
            out.append(.init(name: "crease", path: Path { $0.move(to: CGPoint(x: crease, y: band.minY)); $0.addLine(to: CGPoint(x: crease, y: band.maxY)) },
                             color: inks.edge, line: StrokeStyle(lineWidth: pixel)))
        }
        for y in [band.minY + Self.ruleInset, band.maxY - Self.ruleInset] {
            out.append(.init(name: "rule", path: across(y), color: inks.tear, line: StrokeStyle(lineWidth: pixel * 2)))
        }
        out.append(.init(name: "band.edge", path: Path(band.insetBy(dx: pixel / 2, dy: pixel / 2)), color: inks.edge, line: StrokeStyle(lineWidth: pixel)))
        return out
    }
}

// MARK: 一捆

struct TimeBundle: View {
    let title: String
    let glyph: String
    /// 0 就不写。
    let count: Int
    let picture: CardPicture
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardPressed) private var pressed

    var body: some View {
        let k = CardType.scale(type), inks = stock(), dark = scheme == .dark
        let paper = PlaceStamp.paper(inks, dark: dark)
        GeometryReader { proxy in
            let layout = TimeBundleLayout(size: proxy.size, type: k, key: glyph)
            ZStack(alignment: .topLeading) {
                ForEach([TimeCardDrawing.Layer.back, .middle], id: \.self) { layer in
                    PaperCanvas(drawing: TimeCardDrawing(layer: layer, layout: layout, paper: paper, inks: inks, pixel: stock.pixel, pressed: pressed)).equatable()
                        .cardShadow(dark: dark, pressed: pressed && layer == .back)
                }
                PaperCanvas(drawing: TimeCardDrawing(layer: .top, layout: layout, blank: picture.isMissing, paper: paper, inks: inks, pixel: stock.pixel)).equatable()
                    .cardShadow(dark: dark)
                if !picture.isMissing {
                    CardImage(picture: picture, size: layout.picture.size).offset(x: layout.picture.minX, y: layout.picture.minY)
                }
                // 浅色的带子是米色的纸，扎在白的明信片上；深色下比明信片亮一层。
                PaperCanvas(drawing: TimeBandDrawing(layout: layout, paper: dark ? inks.picked : inks.paper, shade: dark ? .black.opacity(0.3) : inks.ink.opacity(0.14), inks: inks, pixel: stock.pixel)).equatable()
                label(k, ink: inks.ink)
                    .frame(width: layout.label.width, height: layout.label.height)
                    .offset(x: layout.label.minX, y: layout.label.minY)
            }
        }
        .frame(height: TimeBundleLayout.height(k))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count > 0 ? Text("\(title)，\(count) 篇") : Text(verbatim: title))
    }

    /// 图标、哪一段时间、几篇。排不下时先只留数字，再缩字号。
    private func label(_ k: CGFloat, ink: Color) -> some View {
        HStack(spacing: 4 * k) {
            Image("glyph.\(glyph)")
                .font(.system(size: 15 * k, weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
            ViewThatFits(in: .horizontal) {
                words(k, whole: true)
                words(k, whole: false)
                words(k, whole: false).minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(ink)
        .lineLimit(1)
    }

    private func words(_ k: CGFloat, whole: Bool) -> some View {
        HStack(spacing: 6 * k) {
            Text(verbatim: title).font(.system(size: 14 * k, weight: .semibold))
            Spacer(minLength: 0)
            if count > 0 {
                (whole ? Text("\(count) 篇") : Text(count, format: .number.locale(.app)))
                    .font(.system(size: 12 * k, weight: .semibold, design: .rounded).monospacedDigit())
                    .opacity(0.72)
                    .layoutPriority(1)
            }
        }
    }
}
