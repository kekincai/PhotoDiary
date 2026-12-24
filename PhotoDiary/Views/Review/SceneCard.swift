import SealKit
import SwiftUI

/// 回顾页顶上的那幅画：图标邮票里的富士山，在这里是活的。
/// 今天写了，太阳（那枚印）才从山肩后面升起来；两个人在登山道上的位置是今年走到了第几天；天色跟着钟点走。
struct SceneCard: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.sealFace) private var face
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var rise: CGFloat = 0

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let moment = Moment(timeline.date)
            ScenePicture(rise: rise, climb: moment.yearProgress, look: moment.look, night: moment.night,
                         sun: sun(night: moment.night))
                .aspectRatio(1 / (1 - StampScene.liveTop), contentMode: .fit)
                .overlay(alignment: .bottomLeading) { count }
                .clipShape(.rect(cornerRadius: Metrics.Radius.hero, style: .continuous))
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Metrics.page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityIdentifier("review.scene")
        .onAppear { rise = store.wroteToday ? 1 : 0 }
        .onChange(of: store.wroteToday) { _, wrote in
            // 写下今天的那一刻，太阳升起来。
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.6)) { rise = wrote ? 1 : 0 }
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

    /// 太阳用设置里的印面；方印当不了太阳，画一轮红日。
    private func sun(night: Bool) -> CGImage? {
        guard face.isOriginal || face.layoutShape == .round else { return nil }
        return SealInk.impression(pixels: Int(120 * displayScale), style: SealInk.Style(tone: night ? .dark : .light, face: face))
    }

    /// 此刻：天色和今年走了多少。
    struct Moment {
        let look: StampScene.Look
        let night: Bool
        let yearProgress: CGFloat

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
        }
    }
}

/// 画本身。`rise` 能做动画：太阳一帧一帧升上来。
private struct ScenePicture: View, Animatable {
    var rise: CGFloat
    let climb: CGFloat
    let look: StampScene.Look
    let night: Bool
    let sun: CGImage?

    var animatableData: CGFloat {
        get { rise }
        set { rise = newValue }
    }

    var body: some View {
        Canvas { context, size in
            context.withCGContext { cg in
                let window = CGRect(x: 0, y: size.height - size.width, width: size.width, height: size.width)
                let vermilion = MarkPalette.rgb((night ? MarkPalette.dark : .light).vermilion)
                StampScene.draw(in: cg, window: window, unit: size.width / 0.76, look: look,
                                live: StampScene.Live(rise: rise, sun: sun, vermilion: vermilion, climb: climb, night: night))
            }
        }
    }
}
