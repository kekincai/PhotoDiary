import SealKit
import SwiftUI

/// 此刻：天色和今年走了多少。
struct SceneMoment {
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
struct SceneReplay: Equatable {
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
        let rise = p > 0 ? SceneReplay.rise(rise, at: p) : rise, step = SceneReplay.step(at: p)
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
