import SwiftUI

// 回顾页“还没写的照片”：一张还没寄出的明信片。照片四周是白边，右上角压着一个贴邮票的虚线框，还空着，照片从框里透出来，
// 照片下面两道横线，写着哪天拍的，右下角一枚“+”。

// MARK: 尺寸

nonisolated struct BlankCardLayout: Equatable {
    var type: CGFloat = 1

    static let corner: CGFloat = 2
    var margin: CGFloat { 7 * type }
    var size: CGSize { CGSize(width: 150 * type, height: 176 * type) }
    var picture: CGRect { CGRect(x: margin, y: margin, width: size.width - margin * 2, height: 121 * type) }
    /// 贴邮票的框，压在照片的右上角里，离边留一点：贴着边的话白的虚线会并进白边。
    var stampBox: CGRect { CGRect(x: picture.maxX - 30 * type, y: picture.minY + 5 * type, width: 25 * type, height: 31 * type) }
    /// “+”的正中，和圆的直径。
    var plusSide: CGFloat { 32 * min(type, 1.4) }
    var plus: CGPoint { CGPoint(x: size.width - margin - plusSide / 2, y: (picture.maxY + size.height) / 2 - 0.5) }
    /// 下面两道横线：第一道上写日期，第二道短一截，空着。
    var lines: [CGRect] {
        let right = plus.x - plusSide / 2 - 9 * type, first = picture.maxY + 24 * type
        return [CGRect(x: margin + type, y: first, width: right - margin - type, height: 0),
                CGRect(x: margin + type, y: first + 13 * type, width: (right - margin) * 0.62, height: 0)]
    }
    var date: CGRect { CGRect(x: lines[0].minX, y: picture.maxY + 3 * type, width: lines[0].width, height: lines[0].minY - picture.maxY - 3 * type) }
}

// MARK: 画法

/// 纸，和压在照片上面的邮票框。照片夹在两层中间。
struct BlankCardDrawing: PaperDrawing, Equatable {
    enum Layer { case sheet, stampBox }
    let layer: Layer
    let layout: BlankCardLayout
    let paper: Color
    let inks: PaperInks
    let pixel: CGFloat
    var pressed = false

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        switch layer {
        case .sheet:
            let sheet = Path(roundedRect: CGRect(origin: .zero, size: layout.size), cornerRadius: BlankCardLayout.corner)
            var out: [TagDrawing.Mark] = []
            if !pressed { out.append(.init(name: "side", path: sheet.applying(CGAffineTransform(translationX: pixel, y: pixel * 2)), color: inks.side)) }
            out.append(.init(name: "paper", path: sheet, color: paper))
            out.append(.init(name: "edge", path: sheet, color: inks.edge, line: StrokeStyle(lineWidth: pixel)))
            for line in layout.lines {
                out.append(.init(name: "line", path: Path { $0.move(to: line.origin); $0.addLine(to: CGPoint(x: line.maxX, y: line.minY)) },
                                 color: inks.rule, line: StrokeStyle(lineWidth: pixel * 2, lineCap: .round)))
            }
            return out
        case .stampBox:
            // 框里垫一层薄薄的纸白，照片仍然透出来；白的虚线底下描一线很淡的深色，亮的照片上也看得见。
            let box = layout.stampBox, dashes = Self.dashes(box.insetBy(dx: 0.5, dy: 0.5))
            return [.init(name: "stampFill", path: Path(box), color: .white.opacity(0.28)),
                    .init(name: "stampShade", path: dashes, color: Color.navy.opacity(0.35), line: StrokeStyle(lineWidth: 1 + pixel * 2)),
                    .init(name: "stampBox", path: dashes, color: .white, line: StrokeStyle(lineWidth: 1))]
        }
    }

    /// 虚线框：每条边头尾都是实的，四个角合得上。
    nonisolated static func dashes(_ box: CGRect) -> Path {
        let corners = [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)]
        return Path { path in
            for i in 0..<4 { path.addPath(TicketTear.line(from: corners[i], to: corners[(i + 1) % 4])) }
        }
    }
}

// MARK: 一张

struct BlankCard<Photo: View>: View {
    /// 哪天拍的；不知道就空着那条线。
    let date: String?
    @ViewBuilder let photo: (CGSize) -> Photo
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardPressed) private var pressed
    @Environment(\.reviewGrowth) private var growth

    var body: some View {
        let k = CardType.scale(type) * growth, layout = BlankCardLayout(type: k), inks = stock(), dark = scheme == .dark
        let paper = inks.ticket(dark: dark)
        func sheet(_ layer: BlankCardDrawing.Layer) -> some View {
            PaperCanvas(drawing: BlankCardDrawing(layer: layer, layout: layout, paper: paper, inks: inks, pixel: stock.pixel, pressed: pressed)).equatable()
        }
        return ZStack(alignment: .topLeading) {
            sheet(.sheet).cardShadow(dark: dark, pressed: pressed)
            photo(layout.picture.size)
                .frame(width: layout.picture.width, height: layout.picture.height)
                .clipped()
                .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5) }
                .offset(x: layout.picture.minX, y: layout.picture.minY)
            sheet(.stampBox)
            if let date {
                Text(verbatim: date)
                    .font(.system(size: 13 * k, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(inks.ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: layout.date.width, height: layout.date.height - 2 * k, alignment: .bottomLeading)
                    .offset(x: layout.date.minX, y: layout.date.minY)
            }
            PaperDisc(primary: true, pressed: pressed, diameter: layout.plusSide) {
                Image("glyph.plus")
                    .font(.system(size: layout.plusSide / 2, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .position(layout.plus)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }
}
