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
