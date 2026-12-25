import SwiftUI

/// 照片视图滚动时浮出的月份：手指滚着就在，停下 0.8 秒后退掉；一版的题字看得见、要碰上时让开。
@Observable
final class MediaMonth {
    static let linger: Duration = .milliseconds(800)

    /// 正看着的那一篇的日子；纸签上只写年月，同一个月里不重画。
    private(set) var month: Date?
    /// 正在滚，或刚停下。
    fileprivate(set) var shown = false
    /// 纸签那块地方没有题字（见 `AlbumLayout.pillMonth`）。
    private(set) var clear = false
    var visible: Bool { shown && clear }
    @ObservationIgnored fileprivate var hiding: Task<Void, Never>?
    @ObservationIgnored private var key: Int?

    /// 该写哪个月；nil 是要让开。
    func look(at day: DayStamp?) {
        if clear != (day != nil) { clear = day != nil }
        guard let day else { return }
        let key = day.year * 12 + day.month
        guard key != self.key else { return }
        self.key = key
        month = day.date
    }

    func phaseChanged(to phase: ScrollPhase) {
        switch phase {
        case .interacting, .decelerating:
            hiding?.cancel()
            hiding = nil
            if !shown { shown = true }
        case .idle:
            guard shown, hiding == nil else { return }
            hiding = Task {
                try? await Task.sleep(for: Self.linger)
                guard !Task.isCancelled else { return }
                shown = false
                hiding = nil
            }
        // 程序自己滚的（回顶、换视图）不算翻：不叫出来，已经在的立刻收。这之后不一定还有 idle，不能等它。
        case .animating:
            reset()
        case .tracking:
            break
        @unknown default:
            break
        }
    }
}

extension MediaMonth {
    /// 离开照片视图、回顶：不留到下一次。
    func reset() {
        hiding?.cancel()
        hiding = nil
        if shown { shown = false }
    }
}

/// “12月 2026”的小纸签，左端一枚小日历。
struct MediaMonthPill: View {
    let state: MediaMonth

    var body: some View {
        ZStack {
            if state.clear, let month = state.month {
                MonthChip(text: DiaryDates.monthAndYear(month))
                    .animation(.snappy, value: month)
                    .opacity(state.shown ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: state.shown)
                    // 让开是立刻的：慢慢淡出的话，滚得快时会和题字叠在一起。
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        .animation(state.clear ? .easeOut(duration: 0.15) : nil, value: state.clear)
        // 浮在照片上，最多长到辅助功能第一档。
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 纸签本身。
struct MonthChip: View {
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Image("glyph.calendar")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
            Text(text)
                .monospacedDigit().fontDesign(.rounded)
                .contentTransition(.numericText())
        }
        .font(.subheadline.weight(.semibold))
        .padding(.leading, 11).padding(.trailing, 14)
        .frame(minHeight: 36)
        .paperChip(radius: 6, framed: true)
    }
}
