import SwiftUI

/// 照片网格一行有几张、一行多高：滚到哪儿了，由此算出正看着的是哪一篇（不用每格报自己的位置）。
nonisolated enum MediaGridRows {
    static let spacing: CGFloat = 2
    /// 宽屏上每格至少这么宽，能放几列放几列。
    static let wideCell: CGFloat = 150

    static func columns(width: CGFloat, wide: Bool) -> Int {
        wide ? max(1, Int((width + spacing) / (wideCell + spacing))) : 3
    }

    /// 离网格顶上 `y` 处那一行的第一张是第几篇；没有内容时是 nil，滚过头时取头尾。
    static func firstIndex(at y: CGFloat, width: CGFloat, wide: Bool, count: Int) -> Int? {
        guard count > 0, width > 0 else { return nil }
        let columns = columns(width: width, wide: wide)
        let pitch = (width - CGFloat(columns - 1) * spacing) / CGFloat(columns) + spacing
        let row = min(max(0, Int(y / pitch)), (count - 1) / columns)
        return row * columns
    }
}

/// 照片视图滚动时浮出的月份：滚着就在，停下 0.8 秒后退掉。
@Observable
final class MediaMonth {
    static let linger: Duration = .milliseconds(800)

    /// 正看着的那一篇的日子；纸签上只写年月，同一个月里不重画。
    private(set) var month: Date?
    private(set) var shown = false
    @ObservationIgnored private var hiding: Task<Void, Never>?
    @ObservationIgnored private var key: Int?

    func look(at day: DayStamp) {
        let key = day.year * 12 + day.month
        guard key != self.key else { return }
        self.key = key
        month = day.date
    }

    func phaseChanged(to phase: ScrollPhase) {
        switch phase {
        case .interacting, .decelerating, .animating:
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
        case .tracking:
            break
        @unknown default:
            break
        }
    }
}

/// “12月 2026”的小纸签，左端一枚小日历。
struct MediaMonthPill: View {
    let state: MediaMonth

    var body: some View {
        ZStack {
            if state.shown, let month = state.month {
                MonthChip(text: DiaryDates.monthAndYear(month))
                    .animation(.snappy, value: month)
                    .transition(.opacity)
            }
        }
        .animation(.move, value: state.shown)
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
