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
    /// 横着的 iPad 上占满左栏：宽度由外面定，不居中、不自己留边。
    var fills = false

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
        .frame(maxWidth: fills ? nil : 520)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, fills ? 0 : Metrics.page)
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

    /// 天色、点一下画的小动画：和画本身一起在 Shared，小组件和手表也画这幅画。
    typealias Moment = SceneMoment
    typealias Replay = SceneReplay
}
