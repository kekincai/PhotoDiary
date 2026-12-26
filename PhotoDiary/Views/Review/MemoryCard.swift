import SwiftUI

// 回顾页的“那年今日”：从那一年寄来的明信片。照片四周是白边，右上角贴着邮票，票角压一枚邮戳，正中是哪一年；
// 照片下面是写字的地方，两道横格，写着那天的头一两句。点进去就是详情页那张明信片，票和戳在同样的角上。

// MARK: 尺寸

nonisolated struct MemoryCardLayout: Equatable {
    var width: CGFloat

    static let margin: CGFloat = 10
    static let corner: CGFloat = 3
    /// 照片的高比宽。
    static let pictureAspect: CGFloat = 0.72

    /// 竖着的 iPad 上明信片排在那幅画的右边，这一栏多宽。`room`：两样加起来能用的宽；`extra`：这一栏除了照片那一块还有多高
    /// （和宽度无关，量出来的，还没量到时先按四成三）。两边一样高：(room − 卡宽) × 画的高宽比 = 卡宽 × 照片的高宽比 + extra。
    static func column(besideScene room: CGFloat, sceneAspect: CGFloat, extra: CGFloat?) -> CGFloat {
        extra.map { min(max(((room * sceneAspect - $0) / (sceneAspect + pictureAspect)).rounded(), 300), room / 2) } ?? (room * 0.43).rounded()
    }

    /// 横着的 iPad 上明信片排在“还没写的照片”左边，这一栏多宽：由右边那两行的高 `blanks` 定；
    /// 右边没有照片（只有一句话，很矮）或者还没量到时用手机上的大小。
    static func column(besideBlanks blanks: CGFloat, extra: CGFloat?) -> CGFloat {
        extra.flatMap { blanks > 300 ? min(max(((blanks - $0) / pictureAspect).rounded(), 320), 620) : nil } ?? 390
    }
    var picture: CGRect { CGRect(x: Self.margin, y: Self.margin, width: max(width - Self.margin * 2, 1), height: (max(width - Self.margin * 2, 1) * Self.pictureAspect).rounded()) }

    /// 宽屏上票和戳跟着大一点。
    var scale: CGFloat { min(max(width / 350, 1), 1.4) }
    static let stamp = CGSize(width: 46, height: 56)
    /// 邮票伸到白边里一点：是贴上去的，不是照片里的。
    var stampCenter: CGPoint { CGPoint(x: width - (5 + Self.stamp.width / 2) * scale, y: (5 + Self.stamp.height / 2) * scale) }
    /// 戳比详情页的大一号，年份才读得出；圈压着邮票的左边，正中的年份整个让开票。
    var markScale: CGFloat { 1.3 * scale }
    static let markRadius: CGFloat = 27
    var markCenter: CGPoint { CGPoint(x: stampCenter.x - 48 * scale, y: stampCenter.y + 17 * scale) }
    /// 钢印和详情页一样压在邮票上：印心落在邮票的下沿，上半压着票，下半压进照片。
    var sealSide: CGFloat { 46 * scale }
    var sealCenter: CGPoint { CGPoint(x: stampCenter.x + 2 * scale, y: stampCenter.y + Self.stamp.height / 2 * scale) }
    var mark: CGRect {
        let r = Self.markRadius * markScale
        return CGRect(x: markCenter.x - r, y: markCenter.y - r, width: r * 2, height: r * 2)
    }
    /// 戳压着照片的那一块，照片里的比例坐标。
    var markOnPicture: CGRect {
        let on = mark.intersection(picture)
        return CGRect(x: (on.minX - picture.minX) / picture.width, y: (on.minY - picture.minY) / picture.height, width: on.width / picture.width, height: on.height / picture.height)
    }
}

// MARK: 一张

struct MemoryCard<Photo: View>: View {
    let entry: DiaryEntry
    /// 3 年前的今天 · 京都
    let meta: String
    /// 戳底下那块照片亮不亮：亮的用墨，暗的用白。
    var bright = false
    @ViewBuilder let photo: Photo
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardPressed) private var pressed
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var type: CGFloat = 1
    /// 卡片有多宽：钢印压着照片和卡纸，位置要按宽度算。
    @State private var width: CGFloat = 0

    var body: some View {
        let seal = MemoryCardLayout(width: width)
        VStack(alignment: .leading, spacing: 0) {
            // 照片的高跟着宽走。
            Color.clear
                .aspectRatio(1 / MemoryCardLayout.pictureAspect, contentMode: .fit)
                .overlay { photo }
                .clipped()
                .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5).allowsHitTesting(false) }
                // 钢印只压它碰到的三层：照片、卡纸（一色的，只有明暗）、邮票和戳。
                .steelSeal(at: CGPoint(x: seal.sealCenter.x - MemoryCardLayout.margin, y: seal.sealCenter.y - MemoryCardLayout.margin), side: seal.sealSide, shown: width > 0)
                .padding([.horizontal, .top], MemoryCardLayout.margin)
            message
        }
        .background { sheet.overlay(alignment: .topLeading) { if width > 0 { SteelSealLight(side: seal.sealSide).position(seal.sealCenter) } } }
        .overlay(alignment: .topLeading) {
            GeometryReader { proxy in
                let layout = MemoryCardLayout(width: proxy.size.width)
                postage(layout).steelSeal(at: layout.sealCenter, side: layout.sealSide)
            }
                .allowsHitTesting(false)
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
                .accessibilityHidden(true)
        }
    }

    // MARK: 写字的地方

    private var message: some View {
        let excerpt = DiaryExcerpt(entry), lines = typeSize.isAccessibilitySize ? 3 : 2, pitch = (27 * type).rounded()
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: meta)
                .font(.footnote.weight(.semibold)).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.bottom, 3)
            Group {
                if excerpt.isTagsOnly {
                    HStack(spacing: 6) { ForEach(entry.tags.prefix(3), id: \.self) { TagLabel(name: $0, size: .small) } }
                } else {
                    words(excerpt)
                        .lineHeight(.exact(points: pitch))
                        .lineLimit(lines)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: pitch * CGFloat(lines), alignment: .topLeading)
            // 横格：不管写了几行都印着，几张明信片一样高。
            .background { CardRules(pitch: pitch, count: lines, color: stock().rule, line: stock.pixel * 2) }
        }
        .padding(.leading, MemoryCardLayout.margin + 2)
        // 右下角留给“追加感想”。
        .padding(.trailing, 68)
        .padding(.top, 11)
        .padding(.bottom, 15)
    }

    /// 第一句半粗，接着同一段的余文。
    private func words(_ excerpt: DiaryExcerpt) -> Text {
        let title = Text(verbatim: excerpt.title).font(.diary(17, bold: true)).foregroundStyle(Color.ink)
        let rest = excerpt.rest.split(whereSeparator: \.isNewline).joined(separator: " ")
        guard !rest.isEmpty else { return title }
        // 中文的句号后面不空格。
        let gap = excerpt.title.last?.isASCII == true ? " " : ""
        return Text("\(title)\(Text(verbatim: gap + rest).font(.diary(17)).foregroundStyle(Color.inkSecondary))")
    }

    // MARK: 纸、票、戳

    private var sheet: some View {
        let dark = scheme == .dark, inks = stock()
        return PaperCanvas(drawing: CardSheetDrawing(radius: MemoryCardLayout.corner, paper: inks.ticket(dark: dark), inks: inks, pixel: stock.pixel, pressed: pressed)).equatable()
            .cardShadow(dark: dark, pressed: pressed)
    }

    private func postage(_ layout: MemoryCardLayout) -> some View {
        let moment = PostageStamp.moment(of: entry), s = layout.scale
        return ZStack(alignment: .topLeading) {
            // 这一页别处有刻字的印，票上的太阳只是一轮红日。
            PostageStamp(moment: moment, carved: false, scale: s).position(layout.stampCenter)
            // 每年都是同一个月日，不同的是哪一年：年份放正中，月日在上半圈。
            Postmark(place: DiaryDates.postmark(entry.displayDate), date: DiaryDates.year(entry.displayDate), scale: layout.markScale)
                .hidden()
                .overlay { ink(layout, night: moment.night) }
                .position(layout.markCenter)
        }
    }

    /// 压在照片上的看照片亮不亮，压在邮票上的看票面是不是夜里。
    private func ink(_ layout: MemoryCardLayout, night: Bool) -> some View {
        let side = layout.mark.width * 1.1
        let stamp = Rectangle()
            .frame(width: MemoryCardLayout.stamp.width * layout.scale, height: MemoryCardLayout.stamp.height * layout.scale)
            .rotationEffect(PostageStamp.tilt)
            .offset(x: layout.stampCenter.x - layout.markCenter.x, y: layout.stampCenter.y - layout.markCenter.y)
        return ZStack {
            Postmark.Ink.onPhoto(bright: bright)
            stamp.blendMode(.destinationOut)
            Postmark.Ink.onStamp(night: night).mask { stamp }
        }
        .compositingGroup()
        .frame(width: side, height: side)
        .mask { Postmark(place: DiaryDates.postmark(entry.displayDate), date: DiaryDates.year(entry.displayDate), scale: layout.markScale) }
    }
}

/// 一张明信片的纸：右下一线侧面、纸、纸边。
struct CardSheetDrawing: PaperDrawing, Equatable {
    var radius: CGFloat
    let paper: Color
    let inks: PaperInks
    let pixel: CGFloat
    var pressed = false

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let sheet = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: radius)
        var out: [TagDrawing.Mark] = []
        if !pressed { out.append(.init(name: "side", path: sheet.applying(CGAffineTransform(translationX: pixel, y: pixel * 2)), color: inks.side)) }
        out.append(.init(name: "paper", path: sheet, color: paper))
        out.append(.init(name: "edge", path: sheet, color: inks.edge, line: StrokeStyle(lineWidth: pixel)))
        return out
    }
}

/// 几道横格，隔一行一道。
struct CardRules: View {
    let pitch: CGFloat
    let count: Int
    let color: Color
    let line: CGFloat

    var body: some View {
        Canvas { context, size in
            var path = Path()
            for i in 1...max(count, 1) {
                let y = pitch * CGFloat(i) - line
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(color), lineWidth: line)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
