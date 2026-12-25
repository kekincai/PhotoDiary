import SwiftUI

// 搜索页的一个地点：一枚纪念邮票。票纸四边是齿孔，照片在印框里，上面不压字；
// 左上角印面值（写了几篇），下边白处印地名，右上角盖一枚邮戳，只压到照片的一角。

// MARK: 尺寸

/// 一枚票上每样东西在哪。`type` 是跟着系统字号放大的倍数，整枚一起放大，字不会比纸长得快。
nonisolated struct PlaceStampLayout: Equatable {
    var type: CGFloat = 1

    static let margin: CGFloat = 11
    static let head: CGFloat = 35
    static let foot: CGFloat = 34
    static let toothRadius: CGFloat = 3.4
    static let markScale: CGFloat = 0.85

    var size: CGSize { CGSize(width: 146 * type, height: 192 * type) }
    var margin: CGFloat { Self.margin * type }
    var tooth: CGFloat { Self.toothRadius * type }
    var picture: CGRect { CGRect(x: margin, y: Self.head * type, width: size.width - margin * 2, height: size.height - (Self.head + Self.foot) * type) }
    /// 印框：照片外面一圈细线，和荷札、票条上的框一样离开一点。
    var frame: CGRect { picture.insetBy(dx: -2.5 * type, dy: -2.5 * type) }
    /// 面值一行、地名一行：在照片上下的白边里。
    var value: CGRect { CGRect(x: margin, y: tooth, width: markCenter.x - markRadius - margin - 4 * type, height: frame.minY - tooth) }
    var name: CGRect { CGRect(x: margin, y: frame.maxY, width: size.width - margin * 2 + 2 * type, height: size.height - tooth - frame.maxY) }

    var markScale: CGFloat { Self.markScale * type }
    var markRadius: CGFloat { 27 * markScale }
    /// 戳靠右上：一小半压着照片的角，圈不碰到齿孔。
    var markCenter: CGPoint { CGPoint(x: size.width - tooth - 1.5 * type - markRadius, y: tooth + 1.5 * type + markRadius) }
    /// 戳自己已经斜着 12 度，这里再各歪一点：合起来往左斜 1 到 13 度，中间的日子不垂到照片上去。
    static func lean(_ name: String) -> Angle { .degrees(5 + CardLean.value(name) * 6) }

    /// 戳上半圈的字：地名排得下就是地名；排不下先取到第一个“市”“区”这样的字为止，再不行印年份。
    /// 不像明信片上那样只留第一个词：“San Luis Obispo County”剩一个“San”，认不出是哪里。
    @MainActor static func legend(_ name: String, year: String) -> String {
        let head = name.split(whereSeparator: { ",，、".contains($0) }).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? name
        let town = name.dropFirst().firstIndex(where: { "市区县町村郡區縣".contains($0) }).map { String(name[...$0]) }  // lint:allow 切地名用的字，不是界面文字
        return [name, head, town].compactMap { $0 }.first { Postmark.fit($0, year: nil)?.text == $0 } ?? year
    }

    /// 戳压着照片的那一块，照片里的比例坐标。
    var markOnPicture: CGRect {
        let mark = CGRect(x: markCenter.x - markRadius, y: markCenter.y - markRadius, width: markRadius * 2, height: markRadius * 2).intersection(picture)
        return CGRect(x: (mark.minX - picture.minX) / picture.width, y: (mark.minY - picture.minY) / picture.height,
                      width: mark.width / picture.width, height: mark.height / picture.height)
    }
}

// MARK: 画法

/// 票纸：下沿的侧面、纸、印框。齿孔是真的咬掉的缺口，不描边（描了就读成一圈虚线），靠投影从页面上托出来。
struct PlaceStampDrawing: PaperDrawing, Equatable {
    let layout: PlaceStampLayout
    let paper: Color
    let inks: PaperInks
    let pixel: CGFloat
    var pressed = false

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let sheet = StampEdge(radius: layout.tooth).path(in: CGRect(origin: .zero, size: layout.size))
        var out: [TagDrawing.Mark] = []
        if !pressed { out.append(.init(name: "side", path: side(sheet), color: inks.edge)) }
        out.append(.init(name: "paper", path: sheet, color: paper))
        out.append(.init(name: "frame", path: Path(layout.frame), color: inks.frame, line: StrokeStyle(lineWidth: pixel * 2)))
        return out
    }

    /// 只露在下沿的齿尖底下：顺着齿孔的弧也露的话，又是一圈描线。
    private func side(_ sheet: Path) -> Path {
        let bottom = CGRect(x: 0, y: layout.size.height, width: layout.size.width, height: pixel * 4)
        return sheet.applying(CGAffineTransform(translationX: 0, y: pixel * 2)).intersection(Path(bottom))
    }
}

/// 没有照片时的票面：浅水色的天、一片水、水里立着一座鸟居。平涂，不加渐变。
struct ToriiPicture: View {
    let size: CGSize
    let paper: Color

    static let waterline: CGFloat = 0.7

    var body: some View {
        let water = size.height * Self.waterline
        ZStack(alignment: .top) {
            paper
            Color.glyphTone.opacity(0.3)
            Image("glyph.place")
                .font(.system(size: size.width * 0.5, weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.ink, Color.ink, Color.ink)
                .frame(width: size.width, height: water + size.height * 0.08, alignment: .bottom)
            // 水画在鸟居前面：柱脚没进水里。
            Color.glyphTone.frame(height: size.height - water).offset(y: water)
            Canvas { context, canvas in
                for wave in Self.waves(in: canvas) { context.stroke(wave, with: .color(paper.opacity(0.9)), style: StrokeStyle(lineWidth: max(1, size.width * 0.011), lineCap: .round)) }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    /// 水面上三道短波浪，错开放。
    nonisolated static func waves(in size: CGSize) -> [Path] {
        let places: [(CGFloat, CGFloat, CGFloat)] = [(0.13, 0.80, 0.22), (0.62, 0.84, 0.26), (0.30, 0.92, 0.30)]
        return places.map { x, y, length in
            Path { path in
                for step in 0...24 {
                    let t = CGFloat(step) / 24
                    let point = CGPoint(x: size.width * (x + length * t), y: size.height * y + sin(t * length * 60) * size.height * 0.012)
                    if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
        }
    }
}

// MARK: 面值

nonisolated enum FaceValue {
    /// “3 篇”“3 entries”里的数字大、单位小，像票上的面值。
    static func text(_ whole: String, large: CGFloat, small: CGFloat) -> AttributedString {
        var out = AttributedString(whole)
        out.font = .system(size: small, weight: .semibold, design: .rounded)
        guard let first = whole.firstIndex(where: \.isNumber), let last = whole.lastIndex(where: \.isNumber),
              let range = Range(first...last, in: out) else { return out }
        out[range].font = .system(size: large, weight: .bold, design: .rounded).monospacedDigit()
        return out
    }
}

// MARK: 票

struct PlaceStamp: View {
    let name: String
    let count: Int
    /// 戳中间的日子：封面那一篇的月和日；年份只在地名排不下时用。
    var date = "", year = ""
    let picture: CardPicture
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardPressed) private var pressed

    var body: some View {
        let layout = PlaceStampLayout(type: CardType.scale(type)), inks = stock(), k = layout.type
        let paper = inks.ticket(dark: scheme == .dark)
        ZStack(alignment: .topLeading) {
            PaperCanvas(drawing: PlaceStampDrawing(layout: layout, paper: paper, inks: inks, pixel: stock.pixel, pressed: pressed)).equatable()
                .cardShadow(dark: scheme == .dark, pressed: pressed)
            Group {
                if picture.isMissing { ToriiPicture(size: layout.picture.size, paper: paper) } else { CardImage(picture: picture, size: layout.picture.size) }
            }
            .offset(x: layout.picture.minX, y: layout.picture.minY)

            Text(FaceValue.text(String(localized: "\(count) 篇", bundle: .app, locale: .app), large: 18 * k, small: 9.5 * k))
                .foregroundStyle(inks.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: layout.value.width, height: layout.value.height, alignment: .leading)
                .offset(x: layout.value.minX, y: layout.value.minY)

            HStack(spacing: 4 * k) {
                Image("glyph.place")
                    .font(.system(size: 12 * k, weight: .semibold))
                    .glyphTones()
                Text(verbatim: name)
                    .font(.system(size: 14 * k, weight: .semibold))
                    .foregroundStyle(inks.ink)
                    .lineLimit(1).minimumScaleFactor(0.64).truncationMode(.tail)
            }
            .frame(width: layout.name.width, height: layout.name.height, alignment: .leading)
            .offset(x: layout.name.minX, y: layout.name.minY)

            mark(layout, ink: inks.ink)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name)，\(count) 篇"))
    }

    /// 纸上是纸上的墨；压在照片上的那一角看照片亮不亮（`Postmark.Ink`）。
    private func mark(_ layout: PlaceStampLayout, ink: Color) -> some View {
        let onPhoto: Color = switch picture {
        case .photo(let image): Postmark.Ink.onPhoto(bright: Postmark.isBright(image, in: layout.markOnPicture))
        case .loading, .missing: Postmark.Ink.onPaper(ink)
        }
        return ZStack(alignment: .topLeading) {
            Postmark.Ink.onPaper(ink)
            // 照片那一块换一种墨：先挖掉再填。
            Group { Color.black.blendMode(.destinationOut); onPhoto }
                .frame(width: layout.picture.width, height: layout.picture.height)
                .offset(x: layout.picture.minX, y: layout.picture.minY)
        }
        .compositingGroup()
        .frame(width: layout.size.width, height: layout.size.height)
        .mask {
            Postmark(place: PlaceStampLayout.legend(name, year: year), date: date, scale: layout.markScale)
                .rotationEffect(PlaceStampLayout.lean(name))
                .position(layout.markCenter)
        }
        .background {
            Postmark(place: PlaceStampLayout.legend(name, year: year), date: date, scale: layout.markScale)
                .rotationEffect(PlaceStampLayout.lean(name))
                .postmarkDent(scale: layout.markScale)
                .position(layout.markCenter)
        }
        .allowsHitTesting(false)
    }
}
