import SealKit
import SwiftUI

// MARK: 邮票

/// 贴在角上的小邮票：齿孔边的纸，票面是图标那幅画，天色按拍照的钟点。
struct PostageStamp: View {
    let moment: SceneMoment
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
    static func moment(of entry: DiaryEntry) -> SceneMoment {
        guard let taken = entry.creationDate else { return SceneMoment(entry.displayDate) }
        var calendar = Calendar.diary
        if let zone = entry.timeZoneID.flatMap(TimeZone.init(identifier:)) { calendar.timeZone = zone }
        return SceneMoment(taken, calendar: calendar)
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

    /// 邮戳的墨只有这一份，不用朱红：压在照片上的看照片亮不亮，压在邮票上的看票面是不是夜里，落在纸上的跟纸上的字一个颜色。
    enum Ink {
        /// 照片上：亮的地方用墨，暗的地方用白。
        static func onPhoto(bright: Bool) -> Color { bright ? Color.navy.opacity(0.72) : Color.white.opacity(0.9) }
        /// 邮票上：夜里的票面是深的，换成月白。
        static func onStamp(night: Bool) -> Color { (night ? Color(red: 0.86, green: 0.91, blue: 0.95) : Color.navy).opacity(0.68) }
        /// 纸上：`ink` 是这张纸上的字色（深色下纸是暗的，字是浅的）。
        static func onPaper(_ ink: Color) -> Color { ink.opacity(0.72) }
    }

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

extension View {
    /// 钢戳砸下去留的压痕，垫在墨的下面。用在一枚单色的戳上：线是凹下去的，背光的一侧（左上）暗一线，迎光的一侧（右下）亮一线。
    /// 只是两道错开的影子，边是干净的，不加纹理、不做旧。
    func postmarkDent(scale: CGFloat) -> some View {
        let d = 0.9 * max(scale, 0.8)
        return ZStack {
            foregroundStyle(Color.black.opacity(0.34)).offset(x: -d, y: -d)
            foregroundStyle(Color.white.opacity(0.85)).offset(x: d, y: d)
        }
    }
}

extension Postmark {
    /// 用一种墨盖下去的戳：墨，和它下面的压痕。一枚戳压着两种底（照片和邮票）的地方自己分墨，压痕同样垫 `postmarkDent`。
    func struck(_ ink: Color) -> some View {
        foregroundStyle(ink).background { postmarkDent(scale: scale) }
    }
}
