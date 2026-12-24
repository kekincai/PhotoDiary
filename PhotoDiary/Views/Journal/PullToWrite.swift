import SwiftUI

/// 列表已经在顶上，再往下拉过 80 pt 松手 = 写今天（打开从照片添加）。
///
/// 只认手指从顶上拉起的这一次：从中间一路甩到顶、松手后的回弹都不算。滚动视图自己的滚动和回弹一点不动，
/// 这里只听它报的阶段（`onScrollPhaseChange`）和拉过头的距离（`onScrollGeometryChange`）。
/// 列表页的标题一直是行内的，没有大标题会跟着收放。
@Observable
final class PullToWrite {
    static let threshold: CGFloat = 80

    /// 手指正从顶上往下拉。
    private(set) var pulling = false
    /// 拉够了，现在松手就写。
    private(set) var armed = false
    /// 到位了几次，配触感和笔尖那一点用。
    private(set) var arrivals = 0

    /// 滚动视图拉过头的距离（没拉过头是 0）。
    func pulled(_ distance: CGFloat) {
        guard pulling else { return }
        let reached = distance >= Self.threshold
        guard reached != armed else { return }
        armed = reached
        if reached { arrivals += 1 }
    }

    /// 滚动阶段变了；`offset` 是离顶上多远。返回 true：这一下松手就是写今天。
    func phaseChanged(from old: ScrollPhase, to new: ScrollPhase, offset: CGFloat) -> Bool {
        let was = Self.touching(old), now = Self.touching(new)
        if now, !was { pulling = offset <= 1 }
        guard was, !now else { return false }
        defer { pulling = false; armed = false }
        return pulling && armed
    }

    /// VoiceOver、切换控制、减少动态效果、iPad 下没有这个手势（“+”一直在）。
    static func isAvailable(mode: JournalMode, wide: Bool, reduceMotion: Bool, assistive: Bool) -> Bool {
        mode == .list && !wide && !reduceMotion && !assistive
    }

    private static func touching(_ phase: ScrollPhase) -> Bool { phase == .tracking || phase == .interacting }
}

/// 下拉时顶上露出来的那支笔：在拉开的空当正中，跟着手往下走；到位时笔尖点一下纸，变成主题色。
struct PullPen: View {
    let pull: PullToWrite
    @Environment(\.brand) private var brand
    private static let size: CGFloat = 28

    var body: some View {
        Image("glyph.pencil")
            .font(.system(size: Self.size, weight: .medium))
            .foregroundStyle(pull.armed ? brand : Color.ink)
            .animation(.snappy, value: pull.armed)
            .keyframeAnimator(initialValue: CGFloat(0), trigger: pull.arrivals) { pen, dip in
                pen.rotationEffect(.degrees(-10 * dip), anchor: .bottomLeading).offset(y: 5 * dip)
            } keyframes: { _ in
                SpringKeyframe(1, duration: 0.12, spring: .snappy)
                SpringKeyframe(0, duration: 0.3, spring: .init(response: 0.3, dampingRatio: 0.8))
            }
            .frame(height: Self.size)
            .visualEffect { content, geo in
                let gap = max(0, geo.frame(in: .scrollView(axis: .vertical)).minY)
                return content
                    .offset(y: -(gap + geo.size.height) / 2)
                    .opacity(min(1, max(0, (gap - 20) / 36)))
            }
            .opacity(pull.pulling ? 1 : 0)
            .animation(.snappy, value: pull.pulling)
            .sensoryFeedback(.impact(weight: .medium), trigger: pull.arrivals)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
