import Photos
import SealKit
import SwiftUI

/// 详情页的照片是一张明信片：照片嵌在纸卡里，右上角贴一枚小邮票，票角压一枚邮戳。
/// 票上的太阳就是这一篇写了的那轮日；这一页别处已经盖着今天的印时，它只是一轮红日，不再刻字。
struct Postcard<Photo: View>: View {
    let entry: DiaryEntry
    let layout: PostcardLayout
    /// 票上的太阳刻不刻印面：一屏最多一枚刻字的印。
    var carved = true
    /// 太阳升到哪儿；新写的一篇落印时才升起来。
    var rise: CGFloat = 1
    /// 邮票和邮戳露不露出来：视频放着的时候让开，不挡播放器右上角的按钮。
    var stamped = true
    @ViewBuilder var photo: Photo
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 邮戳盖下去了。只在进这一页时盖一次。
    @State private var pressed = false
    /// 邮戳压着的那块照片亮不亮：亮的用墨，暗的用白，都读得出。
    @State private var brightUnderMark = false

    var body: some View {
        let dark = colorScheme == .dark
        photo
            .frame(width: layout.photo.width, height: layout.photo.height)
            .clipShape(.rect(cornerRadius: 2))
            // 天空是白的照片，边也看得出来。
            .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Color.photoRim, lineWidth: 0.5).allowsHitTesting(false) }
            .frame(width: layout.card.width, height: layout.card.height)
            .background {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.paperCard)
                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.rim, lineWidth: 0.5) }
                    .shadow(color: .black.opacity(dark ? 0.4 : 0.10), radius: 6, y: 3)
            }
            .overlay(alignment: .topLeading) { postage }
            .task(id: entry.id) {
                for await image in AssetImages.shared.images(for: entry.id, pixelSize: CGSize(width: 96, height: 96), contentMode: .aspectFit) {
                    brightUnderMark = Postmark.isBright(image, in: layout.markOnPhoto)
                }
            }
            .task {
                guard !pressed else { return }
                try? await Task.sleep(for: .milliseconds(150))
                withAnimation(reduceMotion ? nil : .drawer) { pressed = true }
            }
    }

    /// 邮票和邮戳：装饰，对旁白隐藏，点按落到照片上。
    private var postage: some View {
        let moment = PostageStamp.moment(of: entry), down = pressed || reduceMotion
        return ZStack(alignment: .topLeading) {
            PostageStamp(moment: moment, carved: carved, rise: rise, scale: layout.scale)
                .position(layout.stampCenter)
            Postmark(place: Postmark.legend(for: entry), date: DiaryDates.postmark(entry.displayDate), year: DiaryDates.year(entry.displayDate), scale: layout.scale)
                .modifier(PostmarkInk(night: moment.night, bright: brightUnderMark, layout: layout))
                .scaleEffect(down ? 1 : 1.25)
                .opacity(down ? 1 : 0)
                .position(layout.markCenter)
        }
        .frame(width: layout.card.width, height: layout.card.height)
        .opacity(stamped ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: stamped)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 明信片的尺寸：照片完整显示，最高占可用高度的 55%；纸卡跟着照片走，四周留一样宽的纸边。
struct PostcardLayout {
    static let margin: CGFloat = 14
    /// 照片和纸卡的大小。
    let photo: CGSize
    let card: CGSize

    init(viewport: CGSize, ratio: CGFloat) {
        let widest = max(viewport.width - (Metrics.page - 4) * 2 - Self.margin * 2, 1)
        let height = min(widest / ratio, max(viewport.height * 0.55, 1)).rounded()
        photo = CGSize(width: min(widest, height * ratio).rounded(), height: height)
        // 很窄的长图、很扁的全景：纸卡留出贴票盖戳的地方。
        card = CGSize(width: max(photo.width, 118) + Self.margin * 2, height: max(photo.height, 72) + Self.margin * 2)
    }

    /// 邮票和邮戳放大多少：宽屏上纸卡超过 520 宽时跟着长，最多 1.5 倍。
    var scale: CGFloat { min(max(card.width / 520, 1), 1.5) }
    /// 邮票压在右上角，一多半盖在照片上。
    var stampCenter: CGPoint { CGPoint(x: card.width - (6 + PostageStamp.size.width / 2) * scale, y: (6 + PostageStamp.size.height / 2) * scale) }
    /// 邮戳压着邮票的左下角。正中的日期刚好让开票边，整个落在照片上，读得出来。
    var markCenter: CGPoint { CGPoint(x: stampCenter.x - 42 * scale, y: stampCenter.y + 20 * scale) }

    /// 邮戳压着照片的那一块，照片里的比例坐标。
    var markOnPhoto: CGRect {
        let origin = CGPoint(x: (card.width - photo.width) / 2, y: (card.height - photo.height) / 2), side = Postmark.diameter * scale
        let mark = CGRect(x: markCenter.x - side / 2 - origin.x, y: markCenter.y - side / 2 - origin.y, width: side, height: side)
        let covered = mark.intersection(CGRect(origin: .zero, size: photo))
        guard !covered.isNull, !covered.isEmpty else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return CGRect(x: covered.minX / photo.width, y: covered.minY / photo.height,
                      width: covered.width / photo.width, height: covered.height / photo.height)
    }
}

// MARK: 邮票

/// 贴在角上的小邮票：齿孔边的纸，票面是图标那幅画，天色按拍照的钟点。
struct PostageStamp: View {
    let moment: SceneCard.Moment
    var carved = true
    var rise: CGFloat = 1
    /// 直接按放大后的尺寸画，不是画好再拉大。
    var scale: CGFloat = 1
    @Environment(\.sealFace) private var face
    @Environment(\.displayScale) private var displayScale

    static let size = CGSize(width: 46, height: 56)
    static let tilt: Angle = .degrees(3)

    var body: some View {
        StampEdge(radius: 1.5 * scale)
            .fill(Color(cgColor: MarkPalette.rgb(moment.look.paper)))
            .overlay {
                // 取景放大一点：小票上也看得清雪顶和太阳。
                ScenePicture(rise: rise, climb: moment.yearProgress, look: moment.look, night: moment.night, drift: moment.drift,
                             sun: carved ? ScenePicture.sun(face, night: moment.night, pixels: Int(24 * scale * displayScale)) : nil, zoom: 1.5, left: 0.30)
                    .clipShape(.rect(cornerRadius: 0.5))
                    .padding(4 * scale)
            }
            .frame(width: Self.size.width * scale, height: Self.size.height * scale)
            // 先画成一张图再转：不然齿孔和票面的边转过以后是锯齿。四周多留一点，图自己的边不露出来。
            .padding(2)
            .drawingGroup()
            .padding(-2)
            .shadow(color: .black.opacity(0.22), radius: 1.5 * scale, y: scale)
            .rotationEffect(Self.tilt)
    }

    /// 这张照片是几点拍的，按拍摄地的钟点取天色；没有拍摄时间就是那天的正午。
    static func moment(of entry: DiaryEntry) -> SceneCard.Moment {
        guard let taken = entry.creationDate else { return SceneCard.Moment(entry.displayDate) }
        var calendar = Calendar.diary
        if let zone = entry.timeZoneID.flatMap(TimeZone.init(identifier:)) { calendar.timeZone = zone }
        return SceneCard.Moment(taken, calendar: calendar)
    }
}

// MARK: 邮戳

/// 圆形日期戳：双线圆，上半圈是地点（没有就是年份），正中是日期，下半圈三道波浪。单色，颜色由外面给。
struct Postmark: View {
    /// 上半圈的字：地点，没有就是年份（`legend(for:)`）。
    let place: String
    let date: String
    /// 地点怎么都排不下时换成它。
    var year: String?
    var scale: CGFloat = 1

    static func legend(for entry: DiaryEntry) -> String { entry.placeName ?? DiaryDates.year(entry.displayDate) }

    static let diameter: CGFloat = 54
    static let tilt: Angle = .degrees(-12)

    var body: some View {
        Canvas { context, canvas in
            // 按 54 见方的尺寸画，整个放大：字和线还是矢量，不糊。
            var context = context
            context.scaleBy(x: scale, y: scale)
            let size = CGSize(width: canvas.width / scale, height: canvas.height / scale)
            let c = CGPoint(x: size.width / 2, y: size.height / 2), ink = GraphicsContext.Shading.foreground
            for (radius, line) in [(size.width / 2 - 0.75, 1.4), (size.width / 2 - 3.2, 0.7)] as [(CGFloat, CGFloat)] {
                context.stroke(Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)), with: ink, lineWidth: line)
            }
            context.draw(Text(verbatim: date).font(.system(size: 12, weight: .bold, design: .rounded)), at: CGPoint(x: c.x, y: c.y + 0.5))
            // 三道波浪，越往下越短。
            for (y, half) in [(10.0, 15.0), (13.6, 12.5), (17.2, 9.0)] as [(CGFloat, CGFloat)] {
                var wave = Path()
                for i in 0...40 {
                    let x = -half + half * 2 * CGFloat(i) / 40
                    let p = CGPoint(x: c.x + x, y: c.y + y + sin(x * .pi / 3) * 0.9)
                    if i == 0 { wave.move(to: p) } else { wave.addLine(to: p) }
                }
                context.stroke(wave, with: ink, style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            }
            if let fitted = Self.fit(place, year: year) { arc(fitted, around: c, in: context) }
        }
        .frame(width: Self.diameter * scale, height: Self.diameter * scale)
        .rotationEffect(Self.tilt)
    }

    /// 上半圈排得下的字和字号。
    struct Arc: Equatable {
        let text: String
        let size: CGFloat
    }

    /// 上半圈字的中线半径，和能排字的弧长。
    private static let arcRadius: CGFloat = diameter / 2 - 8.2
    private static let arcRoom: CGFloat = arcRadius * Angle.degrees(148).radians
    private static let largest: CGFloat = 7.5

    /// 地名先缩字号，最小到 0.75 倍；还排不下就只取逗号前的部分、再只取第一个词；仍不行排年份。不截断，不加省略号。
    static func fit(_ place: String, year: String?) -> Arc? {
        let full = place.trimmingCharacters(in: .whitespaces)
        let head = full.split(whereSeparator: { ",，、".contains($0) }).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? full
        let word = head.split(separator: " ").first.map(String.init) ?? head
        for text in [full, head, word, year ?? ""] where !text.isEmpty {
            for step in [1, 0.92, 0.84, 0.75] as [CGFloat] where widths(text, largest * step).reduce(0, +) <= arcRoom {
                return Arc(text: text, size: largest * step)
            }
        }
        return nil
    }

    private static func widths(_ text: String, _ size: CGFloat) -> [CGFloat] {
        let system = UIFont.systemFont(ofSize: size, weight: .bold)
        let font = system.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? system
        return text.map { max((String($0) as NSString).size(withAttributes: [.font: font]).width, size * 0.28) + size * 0.06 }
    }

    /// 地点沿上半圈排：一个字一个字转过去放。
    private func arc(_ arc: Arc, around c: CGPoint, in context: GraphicsContext) {
        let widths = Self.widths(arc.text, arc.size), radius = Self.arcRadius
        var angle = -widths.reduce(0, +) / radius / 2
        for (letter, width) in zip(arc.text, widths) {
            angle += width / radius / 2
            var turned = context
            turned.translateBy(x: c.x + sin(angle) * radius, y: c.y - cos(angle) * radius)
            turned.rotate(by: .radians(angle))
            turned.draw(Text(String(letter)).font(.system(size: arc.size, weight: .bold, design: .rounded)), at: .zero)
            angle += width / radius / 2
        }
    }

    /// 照片上这一块（比例坐标）的平均亮度过没过半。
    nonisolated static func isBright(_ image: UIImage, in region: CGRect) -> Bool {
        guard let source = image.cgImage else { return false }
        let w = CGFloat(source.width), h = CGFloat(source.height), side = 8
        let crop = CGRect(x: region.minX * w, y: region.minY * h, width: max(region.width * w, 1), height: max(region.height * h, 1)).integral
        guard let part = source.cropping(to: crop) else { return false }
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer in
            guard let cg = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            cg.interpolationQuality = .medium
            cg.draw(part, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return false }
        let total = stride(from: 0, to: bytes.count, by: 4).reduce(0.0) {
            $0 + 0.299 * Double(bytes[$1]) + 0.587 * Double(bytes[$1 + 1]) + 0.114 * Double(bytes[$1 + 2])
        }
        return total / Double(side * side) / 255 > 0.55
    }
}

/// 邮戳的颜色：压在票上的是墨；压在照片上的看照片，亮的地方用墨，暗的地方用白。不用朱红。
private struct PostmarkInk: ViewModifier {
    let night: Bool
    let bright: Bool
    let layout: PostcardLayout

    func body(content: Content) -> some View {
        let side = Postmark.diameter * layout.scale * 1.1
        ZStack {
            bright ? Color(red: 0.08, green: 0.14, blue: 0.23).opacity(0.72) : Color.white.opacity(0.9)
            Rectangle()
                .fill(.black)
                .frame(width: PostageStamp.size.width * layout.scale, height: PostageStamp.size.height * layout.scale)
                .rotationEffect(PostageStamp.tilt)
                .offset(x: layout.stampCenter.x - layout.markCenter.x, y: layout.stampCenter.y - layout.markCenter.y)
                .blendMode(.destinationOut)
            (night ? Color(red: 0.86, green: 0.91, blue: 0.95) : Color(red: 0.08, green: 0.14, blue: 0.23)).opacity(0.68)
                .mask {
                    Rectangle()
                        .frame(width: PostageStamp.size.width * layout.scale, height: PostageStamp.size.height * layout.scale)
                        .rotationEffect(PostageStamp.tilt)
                        .offset(x: layout.stampCenter.x - layout.markCenter.x, y: layout.stampCenter.y - layout.markCenter.y)
                }
        }
        .compositingGroup()
        .frame(width: side, height: side)
        .mask { content }
    }
}

// MARK: 下拉

/// 在顶上往下拉：整张卡跟着手轻轻放大一点，照片始终在纸边里。减少动态效果时只跟着滚动。
struct PostcardPull: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.visualEffect { [reduceMotion] content, geo in
            let pull = reduceMotion ? 0 : max(0, geo.frame(in: .scrollView(axis: .vertical)).minY)
            // 最多放大到 1.04 倍，离屏幕边还留着缝。
            return content.scaleEffect(1 + 0.04 * (1 - exp(-pull / 160)))
        }
    }
}
