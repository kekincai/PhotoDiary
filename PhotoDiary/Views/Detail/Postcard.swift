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
    /// 照片是不是 SwiftUI 自己画的。实况照片和视频是系统画的，钢印压不动它，只能在上面叠一层明暗。
    var flatPhoto = true
    @ViewBuilder var photo: Photo
    @Environment(\.colorScheme) private var colorScheme
    @Paper private var stock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 邮戳盖下去了。只在进这一页时盖一次。
    @State private var pressed = false
    /// 邮戳压着的那块照片亮不亮：亮的用墨，暗的用白，都读得出。
    @State private var brightUnderMark = false

    var body: some View {
        let dark = colorScheme == .dark, inks = stock()
        photo
            .frame(width: layout.photo.width, height: layout.photo.height)
            // 天空是白的照片，边也看得出来。
            // 照片在纸窗底下：窗口的上沿、左沿在照片上投一道影。
            .overlay {
                ZStack {
                    LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .top, endPoint: .bottom).frame(height: 4).frame(maxHeight: .infinity, alignment: .top)
                    LinearGradient(colors: [.black.opacity(0.30), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 3.5).frame(maxWidth: .infinity, alignment: .leading)
                    Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5)
                }
                .allowsHitTesting(false)
            }
            .padding(.top, layout.photoOrigin.y)
            .frame(width: layout.card.width, height: layout.card.height, alignment: .top)
            // 钢印跨着照片、裱纸、邮票三层：每层各压一遍，位置是同一个。
            .modifier(SealedPhoto(layout: layout, flat: flatPhoto, shown: stamped))
            .background { Mounting(layout: layout, dark: dark, date: DiaryDates.full(entry.day)).steelSeal(at: layout.sealCenter, side: layout.sealSide, shown: stamped).accessibilityHidden(true) }
            .background {
                ZStack {
                    // 卡纸有厚度：下沿露出一线侧面。
                    RoundedRectangle(cornerRadius: 3).fill(inks.edge).offset(y: 1.5)
                    // 和纸：比页面暖一点的白，带一层细的纸纹和纤维。
                    RoundedRectangle(cornerRadius: 3).fill(Mounting.paper(dark))
                        .colorEffect(ShaderLibrary.paperGrain(.float(dark ? 0.05 : 0.06)))
                    RoundedRectangle(cornerRadius: 3).strokeBorder(Color.rim, lineWidth: 0.5)
                }
                .compositingGroup()
                .steelSeal(at: layout.sealCenter, side: layout.sealSide, shown: stamped)
                // 两层影：贴着纸边的一道实的，外面一圈虚的。
                .shadow(color: dark ? .black.opacity(0.45) : Color.ink.opacity(0.16), radius: 1.2, y: 1)
                .shadow(color: dark ? .black.opacity(0.35) : Color.ink.opacity(0.10), radius: 12, y: 7)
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
            if let place = entry.placeName {
                TitleSlip(name: place, dark: colorScheme == .dark)
                    .offset(x: layout.photoOrigin.x + 10, y: layout.photoOrigin.y + 10)
            }
            PostageStamp(moment: moment, carved: carved, rise: rise, scale: layout.scale)
                .position(layout.stampCenter)
            Postmark(place: Postmark.legend(for: entry), date: DiaryDates.postmark(entry.displayDate), year: DiaryDates.year(entry.displayDate), scale: layout.scale)
                .modifier(PostmarkInk(night: moment.night, bright: brightUnderMark, layout: layout))
                .scaleEffect(down ? 1 : 1.25)
                .opacity(down ? 1 : 0)
                .position(layout.markCenter)
        }
        .frame(width: layout.card.width, height: layout.card.height)
        .steelSeal(at: layout.sealCenter, side: layout.sealSide)
        .opacity(stamped ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: stamped)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 钢印落在照片上的那一块。照片是 SwiftUI 画的就压它本身；是系统画的（实况照片、视频）只叠明暗，裁在照片的范围里。
private struct SealedPhoto: ViewModifier {
    let layout: PostcardLayout
    let flat: Bool
    let shown: Bool

    func body(content: Content) -> some View {
        if flat {
            content.steelSeal(at: layout.sealCenter, side: layout.sealSide, shown: shown)
        } else {
            content.overlay {
                SteelSealLight(side: layout.sealSide).position(layout.sealCenter)
                    .frame(width: layout.card.width, height: layout.card.height)
                    .mask(alignment: .topLeading) {
                        Rectangle().frame(width: layout.photo.width, height: layout.photo.height).offset(x: layout.photoOrigin.x, y: layout.photoOrigin.y)
                    }
                    .opacity(shown ? 1 : 0)
            }
        }
    }
}

/// 明信片的尺寸：照片完整显示，最高占可用高度的 66%；纸卡跟着照片走，照掛轴的裱法留边（见 Mounting）。
struct PostcardLayout {
    /// 左右和上面的纸边：刚够放下两道框线。
    static let margin: CGFloat = 13
    /// 下面的纸边宽一些，框线的断口里嵌日期。
    static let foot: CGFloat = 25
    /// 照片和纸卡的大小。
    let photo: CGSize
    let card: CGSize

    /// `share`：照片最高占可用高度的几成。和正文并排时（`DetailSpread`）给的就是照片能用的高，占满。
    init(viewport: CGSize, ratio: CGFloat, share: CGFloat = 0.66) {
        let widest = max(viewport.width - (Metrics.page - 4) * 2 - Self.margin * 2, 1)
        let height = min(widest / ratio, max(viewport.height * share, 1)).rounded()
        photo = CGSize(width: min(widest, height * ratio).rounded(), height: height)
        // 很窄的长图、很扁的全景：纸卡留出贴票盖戳的地方。
        card = CGSize(width: max(photo.width, 118) + Self.margin * 2, height: max(photo.height, 72) + Self.margin + Self.foot)
    }

    /// 照片在纸卡上的左上角：左右居中，上面只留一道纸边，下面多留的是放日期的。
    var photoOrigin: CGPoint { CGPoint(x: (card.width - photo.width) / 2, y: (card.height - Self.margin - Self.foot - photo.height) / 2 + Self.margin) }
    /// 邮票和邮戳放大多少：宽屏上纸卡超过 520 宽时跟着长，最多 1.5 倍。
    var scale: CGFloat { min(max(card.width / 520, 1), 1.5) }
    /// 邮票压在右上角，一多半盖在照片上。
    var stampCenter: CGPoint { CGPoint(x: card.width - (6 + PostageStamp.size.width / 2) * scale, y: (6 + PostageStamp.size.height / 2) * scale) }
    /// 邮戳压着邮票的左下角。正中的日期刚好让开票边，整个落在照片上，读得出来。
    var markCenter: CGPoint { CGPoint(x: stampCenter.x - 42 * scale, y: stampCenter.y + 20 * scale) }
    /// 钢印压在邮票上：印心落在邮票的下沿，上半压着票，下半压进照片。
    var sealSide: CGFloat { 46 * scale }
    var sealCenter: CGPoint { CGPoint(x: stampCenter.x + 2 * scale, y: stampCenter.y + PostageStamp.size.height / 2 * scale) }

    /// 邮戳压着照片的那一块，照片里的比例坐标。
    var markOnPhoto: CGRect {
        let origin = photoOrigin, side = Postmark.diameter * scale
        let mark = CGRect(x: markCenter.x - side / 2 - origin.x, y: markCenter.y - side / 2 - origin.y, width: side, height: side)
        let covered = mark.intersection(CGRect(origin: .zero, size: photo))
        guard !covered.isNull, !covered.isEmpty else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return CGRect(x: covered.minX / photo.width, y: covered.minY / photo.height,
                      width: covered.width / photo.width, height: covered.height / photo.height)
    }
}

/// 照片的框是日本印刷品上的子持罫：外粗内细两道藏青线，四个角斜着削掉（隅切），削口上各嵌一粒菱；
/// 照片贴身再一道细线，下边的线中间断开，嵌这一天的日期。
struct Mounting: View {
    let layout: PostcardLayout
    let dark: Bool
    let date: String

    /// 隅切：四个角斜着削掉一块。
    static func chamfered(_ r: CGRect, _ n: CGFloat) -> Path {
        Path { p in
            p.addLines([CGPoint(x: r.minX + n, y: r.minY), CGPoint(x: r.maxX - n, y: r.minY), CGPoint(x: r.maxX, y: r.minY + n), CGPoint(x: r.maxX, y: r.maxY - n),
                        CGPoint(x: r.maxX - n, y: r.maxY), CGPoint(x: r.minX + n, y: r.maxY), CGPoint(x: r.minX, y: r.maxY - n), CGPoint(x: r.minX, y: r.minY + n)])
            p.closeSubpath()
        }
    }

    static func indigo(_ dark: Bool) -> Color { dark ? Color(red: 0.42, green: 0.58, blue: 0.78) : Color(red: 0.13, green: 0.24, blue: 0.40) }
    static func paper(_ dark: Bool) -> Color { dark ? Color(red: 0.15, green: 0.21, blue: 0.29) : Color(red: 0.975, green: 0.966, blue: 0.944) }

    /// 活版印的线：铅条把纸压下去一点，墨在凹槽里。槽的左上沿背光是暗的，右下沿迎光是亮的，墨色上深下浅。
    static func pressed(_ context: inout GraphicsContext, _ path: Path, width: CGFloat, in rect: CGRect, dark: Bool) {
        let lip = max(0.5, width * 0.45)
        context.stroke(path.offsetBy(dx: lip, dy: lip), with: .color(.white.opacity(dark ? 0.10 : 0.95)), lineWidth: width)
        context.stroke(path.offsetBy(dx: -lip * 0.7, dy: -lip * 0.7), with: .color(.black.opacity(dark ? 0.55 : 0.26)), lineWidth: width)
        let deep = dark ? Color(red: 0.34, green: 0.50, blue: 0.72) : Color(red: 0.09, green: 0.17, blue: 0.31)
        let pale = dark ? Color(red: 0.50, green: 0.66, blue: 0.84) : Color(red: 0.19, green: 0.32, blue: 0.50)
        context.stroke(path, with: .linearGradient(Gradient(colors: [deep, pale, deep]), startPoint: CGPoint(x: rect.minX, y: rect.minY), endPoint: CGPoint(x: rect.maxX, y: rect.maxY)), lineWidth: width)
    }

    var body: some View {
        let card = CGRect(origin: .zero, size: layout.card)
        let photo = CGRect(origin: layout.photoOrigin, size: layout.photo)
        let indigo = Self.indigo(dark), paper = Self.paper(dark)
        Canvas { context, _ in
            let outer = card.insetBy(dx: 6, dy: 6), inner = outer.insetBy(dx: 3.6, dy: 3.6)
            // 日期：字也是压进纸里的。先量宽度，下边的线在这里断开。
            let words = Text(date).font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
            let w = min(context.resolve(words).measure(in: card.size).width + 18, inner.width - 30), y = inner.maxY
            var lines = context
            lines.clip(to: Path(CGRect(x: card.midX - w / 2, y: y - 9, width: w, height: 18)), options: .inverse)
            Self.pressed(&lines, Self.chamfered(outer, 7), width: 1.8, in: card, dark: dark)
            Self.pressed(&lines, Self.chamfered(inner, 5.2), width: 0.6, in: card, dark: dark)
            for (x, y) in [(outer.minX, outer.minY), (outer.maxX, outer.maxY), (outer.minX, outer.maxY), (outer.maxX, outer.minY)] {
                let c = CGPoint(x: x + (x < card.midX ? 1.2 : -1.2), y: y + (y < card.midY ? 1.2 : -1.2)), d: CGFloat = 2.3
                let gem = Path { $0.addLines([CGPoint(x: c.x, y: c.y - d), CGPoint(x: c.x + d, y: c.y), CGPoint(x: c.x, y: c.y + d), CGPoint(x: c.x - d, y: c.y)]); $0.closeSubpath() }
                context.fill(gem.offsetBy(dx: 0.6, dy: 0.6), with: .color(.white.opacity(dark ? 0.1 : 0.95)))
                context.fill(gem, with: .color(indigo))
            }
            context.draw(context.resolve(words.foregroundColor(.white.opacity(dark ? 0.12 : 0.95))), at: CGPoint(x: card.midX + 0.5, y: y - 1), anchor: .center)
            context.draw(context.resolve(words.foregroundColor(indigo)), at: CGPoint(x: card.midX, y: y - 1.5), anchor: .center)
            // 纸窗：纸是有厚度的，窗口四边斜着切下去（斜口）。上、左两面背光，下、右两面迎光。
            let t: CGFloat = 3, lipOuter = photo.insetBy(dx: -t, dy: -t)
            func face(_ points: [CGPoint], _ color: Color) { context.fill(Path { $0.addLines(points); $0.closeSubpath() }, with: .color(color)) }
            let shade = Color.black.opacity(dark ? 0.5 : 0.20), dusk = Color.black.opacity(dark ? 0.38 : 0.12), light = Color.white.opacity(dark ? 0.10 : 1), glow = Color.white.opacity(dark ? 0.06 : 0.75)
            context.fill(Path(lipOuter), with: .color(paper))
            face([CGPoint(x: lipOuter.minX, y: lipOuter.minY), CGPoint(x: lipOuter.maxX, y: lipOuter.minY), CGPoint(x: photo.maxX, y: photo.minY), CGPoint(x: photo.minX, y: photo.minY)], shade)
            face([CGPoint(x: lipOuter.minX, y: lipOuter.minY), CGPoint(x: photo.minX, y: photo.minY), CGPoint(x: photo.minX, y: photo.maxY), CGPoint(x: lipOuter.minX, y: lipOuter.maxY)], dusk)
            face([CGPoint(x: lipOuter.minX, y: lipOuter.maxY), CGPoint(x: photo.minX, y: photo.maxY), CGPoint(x: photo.maxX, y: photo.maxY), CGPoint(x: lipOuter.maxX, y: lipOuter.maxY)], light)
            face([CGPoint(x: lipOuter.maxX, y: lipOuter.minY), CGPoint(x: lipOuter.maxX, y: lipOuter.maxY), CGPoint(x: photo.maxX, y: photo.maxY), CGPoint(x: photo.maxX, y: photo.minY)], glow)
            // 斜口外沿一线：切口的棱。
            context.stroke(Path(lipOuter), with: .color(Color.black.opacity(dark ? 0.5 : 0.16)), lineWidth: 0.5)
        }
        .frame(width: card.width, height: card.height)
        .allowsHitTesting(false)
    }
}

/// 题签：照片左上角一枚竖排的地名，和框是同一种削角、同一种两道线。
private struct TitleSlip: View {
    let name: String
    let dark: Bool

    var body: some View {
        let letters = Array(name.prefix(6)), indigo = Mounting.indigo(dark)
        let size = CGSize(width: 24, height: CGFloat(letters.count) * 15 + 14), box = CGRect(origin: .zero, size: size)
        VStack(spacing: 1) { ForEach(Array(letters.enumerated()), id: \.offset) { Text(String($0.element)) } }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(indigo)
            .frame(width: size.width, height: size.height)
            .background {
                // 另贴上去的一小张纸：比卡纸白一点，有自己的厚度和影子；线同样是压出来的。
                ZStack {
                    Mounting.chamfered(box, 4).fill(.black.opacity(dark ? 0.5 : 0.28)).offset(y: 1.2).blur(radius: 1.2)
                    Mounting.chamfered(box, 4).fill(dark ? Color(red: 0.19, green: 0.26, blue: 0.35) : Color(red: 0.995, green: 0.99, blue: 0.975))
                        .colorEffect(ShaderLibrary.paperGrain(.float(0.05)))
                    Canvas { context, _ in
                        var lines = context
                        Mounting.pressed(&lines, Mounting.chamfered(box.insetBy(dx: 1.6, dy: 1.6), 3.4), width: 1.1, in: box, dark: dark)
                        Mounting.pressed(&lines, Mounting.chamfered(box.insetBy(dx: 3.6, dy: 3.6), 2.4), width: 0.4, in: box, dark: dark)
                    }
                }
            }
    }
}

/// 邮戳的颜色（`Postmark.Ink`）：照片上的一种，压到邮票上的那一角换一种。
private struct PostmarkInk: ViewModifier {
    let night: Bool
    let bright: Bool
    let layout: PostcardLayout

    func body(content: Content) -> some View {
        let side = Postmark.diameter * layout.scale * 1.1
        ZStack {
            Postmark.Ink.onPhoto(bright: bright)
            Rectangle()
                .fill(.black)
                .frame(width: PostageStamp.size.width * layout.scale, height: PostageStamp.size.height * layout.scale)
                .rotationEffect(PostageStamp.tilt)
                .offset(x: layout.stampCenter.x - layout.markCenter.x, y: layout.stampCenter.y - layout.markCenter.y)
                .blendMode(.destinationOut)
            Postmark.Ink.onStamp(night: night)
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
