import SwiftUI

/// 搜索的“选择日期”：星期行吸顶、写过的日子铺照片、今天是主题色圆；
/// 点一天是起点，再点一天是终点，第三下重新开始。只列写过日记的月份和本月。
struct DateRangeCalendar: View {
    /// 完成时交回起止日期（只选一天时两个相同）。
    var initial: (from: DayStamp, to: DayStamp)?
    var onDone: (DayStamp, DayStamp) -> Void

    @Environment(DiaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var start: DayStamp?
    @State private var end: DayStamp?

    init(initial: (from: DayStamp, to: DayStamp)?, onDone: @escaping (DayStamp, DayStamp) -> Void) {
        self.initial = initial
        self.onDone = onDone
        _start = State(initialValue: initial?.from)
        _end = State(initialValue: initial.flatMap { $0.from == $0.to ? nil : $0.to })
    }

    var body: some View {
        let today = DayStamp.today
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(Array(store.calendarMonths.enumerated()), id: \.element) { index, first in
                            RangeMonthGrid(firstDay: first, today: today, start: start, end: end, select: select)
                                .padding(.top, index == 0 ? 20 : 30)
                        }
                    } header: {
                        // 星期行一直贴在导航栏下面：纸色往上铺满，滚过去的日子不在导航栏里糊着透出来。
                        WeekdayHeader(columns: .plain)
                            .background { Color.canvas.padding(.top, -400) }
                    }
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .background(Color.canvas.ignoresSafeArea())
            // 线由吸顶的星期行画。
            .paperBar(line: false)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PaperToolbarItem(placement: .cancellationAction) {
                    Button("取消", glyph: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.headline.monospacedDigit()).fontDesign(.rounded)
                        .foregroundStyle(Color.ink)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: title)
                }
                PaperToolbarItem(placement: .confirmationAction, primary: true) {
                    Button("完成", glyph: "checkmark", color: start == nil ? Color(.tertiaryLabel) : .white) {
                        guard let start else { return }
                        onDone(start, end ?? start)
                        dismiss()
                    }
                    .disabled(start == nil)
                }
            }
            .sensoryFeedback(.selection, trigger: [start, end])
        }
    }

    /// 标题就是选中的范围，不另写说明。
    private var title: String {
        guard let start else { return String(localized: "日期范围", bundle: .app, locale: .app) }
        return DiaryDates.range(start, end ?? start)
    }

    private func select(_ day: DayStamp) {
        withAnimation(.snappy) {
            if let s = start, end == nil, day != s {
                start = min(s, day)
                end = max(s, day)
            } else {
                start = day
                end = nil
            }
        }
    }
}

/// 一个月的格子。选中的范围只有一套画法：起止是主题色的实心圆，中间是主题色 0.15 的带子，空格子和照片上都一样。
private struct RangeMonthGrid: View {
    let firstDay: Date
    let today: DayStamp
    let start: DayStamp?
    let end: DayStamp?
    let select: (DayStamp) -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand

    var body: some View {
        MonthFrame(firstDay: firstDay) { day in
            Button { select(day) } label: { cell(day) }
                .buttonStyle(.press)
                .accessibilityLabel(label(day))
                .accessibilityValue(value(day))
                .accessibilityAddTraits(isEndpoint(day) ? .isSelected : [])
        }
    }

    private func isEndpoint(_ day: DayStamp) -> Bool { day == start || day == end }

    /// 日期，有日记时带篇数，今天前面加“今天”。
    private func label(_ day: DayStamp) -> String {
        let count = store.entries(on: day).count
        let date = DiaryDates.full(day)
        let label = count > 0 ? String(localized: "\(date)，\(count) 篇", bundle: .app, locale: .app) : date
        return day == today ? String(localized: "今天，\(label)", bundle: .app, locale: .app) : label
    }

    /// 起点 / 终点 / 在范围里：只靠颜色看得出来的，读出来。
    private func value(_ day: DayStamp) -> String {
        if day == start { return String(localized: "起点", bundle: .app, locale: .app) }
        if day == end { return String(localized: "终点", bundle: .app, locale: .app) }
        if inRange(day) { return String(localized: "在范围内", bundle: .app, locale: .app) }
        return ""
    }

    private func inRange(_ day: DayStamp) -> Bool {
        guard let start else { return false }
        guard let end else { return day == start }
        return day >= start && day <= end
    }

    private func cell(_ day: DayStamp) -> some View {
        let first = store.entries(on: day).first
        let selected = inRange(day)
        let endpoint = isEndpoint(day)
        let shape = RoundedRectangle(cornerRadius: Metrics.Radius.thumb, style: .continuous)
        return Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let first {
                    AssetImage(id: first.id)
                        .overlay {
                            // 左上角压一层暗，白色日期在亮天空上也看得清（和日记的日历一样）。
                            if !selected {
                                LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .topLeading, endPoint: .center)
                                    .allowsHitTesting(false)
                            }
                        }
                        .clipShape(shape)
                        .overlay { shape.strokeBorder(Color.photoRim, lineWidth: 0.5) }
                }
            }
            .overlay {
                if let band = RangeBand(day: day, start: start, end: end) {
                    let ribbon = RangeBandShape(band: band)
                    // 照片上先垫一层纸色：带子在照片上和空格子上是同一个颜色，墨色的数字也读得清。
                    if first != nil { ribbon.fill(Color.canvas.opacity(0.75)) }
                    ribbon.fill(brand.opacity(0.15))
                }
            }
            .overlay {
                if endpoint { Circle().fill(brand).frame(width: RangeBand.height, height: RangeBand.height) }
            }
            .overlay(alignment: first == nil || selected ? .center : .topLeading) { number(day, onPhoto: first != nil) }
            .contentShape(shape)
    }

    @ViewBuilder private func number(_ day: DayStamp, onPhoto: Bool) -> some View {
        let text = Text("\(day.day)")
        if inRange(day) {
            let endpoint = isEndpoint(day)
            text.font(.body.weight(endpoint ? .semibold : .medium).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(endpoint ? .white : Color.ink)
                .fixedSize()
        } else if onPhoto {
            text.font(.caption.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.55), radius: 4)
                .padding(.leading, 4)
                .padding(.top, 4)
        } else if day == today {
            text.font(.body.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(brand, in: .circle)
        } else {
            text.font(.body.monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(day > today ? Color(.tertiaryLabel) : Color.inkSecondary)
                .fixedSize()
        }
    }
}

/// 选中的范围在一天的格子里那一截带子：两头各伸到哪。同一行里一格接一格连成一条，换行、换月时收成圆头。
nonisolated struct RangeBand: Equatable {
    enum Reach {
        /// 停在起点、终点的圆里。
        case none
        /// 到格子边上收成圆头。
        case cap
        /// 伸进格子之间的缝，和旁边那格接上。
        case join
    }

    let leading: Reach
    let trailing: Reach

    static let height: CGFloat = 34

    /// 不在范围里、只选了一天时没有带子。
    init?(day: DayStamp, start: DayStamp?, end: DayStamp?, calendar: Calendar = .diary) {
        guard let start, let end, start < end, day >= start, day <= end else { return nil }
        let column = calendar.leadingBlanks(before: day.date)
        let length = calendar.range(of: .day, in: .month, for: day.date)?.count ?? 31
        let edge: Reach = day == start || day == end ? .none : .cap
        leading = day > start && column > 0 && day.day > 1 ? .join : edge
        trailing = day < end && column < 6 && day.day < length ? .join : edge
    }
}

private nonisolated struct RangeBandShape: Shape {
    let band: RangeBand

    func path(in rect: CGRect) -> Path {
        /// 格子之间的缝是 2，各伸一半。
        let overlap: CGFloat = 1, round = RangeBand.height / 2
        func reach(_ side: RangeBand.Reach, _ edge: CGFloat, outward: CGFloat) -> CGFloat {
            switch side {
            case .none: rect.midX
            case .cap: edge
            case .join: edge + outward * overlap
            }
        }
        let left = reach(band.leading, rect.minX, outward: -1), right = reach(band.trailing, rect.maxX, outward: 1)
        guard right > left else { return Path() }
        let head = band.leading == .cap ? round : 0, tail = band.trailing == .cap ? round : 0
        return UnevenRoundedRectangle(topLeadingRadius: head, bottomLeadingRadius: head, bottomTrailingRadius: tail, topTrailingRadius: tail)
            .path(in: CGRect(x: left, y: rect.midY - round, width: right - left, height: RangeBand.height))
    }
}
