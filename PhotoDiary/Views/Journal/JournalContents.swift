import SealKit
import SwiftUI
import Photos
import MapKit

// MARK: 列表

/// 按照片拍摄月份翻阅：一篇一张明信片（见 MonthSpread）。
/// 写作统计留在回顾，往年的照片从回顾进入；这里只有日记本身。
struct ListContent: View {
    /// 滚动视图的可见大小：宽度定版面，头条照片最多占高度的 48%。
    let viewport: CGSize
    /// 顶上右边浮着纸钮：第一样东西不是版铭时，往下让这么多。
    var clearance: CGFloat = 0
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.displayScale) private var scale

    private var width: CGFloat { viewport.width }
    @Environment(\.dynamicTypeSize) private var typeSize
    private var layout: SpreadLayout { SpreadLayout(width: width, viewportHeight: viewport.height, stacked: typeSize.isAccessibilitySize) }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if store.isLimited || store.isFirstScan || store.diaries.isEmpty { Color.clear.frame(height: clearance) }
            if store.isLimited {
                LimitedAccessBanner().padding(.horizontal, Metrics.page).padding(.top, 12)
            }
            // 第一次读取照片库的整个过程都显示进度；读到的日记接在下面先显示出来。
            if store.isFirstScan && !store.diaries.isEmpty {
                FirstScanView(placeholders: false)
            }
            if store.diaries.isEmpty {
                emptyState
            }
            if width > 0 {
                ForEach(Array(rows.enumerated()), id: \.element.first?.id) { index, row in
                    if row.count == 2 {
                        // 竖着的 iPad：连着两个只有一篇的月并排。
                        LoneMonthPair(months: row, layout: layout, onAppear: appeared)
                            .padding(.top, index == 0 ? MonthSpread.firstTop : 36)
                    } else if let month = row.first {
                        MonthSpread(month: month, layout: layout, isFirst: index == 0, onAppear: appeared)
                    }
                }
            }
        }
    }

    /// 一行放哪几个月。
    private var rows: [[DiaryStore.MonthGroup]] {
        let months = store.months
        guard layout.pairsLoneMonths else { return months.map { [$0] } }
        return SpreadLayout.monthRows(counts: months.map(\.entries.count)).map { $0.map { months[$0] } }
    }

    /// 一篇出现时，让后面几篇的照片先解好。尺寸要和 AssetImage 请求的一模一样，否则命中不了缓存。
    /// 还没有邮编的旧条目，看到了再去补。
    private func appeared(_ entry: DiaryEntry) {
        store.needsPostalCode(entry)
        guard width > 0 else { return }
        let next = store.entries(after: entry.id, count: 6)
        guard !next.isEmpty else { return }
        // 每一篇在它那个月的版面上排在哪：位置不同，照片大小也不同。
        var slots: [String: SpreadLayout.Slot] = [:]
        let wanted = Set(next.map(\.id))
        for month in store.months where slots.count < wanted.count {
            for (index, entry) in month.entries.enumerated() where wanted.contains(entry.id) {
                slots[entry.id] = layout.slot(at: index, of: month.entries.count)
            }
        }
        for (size, entries) in Dictionary(grouping: next, by: { layout.photoSize(for: $0, slot: slots[$0.id] ?? .row) }) {
            AssetImages.shared.startCaching(ids: entries.map(\.id), pixelSize: AssetImages.pixelSize(points: size, scale: scale))
        }
    }

    @ViewBuilder private var emptyState: some View {
        if !store.hasSynced && store.diaries.isEmpty {
            FirstScanView()
        } else {
            EmptyStamp(glyph: "journal", title: "还没有写过说明的照片",
                       action: ("从照片开始", { router.showAddFromPhotos = true }))
        }
    }
}

/// 第一次读取照片库时：进度卡片 + 闪动的占位卡片，读到的日记会直接替换掉占位。
struct FirstScanView: View {
    var placeholders = true
    @Environment(DiaryStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            progressCard
                .padding(.horizontal, Metrics.page)
            if placeholders { SpreadPlaceholder() }
        }
        .padding(.top, 16)
    }

    private var progress: (done: Int, total: Int)? {
        if case .scanning(let done, let total) = store.syncState, total > 0 { return (done, total) }
        return nil
    }

    /// 印随读取进度从上到下显出来，直接画在卡片上（透明底）。
    private var progressCard: some View {
        let fraction = progress.map { Double($0.done) / Double(max($0.total, 1)) } ?? 0
        return HStack(alignment: .top, spacing: Metrics.Spacing.l) {
            SealMark(width: 64, style: SealInk.Style(tone: colorScheme == .dark ? .dark : .light), reveal: fraction)
                .animation(.easeOut(duration: 0.6), value: fraction)
                .padding(4)
            VStack(alignment: .leading, spacing: 6) {
                Text("正在读取照片说明")
                    .font(.headline)
                    .foregroundStyle(Color.ink)
                Group {
                    if let progress {
                        Text("已读 \(progress.done) / \(progress.total) 张 · 找到 \(store.diaries.count) 篇")
                    } else {
                        Text("正在打开照片库…")
                    }
                }
                .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .contentTransition(.numericText())
                .animation(.snappy, value: progress?.done)
                PaperProgress(value: fraction)
                    .padding(.top, 4)
                    .animation(.snappy, value: progress?.done)
            }
        }
        .padding(Metrics.Spacing.l)
        .galleryCard(cornerRadius: Metrics.Radius.hero)
        .accessibilityElement(children: .combine)
    }
}

/// 月份标题，像书里的章节：衬线粗体月份和年份，中间一条细线拉到右边的篇数。
struct MonthHeading: View {
    let date: Date
    var count: Int? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            // 辅助功能大字号时一行放不下：篇数换到下一行，年份不拆开，不画细线。
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    title
                    countText
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    // 月份名不让给细线：不固定的话，“December”这样长的名字会被挤成两行。
                    title
                        .fixedSize()
                    Rectangle()
                        .fill(Color.hairline)
                        .frame(height: 0.5)
                        .accessibilityHidden(true)
                    countText
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(DiaryDates.monthName(date))
                .font(.diary(24, bold: true, relativeTo: .title2))
                .foregroundStyle(Color.ink)
            Text(DiaryDates.year(date))
                .font(.subheadline.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .fixedSize()
        }
    }

    @ViewBuilder private var countText: some View {
        if let count {
            Text("\(count) 篇")
                .font(.footnote.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .fixedSize()
        }
    }
}

// MARK: 日历

/// 月历的七列怎么排：星期行和格子用同一套，才对得齐。
struct MonthColumns {
    let spacing: CGFloat
    /// 七列左右各留多少。
    let inset: CGFloat

    /// 日记日历的整版邮票：版面的边距加纸边。
    static let sheet = MonthColumns(spacing: 0, inset: Metrics.page + 3)
    /// 选日期的素格子。
    static let plain = MonthColumns(spacing: 2, inset: 4)

    var grid: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: spacing), count: 7) }
}

/// 星期行：日记的日历里每个月自己带一行，没有底色和线。
struct WeekdayHeader: View {
    /// 格子大（竖着的 iPad）：字大一档。
    var roomy = false

    var body: some View {
        let names = DiaryDates.weekdaySymbols
        HStack(spacing: MonthColumns.sheet.spacing) {
            ForEach(Array(names.enumerated()), id: \.offset) { i, name in
                Text(name)
                    .font((roomy ? Font.subheadline : .caption).weight(.medium))
                    .foregroundStyle(DiaryDates.isWeekend(column: i) ? Color(.tertiaryLabel) : Color.meta)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, MonthColumns.sheet.inset)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }
}

/// 日历上排哪些月：从本月一直排到最早写过的那个月，中间没写的月也排上，是一版空的。
/// 只排写过的月份的话，12 月后面会直接跟着 10 月，看着像挨着的两个月；横着的 iPad 上一行两个月，并排的也就总是挨着的两个月。
nonisolated enum CalendarRun {
    /// `listed`：写过的月份（每月第一天）。回来的也是每月第一天，新的在前，一个月不漏。
    static func months(through listed: [Date], today: Date = .now, calendar: Calendar = .diary) -> [Date] {
        guard let current = calendar.dateInterval(of: .month, for: today)?.start else { return listed }
        let newest = max(current, listed.max() ?? current), oldest = min(current, listed.min() ?? current)
        let count = (calendar.dateComponents([.month], from: oldest, to: newest).month ?? 0) + 1
        return (0..<count).compactMap { calendar.date(byAdding: .month, value: -$0, to: newest) }
    }
}

/// 从本月到最早写过的那个月，一个月不漏（`CalendarRun`），写过的日子铺满照片。
/// 点今天（没写）打开“从照片添加”；点过去的空日子，那天有没写的照片才打开，停在那天。
struct CalendarContent: View {
    /// 横着的 iPad 上一行两个月，两版的边和列表的两栏对齐。
    var columns = 1
    /// 竖着的 iPad：一行一个月，格子有手机上两个多那么大，日期的字跟着大一档。
    var roomy = false
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    /// 点空日子打开了几次“从照片添加”，配触感用。
    @State private var picks = 0
    /// 正在问照片库的那一天：连着点不问两遍。
    @State private var looking: DayStamp?

    var body: some View {
        let today = DayStamp.today, months = CalendarRun.months(through: store.calendarMonths)
        Group {
            if columns > 1 {
                // 每一版自己带左右边距（`MonthFrame`），两版之间收回来，正好是列表两栏的间距。
                let between = MonthSpread.gap - SpreadLayout.cardInset * 2
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: between, alignment: .top), count: columns), spacing: 30) {
                    ForEach(months, id: \.self) { first in
                        MonthGrid(firstDay: first, today: today) { write(on: $0, today: today) }
                    }
                }
                .padding(.top, 20)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(months.enumerated()), id: \.element) { index, first in
                        MonthGrid(firstDay: first, today: today, roomy: roomy) { write(on: $0, today: today) }
                            .padding(.top, index == 0 ? 20 : 30)
                    }
                }
                // 竖着的 11 寸 iPad 正好铺满，版的边和上面的标题对齐；再宽（分屏的大 iPad）就不跟着长，格子太大反而难看。
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
        }
        .sensoryFeedback(.selection, trigger: picks)
    }

    private func write(on day: DayStamp, today: DayStamp) {
        if day == today {
            picks += 1
            router.showAddFromPhotos = true
            return
        }
        guard day < today, looking == nil else { return }
        looking = day
        Task {
            let photos = await DayPhotos.unwritten(on: day, store: store)
            looking = nil
            // 等回答的工夫去了别处就算了。
            guard !photos.isEmpty, router.tab == .journal, router.isAtRoot, !router.showAddFromPhotos else { return }
            picks += 1
            router.addFromPhotos(on: day)
        }
    }
}

/// 一个月：标题（有日记时带篇数）+ 七列格子，月初前面空出一周起始日之前的格子。
/// 是一整版邮票：纸上打着齿孔，写过的日子各是一枚票。
struct MonthFrame<Cell: View>: View {
    let firstDay: Date
    /// 格子大（竖着的 iPad）：星期那一行的字大一档。
    var roomy = false
    /// 只有一个数字的日子（没写过、也不是今天）：数字由这一版统一画，格子里不用再放字。
    var plain: (DayStamp) -> DayNumbers.Ink? = { _ in nil }
    @ViewBuilder let cell: (DayStamp) -> Cell
    @Environment(DiaryStore.self) private var store

    var body: some View {
        let cal = Calendar.diary
        let leading = cal.leadingBlanks(before: firstDay)
        let count = cal.range(of: .day, in: .month, for: firstDay)?.count ?? 30
        let days = (1...count).map { DayStamp(cal.date(byAdding: .day, value: $0 - 1, to: firstDay)!) }
        let total = days.reduce(0) { $0 + store.entries(on: $1).count }
        let marks = DayNumbers.marks(days: days, leading: leading, ink: plain)

        VStack(alignment: .leading, spacing: 12) {
            // 月份标题跟刊头“日记”和它下面的细线同一条左右边（文字边距，不是卡片边距）。
            MonthHeading(date: firstDay, count: total == 0 ? nil : total)
                .padding(.horizontal, Metrics.text)
            WeekdayHeader(roomy: roomy)
                .padding(.bottom, -6)
            LazyVGrid(columns: MonthColumns.sheet.grid, spacing: MonthColumns.sheet.spacing) {
                ForEach(0..<leading, id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit).accessibilityHidden(true) }
                ForEach(days, id: \.self) { day in cell(day) }
            }
            .background { if !marks.isEmpty { DayNumbers(marks: marks, roomy: roomy) } }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .overlay { PerforationLines(columns: 7, rows: (leading + count + 6) / 7) }
            .padding([.horizontal, .top], 7)
            .padding(.bottom, 18)
            // 版铭：整版邮票的纸边上印着一行极小的字。
            .overlay(alignment: .bottomLeading) {
                Text(DiaryDates.year(firstDay))
                    .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.meta)
                    .padding(.leading, 11)
                    .padding(.bottom, 6)
                    .accessibilityHidden(true)
            }
            .background(Color.paperCard, in: StampEdge(radius: 3.5))
            .compositingGroup()
            .shadow(color: Color.ink.opacity(0.08), radius: 6, y: 2)
            .padding(.horizontal, Metrics.page - 4)
        }
    }
}

/// 一版里那些只有一个数字的日子：数字一起画在一张画布上，垫在格子底下。
/// 原来每个格子各放一个 `Text`，一版三十来层字，这一版滑进屏幕时要在主线程上一层一层画出来，
/// 横着的 iPad 上一行两版同时进来就超过一帧。合成一张以后一版只画一次；位置、字体、颜色和原来一样。
struct DayNumbers: View {
    enum Ink { case past, future }
    struct Mark: Equatable {
        /// 排在第几格（月初前面空着的也算）。
        let slot: Int
        let day: Int
        let ink: Ink
    }

    let marks: [Mark]
    /// 格子大（竖着的 iPad）：字大一档。
    var roomy = false
    @Environment(\.displayScale) private var scale

    /// 这一版里哪些日子由这里画：`ink` 给了墨色的才画，排在月初空着的那 `leading` 格后面。
    nonisolated static func marks(days: [DayStamp], leading: Int, ink: (DayStamp) -> Ink?) -> [Mark] {
        days.enumerated().compactMap { index, day in ink(day).map { Mark(slot: leading + index, day: day.day, ink: $0) } }
    }

    /// 第 `slot` 格的正中：七列一样宽、不留缝，格子是正方形（`MonthColumns.sheet`）。
    nonisolated static func centre(slot: Int, side: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(slot % 7) + 0.5) * side, y: (CGFloat(slot / 7) + 0.5) * side)
    }

    var body: some View {
        Canvas { context, size in
            let side = size.width / 7
            for mark in marks {
                let text = context.resolve(
                    Text(verbatim: "\(mark.day)")
                        .font((roomy ? Font.title2 : .body).monospacedDigit()).fontDesign(.rounded)
                        .foregroundStyle(mark.ink == .future ? Color(.tertiaryLabel) : Color.inkSecondary)
                )
                let fit = text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity))
                let centre = Self.centre(slot: mark.slot, side: side)
                // 和单独一个 `Text` 一样落在整像素上，字才一样清楚。
                let origin = CGPoint(x: ((centre.x - fit.width / 2) * scale).rounded() / scale, y: ((centre.y - fit.height / 2) * scale).rounded() / scale)
                context.draw(text, in: CGRect(origin: origin, size: fit))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct MonthGrid: View {
    let firstDay: Date
    let today: DayStamp
    /// 格子大（竖着的 iPad）：日期的字大一档。
    var roomy = false
    /// 点了还没写过的日子。
    let write: (DayStamp) -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand
    @Environment(\.zoomNamespace) private var namespace

    var body: some View {
        MonthFrame(firstDay: firstDay, roomy: roomy) { day in
            day == today || !store.entries(on: day).isEmpty ? nil : day > today ? .future : .past
        } cell: { day in
            cell(day: day, entries: store.entries(on: day))
        }
    }

    /// 只有一篇时连标题一起读；今天的格子前面加“今天”。
    private func cellLabel(day: DayStamp, entries: [DiaryEntry]) -> String {
        let date = DiaryDates.full(day)
        var label = entries.count == 1 && !entries[0].title.isEmpty
            ? String(localized: "\(date)：\(entries[0].title)", bundle: .app, locale: .app)
            : String(localized: "\(date)，\(entries.count) 篇", bundle: .app, locale: .app)
        if day == today { label = String(localized: "今天，\(label)", bundle: .app, locale: .app) }
        return label
    }

    @ViewBuilder
    private func cell(day: DayStamp, entries: [DiaryEntry]) -> some View {
        if let first = entries.first {
            NavigationLink(value: entries.count == 1 ? Route.entry(first.id) : Route.day(day)) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { AssetImage(id: first.id) }
                    // 左上角压一层暗，白色日期在亮天空上也看得清。
                    .overlay {
                        LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .topLeading, endPoint: .center)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .clipShape(.rect(cornerRadius: 2, style: .continuous))
                    // 叠着的时候最上面一张描一圈纸边，和底下的分得开。
                    .overlay { if entries.count > 1 { RoundedRectangle(cornerRadius: 2, style: .continuous).strokeBorder(Color.paperCard, lineWidth: 1).allowsHitTesting(false) } }
                    .overlay(alignment: .topLeading) {
                        Text("\(day.day)")
                            .font((roomy ? Font.subheadline : .caption).weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.55), radius: 4)
                            .padding(.leading, roomy ? 7 : 4)
                            .padding(.top, roomy ? 6 : 4)
                    }
                    // 一天不止一篇：票叠成一小摞，后面歪着露出另外一两张的角。不写篇数——格子里只有日期一个数。
                    .background {
                        let rest = Array(entries.dropFirst().prefix(2))
                        ZStack {
                            ForEach(Array(rest.enumerated().reversed()), id: \.offset) { index, other in
                                AssetImage(id: other.id)
                                    .clipShape(.rect(cornerRadius: 2, style: .continuous))
                                    .overlay { RoundedRectangle(cornerRadius: 2, style: .continuous).strokeBorder(Color.paperCard, lineWidth: 1) }
                                    .rotationEffect(.degrees(index == 0 ? 9 : -8))
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    // 今天写过：右下角盖一枚小日，像邮戳。
                    .overlay(alignment: .bottomTrailing) {
                        if SealPlaces.sealsDate(of: first, today: today) { WrittenSun().padding(3) }
                    }
                    .zoomSource(first.id, in: entries.count == 1 ? namespace : nil, cornerRadius: 2)
                    // 票面四周留一圈纸边，齿孔打在纸边上。
                    .padding(4)
            }
            .buttonStyle(.press)
            .modifier(OptionalEntryMenu(entry: entries.count == 1 ? first : nil))
            .accessibilityLabel(cellLabel(day: day, entries: entries))
        } else if day == today {
            // 和照片格子一样先撑出正方形，再把日期放进去；否则整行没有照片时格子会被压扁，两位数被截成“…”。
            Button { write(day) } label: {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        Text("\(day.day)")
                            .font((roomy ? Font.title2 : .body).weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                            .foregroundStyle(.white)
                            .frame(width: roomy ? 46 : 34, height: roomy ? 46 : 34)
                            .background(brand, in: .circle)
                    }
            }
            .buttonStyle(.press)
            .accessibilityLabel("今天，\(DiaryDates.full(day))")
            .accessibilityHint(Text("从照片写日记"))
        } else {
            // 数字不在这里：这一版的数字一起画在格子底下（`DayNumbers`）。
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .contentShape(.rect)
                // 不做成按钮：那天没有照片时点了没有反应，不能看起来、读起来像能点的。
                .onTapGesture { write(day) }
                .accessibilityElement()
                .accessibilityLabel(DiaryDates.full(day))
        }
    }
}

// MARK: 某一天

struct DayEntriesView: View {
    let day: DayStamp
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    /// 那天有还没写的照片：空状态下面给“从照片写”。
    @State private var hasPhotos = false

    var body: some View {
        let entries = store.entries(on: day)
        EntriesPage(title: DiaryDates.full(day), rounded: true, entries: entries, plates: false) {
            // “打开今天的日记”（小组件、快捷指令）在今天还没写时也会到这里。
            EmptyStamp(glyph: "calendar", title: "这一天还没写日记",
                       action: hasPhotos ? ("从照片写", { router.addFromPhotos(on: day) }) : nil)
        }
        .task(id: entries.isEmpty) {
            guard entries.isEmpty else { hasPhotos = false; return }
            hasPhotos = await !DayPhotos.unwritten(on: day, store: store).isEmpty
        }
        .navigationTitle(DiaryDates.full(day))
    }
}

/// 日历格子只有一篇日记时才挂上下文菜单；多篇时点进去是当天的列表。
private struct OptionalEntryMenu: ViewModifier {
    let entry: DiaryEntry?
    func body(content: Content) -> some View {
        if let entry { content.entryContextMenu(entry) } else { content }
    }
}
