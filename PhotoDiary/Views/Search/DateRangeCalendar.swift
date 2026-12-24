import SwiftUI

/// 搜索的“选择日期”：和日记的日历同一套样子（星期行吸顶、写过的日子铺照片、今天是主题色圆），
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
                        WeekdayHeader()
                            .background { Color.canvas.padding(.top, -400) }
                    }
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", glyph: "xmark") { dismiss() }
                        .tint(Color.ink)
                }
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.headline.monospacedDigit()).fontDesign(.rounded)
                        .foregroundStyle(Color.ink)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: title)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", glyph: "checkmark") {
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

/// 一个月的格子，尺寸、圆角、字号和日记的日历（MonthGrid）一致；选中的范围铺一层主题色。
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
                        .overlay { if selected { brand.opacity(endpoint ? 0.45 : 0.3) } }
                        // 左上角压一层暗，白色日期在亮天空上也看得清（和日记的日历一样）。
                        .overlay {
                            LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .topLeading, endPoint: .center)
                                .allowsHitTesting(false)
                        }
                } else if endpoint {
                    brand
                } else if selected {
                    brand.opacity(0.15)
                }
            }
            .clipShape(shape)
            .overlay(alignment: first == nil ? .center : .topLeading) {
                if first != nil {
                    Text("\(day.day)")
                        .font(.caption.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.55), radius: 4)
                        .padding(.leading, 4)
                        .padding(.top, 4)
                } else if day == today && !selected {
                    Text("\(day.day)")
                        .font(.body.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(brand, in: .circle)
                } else {
                    Text("\(day.day)")
                        .font(.body.weight(endpoint ? .semibold : .regular).monospacedDigit()).fontDesign(.rounded)
                        .foregroundStyle(endpoint ? .white : (day > today ? Color(.tertiaryLabel) : Color.inkSecondary))
                        .fixedSize()
                }
            }
            .overlay {
                if first != nil {
                    if endpoint {
                        shape.strokeBorder(brand, lineWidth: 2.5)
                    } else {
                        shape.strokeBorder(Color.photoRim, lineWidth: 0.5)
                    }
                }
            }
            .contentShape(shape)
    }
}
