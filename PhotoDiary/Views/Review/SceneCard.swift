import SealKit
import SwiftUI

/// 回顾页顶上的那幅画：图标邮票里的富士山，在这里是活的。
/// 今天写了，太阳（那枚印）才从山肩后面升起来；两个人在登山道上的位置是今年走到了第几天；天色跟着钟点走，春天飘樱、冬天飘雪。
/// 点一下画，太阳重新升一次，两个人往上走一步再回来。今天还没写时，点左下那行字去写。
struct SceneCard: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.sealFace) private var face
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var rise: CGFloat = 0
    @State private var replay = Replay()

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let moment = Moment(timeline.date)
            ScenePicture(rise: rise, replay: CGFloat(replay.count), climb: moment.yearProgress, look: moment.look, night: moment.night,
                         drift: moment.drift, sun: ScenePicture.sun(face, night: moment.night, pixels: Int(120 * displayScale)))
                .aspectRatio(1 / (1 - StampScene.liveTop), contentMode: .fit)
                .contentShape(.rect)
                .onTapGesture(perform: play)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityIdentifier("review.scene")
                // 没写的时候左下那行字是按钮，话都在它上面，画不再念一遍。
                .accessibilityHidden(!store.wroteToday)
                .overlay(alignment: .bottomLeading) { caption }
                .clipShape(.rect(cornerRadius: Metrics.Radius.hero, style: .continuous))
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Metrics.page)
        .onAppear { rise = store.wroteToday ? 1 : 0 }
        .onChange(of: store.wroteToday) { _, wrote in
            // 写下今天的那一刻，太阳升起来。
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.6)) { rise = wrote ? 1 : 0 }
        }
    }

    private func play() {
        guard replay.tap(reduceMotion: reduceMotion) else { return }
        withAnimation(.linear(duration: Replay.duration)) { replay.start() } completion: { replay.finish() }
    }

    /// 今天写了就只是一行字；没写时后面多一个小箭头，点它去选照片（和“+”同一个入口）。
    @ViewBuilder private var caption: some View {
        if store.wroteToday {
            count.accessibilityHidden(true)
        } else {
            Button { router.showAddFromPhotos = true } label: {
                HStack(spacing: -10) {
                    count
                    Image("glyph.chevron.right")
                        .font(.numeral(13, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(.white)
                        .padding(.trailing, 16)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.press)
            .accessibilityLabel(label)
            .accessibilityHint(Text("从照片写日记"))
            .accessibilityIdentifier("review.write")
        }
    }

    /// 画上只有一个数：今年写了几天。
    private var count: some View {
        Text("今年写了 \(store.daysWrittenThisYear) 天")
            .font(.numeral(15, weight: .semibold, relativeTo: .subheadline))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var label: String {
        let days = String(localized: "今年写了 \(store.daysWrittenThisYear) 天", bundle: .app, locale: .app)
        return store.wroteToday ? String(localized: "\(days)，今天写了", bundle: .app, locale: .app) : days
    }

    /// 此刻：天色和今年走了多少。
    struct Moment {
        let look: StampScene.Look
        let night: Bool
        let yearProgress: CGFloat
        /// 樱或雪；夏天、秋天没有。
        let drift: StampScene.Drift?

        init(_ date: Date, calendar: Calendar = .diary) {
            let hour = calendar.component(.hour, from: date)
            switch hour {
            case 5..<9: look = .day; night = false
            case 9..<16: look = .noon; night = false
            case 16..<19: look = .dusk; night = false
            default: look = .night; night = true
            }
            let day = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
            let days = calendar.range(of: .day, in: .year, for: date)?.count ?? 365
            yearProgress = days > 1 ? CGFloat(day - 1) / CGFloat(days - 1) : 0
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            drift = StampScene.Drift(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
        }
    }

    /// 点一下画的小动画：太阳先沉到山后再升上来，两个人往上走一步再回来。放着的时候不接第二下。
    struct Replay: Equatable {
        static let duration: Double = 0.6
        /// 放过几次。动画里它从 n 走到 n + 1，小数部分就是这一次放到了哪儿。
        private(set) var count = 0
        private(set) var isPlaying = false

        /// 能不能放：正在放、减少动态效果时不放。
        mutating func tap(reduceMotion: Bool) -> Bool {
            guard !isPlaying, !reduceMotion else { return false }
            isPlaying = true
            return true
        }

        mutating func start() { count += 1 }
        mutating func finish() { isPlaying = false }

        /// 放到 `p`（0…1）时太阳的高度。没升起来的太阳（今天没写）点了也不升。
        static func rise(_ rest: CGFloat, at p: CGFloat) -> CGFloat {
            let sink: CGFloat = 0.25
            if p < sink { return rest * (1 - UnitCurve.easeIn.value(at: p / sink)) }
            return rest * UnitCurve.easeOut.value(at: (p - sink) / (1 - sink))
        }

        /// 两个人这一步迈到哪儿：0 → 1 → 0。
        static func step(at p: CGFloat) -> CGFloat { p <= 0 || p >= 1 ? 0 : sin(.pi * p) }
    }
}

/// 画本身：回顾页顶上是横的一幅，权限页的小票上是竖的一枚。`rise` 能做动画：太阳一帧一帧升上来。
struct ScenePicture: View, Animatable {
    var rise: CGFloat
    /// 点一下的小动画放到了哪儿（`Replay.count`，小数部分是进度）。
    var replay: CGFloat = 0
    let climb: CGFloat
    let look: StampScene.Look
    let night: Bool
    var drift: StampScene.Drift?
    let sun: CGImage?
    /// 取景：画是方的，按宽度放大几倍，从左边切掉画宽的多少。下沿总是对齐，竖着多出来的是天。
    var zoom: CGFloat = 1
    var left: CGFloat = 0

    /// 太阳用设置里的印面；方印当不了太阳，画一轮红日。
    static func sun(_ face: SealFace, night: Bool, pixels: Int) -> CGImage? {
        guard face.isOriginal || face.layoutShape == .round else { return nil }
        return SealCache.shared.image(.init(pixels: pixels, style: SealInk.Style(tone: night ? .dark : .light, face: face)))
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(rise, replay) }
        set { (rise, replay) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let p = replay - replay.rounded(.down)
        let rise = p > 0 ? SceneCard.Replay.rise(rise, at: p) : rise, step = SceneCard.Replay.step(at: p)
        Canvas { context, size in
            context.withCGContext { cg in
                let side = size.width * zoom
                let window = CGRect(x: -left * side, y: size.height - side, width: side, height: side)
                let vermilion = MarkPalette.rgb((night ? MarkPalette.dark : .light).vermilion)
                StampScene.draw(in: cg, window: window, unit: side / 0.76, look: look,
                                live: StampScene.Live(rise: rise, sun: sun, vermilion: vermilion, climb: climb, night: night, step: step, drift: drift))
            }
        }
    }
}
