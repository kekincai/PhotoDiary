import SwiftUI
import Photos

/// 搜索：输入前按标签、地点、时间浏览；查询单（搜索框）在标题下面，跟着内容一起滚走；写了字才贴在状态栏下沿，随时看得到、清得掉。基于本地索引。
/// 再点标签栏里的“搜索”：有输入、筛选或滚动过时回到起点（浏览页顶部）；已在起点就开始输入。
struct SearchView: View {
    enum Range: Hashable {
        case any, month, year, onThisDay, custom

        var title: String {
            switch self {
            case .any: ""  // 没有时间筛选，不显示
            case .month: String(localized: "最近 30 天", bundle: .app, locale: .app)
            case .year: String(localized: "最近一年", bundle: .app, locale: .app)
            case .onThisDay: String(localized: "那年今日", bundle: .app, locale: .app)
            case .custom: String(localized: "选择日期", bundle: .app, locale: .app)
            }
        }
    }

    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Intelligence.self) private var intelligence
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    /// 模型从输入的句子里拆出来的条件（“去年夏天在海边” → 日期 + 关键词）。
    @State private var intent: SearchFilter?
    @State private var tags: [String] = []
    @State private var place: String?
    @State private var range: Range = .any
    /// 自选日期的两头，哪一头都可以空着。浏览页上填了还没按检索时只是票上写着，`range` 是 `.custom` 才生效；已经在看结果时填好就生效。
    @State private var customFrom: DayStamp?
    @State private var customTo: DayStamp?
    @State private var picking: DateEnd?
    /// 在日历里点了几次“完成”：改已有的范围时筛选的个数没变，触感靠它。
    @State private var pickedRanges = 0
    /// 有筛选条件时往下拉：拉过这个距离松手就清掉所有条件。
    /// 下拉了多少。放在单独的对象里、只有镜子读它：放在 @State 里的话每一帧都要重算整页（含全部搜索结果）。
    @State private var pull = PullAmount()
    @State private var armed = false
    @State private var phase: ScrollPhase = .idle
    private static let clearPull: CGFloat = 96
    @FocusState private var focused: Bool
    /// 浏览页滚动位置在顶部附近（再点“搜索”判断是否已在起点）。
    @State private var nearTop = true
    /// 再点“搜索”回到起点时加一，没有筛选变化时也滚回顶部。
    @State private var startRequests = 0
    /// 开始输入、清空文字时页面不在顶上就加一：滑回顶上，查询单回到原位。
    @State private var slipRequests = 0
    @Environment(\.assistiveTechnology) private var assistive
    /// 地点那一排的高度、时间一行几张跟着字号走，和票自己算的一样。
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize
    /// 这一页有多大。
    @State private var page: CGSize = .zero
    private var width: CGFloat { page.width }
    /// iPad 那么宽（竖着也算；分屏窄到手机那么宽不算）：地点票、定期券放大一档，时间那几张排成一行。
    private var roomy: Bool { width >= 700 && !typeSize.isAccessibilitySize }
    private var growth: CGFloat { roomy ? 1.25 : 1 }

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }
    private var isTypingTag: Bool { trimmed.hasPrefix("#") || trimmed.hasPrefix("＃") }
    private var filterKey: [String] { tags + [place ?? "", "\(range)", customFrom?.captionString ?? "", customTo?.captionString ?? ""] }
    private var isFiltering: Bool { !trimmed.isEmpty || !tags.isEmpty || place != nil || range != .any }
    /// 搜索页的起点：浏览页顶部，没有输入、筛选，键盘收着。
    private var isAtStart: Bool { query.isEmpty && !isFiltering && !focused && nearTop }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: query.isEmpty ? [] : [.sectionHeaders]) {
                PageTitle(title: String(localized: "搜索", bundle: .app, locale: .app))
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                Section {
                    if isTypingTag {
                        tagSuggestions
                    } else if !isFiltering {
                        browse.transition(.opacity)
                    } else {
                        Group {
                            filterBar
                            resultsList
                        }
                        .transition(.opacity)
                    }
                } header: {
                    searchBar
                }
            }
            .padding(.bottom, Metrics.bottomBarInset)
            // 点空白处收起键盘。
            .background {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { focused = false }
            }
            // 换了筛选条件就从头显示，连同大标题。
            .background { ScrollToTop(trigger: filterKey + ["\(startRequests)"]) }
            .background { ScrollToTop(trigger: ["\(slipRequests)"], animated: !reduceMotion) }
        }
        .background(Color.canvas.ignoresSafeArea())
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { page = $0 }
        .scrollDismissesKeyboard(.immediately)
        // 有筛选条件时，往下拉到底再松手就清掉：一面镜子里的富士随着下拉沉下去，拉够了镜面变成主题色。
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            max(0, -(geo.contentOffset.y + geo.contentInsets.top))
        } action: { _, amount in
            guard isFiltering, phase == .interacting || phase == .decelerating else { pull.value = 0; return }
            pull.value = amount
            let nowArmed = phase == .interacting && amount > Self.clearPull
            if nowArmed != armed { withAnimation(.snappy) { armed = nowArmed } }
        }
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top < 24
        } action: { _, top in
            nearTop = top
        }
        .onScrollPhaseChange { _, newPhase in
            phase = newPhase
            if newPhase != .interacting, armed { clearFilters() }
            if newPhase == .idle { pull.value = 0 }
        }
        .overlay(alignment: .top) {
            if isFiltering {
                PullToClearIndicator(pull: pull, threshold: Self.clearPull, armed: armed)
                    .allowsHitTesting(false)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: armed) { _, new in new }
        // 离开搜索页（切到别的标签、点开一篇日记）时收起键盘，不让键盘留在别的页面上。
        .onChange(of: router.tab == .search && router.searchPath.isEmpty) { _, visible in
            if !visible { focused = false }
        }
        .onChange(of: focused) { _, typing in
            router.isTypingSearch = typing
            if typing, !nearTop { slipRequests += 1 }
        }
        .onChange(of: router.scrollToTopRequests[.search]) { backToStart() }
        // 快捷指令带着文字打开：换成这段文字，其他条件清掉。
        .onChange(of: router.searchRequest, initial: true) { _, request in
            guard let request else { return }
            router.searchRequest = nil
            tags = []
            place = nil
            range = .any
            query = request
        }
        .navigationTitle("搜索")
        // 停下来半秒再问模型；字面匹配的结果先出来，模型拆出来的条件到了再并进去。
        .task(id: trimmed) {
            let text = trimmed
            guard intelligence.isEnabled, !isTypingTag, text.count >= 2 else {
                if intent != nil { withAnimation(.snappy) { intent = nil } }
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            let context = SearchContext(today: .today, tags: store.allTags, places: store.places.map(\.name))
            let result = await intelligence.engine.interpret(text, context: context)?.resolved(in: context)
            guard !Task.isCancelled, text == trimmed else { return }
            withAnimation(.snappy) { intent = result }
        }
        .sensoryFeedback(.selection, trigger: [tags.count, place == nil ? 0 : 1, range == .any ? 0 : 1, pickedRanges])
        .sheet(item: $picking) { end in
            DateRangeCalendar(from: customFrom, to: customTo, active: end, side: page.width >= SpreadLayout.spreadWidth && page.width > page.height, roomy: roomy) { from, to, search in
                customFrom = from
                customTo = to
                if from == nil, to == nil {
                    if range == .custom { range = .any }
                } else if Self.appliesPickedDates(search: search, filtering: isFiltering) {
                    range = .custom
                    pickedRanges += 1
                }
            }
        }
    }

    /// 下拉到底松手：所有筛选条件一起淡出，回到浏览。
    private func clearFilters() {
        armed = false
        focused = false
        withAnimation(.snappy) {
            tags = []
            place = nil
            range = .any
            query = ""
        }
    }

    // MARK: 输入前：标签、地点、时间

    @ViewBuilder private var browse: some View {
        if store.diaries.isEmpty {
            EmptyStamp(glyph: "search", title: "搜索日记")
        } else {
            if !store.tagCounts.isEmpty {
                groupTitle(String(localized: "标签", bundle: .app, locale: .app)).padding(.top, 16)
                // 每枚签左边自带 13 点线位，签与签之间看上去是 15。
                FlowLayout(spacing: 2, lineSpacing: 8) {
                    ForEach(store.tagCounts, id: \.name) { tag in
                        Button { tags = [tag.name]; focused = false } label: { TagLabel(name: tag.name, count: tag.count, size: .large) }
                            .buttonStyle(.tag)
                    }
                }
                // 线垂在页边的留白里，纸的左沿和标题对齐。
                .padding(.leading, Metrics.text - TagShape.lane(TagSize.large.height))
                .padding(.trailing, Metrics.page)
            }

            let places = store.places
            if !places.isEmpty {
                groupTitle(String(localized: "地点", bundle: .app, locale: .app)).padding(.top, 28)
                ScrollView(.horizontal) {
                    // 像一版票：隔开一点，齿孔看得清。
                    LazyHStack(spacing: 10) {
                        ForEach(places, id: \.name) { item in
                            Button { place = item.name; focused = false } label: { placeStamp(item) }
                                .buttonStyle(.card)
                        }
                    }
                }
                .contentMargins(.horizontal, Metrics.page, for: .scrollContent)
                .scrollIndicators(.hidden)
                .frame(height: PlaceStampLayout(type: CardType.scale(type) * growth).size.height)
                // 纸的侧面、按下时沉下去的那一点不被滚动区域裁掉。
                .scrollClipDisabled()
                .environment(\.paperGrowth, growth)
            }

            groupTitle(String(localized: "时间", bundle: .app, locale: .app)).padding(.top, 28)
            VStack(spacing: 10) {
                ForEach(timeRows, id: \.self) { row in
                    TimePassRow(spacing: 12) {
                        ForEach(row, id: \.self) { option in
                            if option == .custom {
                                // 自己填的那张：点哪一格填哪一头，按票根才检索；两格都空着时按票根先去填。
                                DateForm(title: option.title, from: customFrom, to: customTo,
                                         pick: { focused = false; picking = $0 },
                                         search: {
                                             focused = false
                                             if customFrom == nil, customTo == nil { picking = .start } else { range = .custom; pickedRanges += 1 }
                                         })
                                    // 和别的票排在一行时宽一些：两个格子加检索键。
                                    .passWeight(row.count > 1 ? 1.6 : 1)
                            } else {
                                Button { focused = false; range = option } label: { timePass(option, low: row.count == 1) }
                                    .buttonStyle(.card)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.page)
            .environment(\.paperGrowth, growth)
        }
    }

    /// 一行放哪几张票：上面两张现成的；那年今日有日记时自己一行；最后是自己填的那张，独占一行才放得下两格和检索键。
    /// 字大了一行放不下两张，就一行一张。iPad 那么宽时全排在一行，两头顶到页边。
    private var timeRows: [[Range]] {
        Self.timeRows(roomy: roomy, large: CardType.scale(type) > TimePassLayout.pairLimit, recalled: !store.onThisDay.isEmpty)
    }

    /// `large`：字大到一行放不下两张；`recalled`：那年今日有日记。
    nonisolated static func timeRows(roomy: Bool, large: Bool, recalled: Bool) -> [[Range]] {
        let recalled: [Range] = recalled ? [.onThisDay] : []
        if roomy, !large { return [[.month, .year] + recalled + [.custom]] }
        let ready: [[Range]] = large ? [[.month], [.year]] : [[.month, .year]]
        return ready + recalled.map { [$0] } + [[.custom]]
    }

    /// 选日期那一页收起时这一段日子生不生效：按票根“检索”的生效；按“完成”的，只有已经在看结果时生效——
    /// 那时没有票可以“先放着”，填好就是筛。浏览页上“完成”只是写在票上。
    nonisolated static func appliesPickedDates(search: Bool, filtering: Bool) -> Bool { search || filtering }

    /// 一段时间是一张定期券。票面上的起讫就是筛选用的范围，篇数是点进去看到的。
    private func timePass(_ option: Range, low: Bool) -> some View {
        let period = option == .custom ? nil : dayRange(option)
        let count = switch option {
        case .any, .custom: 0
        case .onThisDay: store.onThisDay.count
        case .month, .year: store.search(text: "", tags: [], days: period).count
        }
        let days = option == .onThisDay ? DayStamp.today...DayStamp.today : period
        return TimePass(title: option.title, days: days, count: count, low: low)
    }

    private func groupTitle(_ title: String) -> some View {
        SectionTitle(title: title)
            .padding(.horizontal, Metrics.text)
            .padding(.bottom, 14)
    }

    /// 一个地点是一枚纪念邮票：封面是这个地点的代表照片，浏览时不换；戳上的日子是封面那一篇的。
    private func placeStamp(_ item: DiaryStore.PlaceGroup) -> some View {
        let day = store.entry(item.cover)?.displayDate
        return CardPhoto(id: item.cover, pointSize: PlaceStampLayout(type: CardType.scale(type) * growth).picture.size) {
            PlaceStamp(name: item.name, count: item.count, date: day.map(DiaryDates.postmark) ?? "", year: day.map(DiaryDates.year) ?? "", picture: $0)
        }
    }

    // MARK: 输入 # 时：标签联想

    private var tagSuggestions: some View {
        let q = CaptionFormat.tagName(typed: trimmed)
        let matches = store.tagCounts.filter { q.isEmpty || $0.name.localizedStandardContains(q) }
        return Group {
            if matches.isEmpty {
                // 一个标签都没有时说没有标签，不说没有“这个”。
                (store.tagCounts.isEmpty ? Text("还没有标签") : Text("没有这个标签"))
                    .font(.footnote)
                    .foregroundStyle(Color.meta)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Metrics.text)
            } else {
                FlowLayout(spacing: 2, lineSpacing: 8) {
                    ForEach(matches, id: \.name) { tag in
                        Button {
                            if !tags.contains(tag.name) { tags.append(tag.name) }
                            query = ""
                            focused = false
                        } label: { TagLabel(name: tag.name, count: tag.count, size: .large) }
                            .buttonStyle(.tag)
                    }
                }
                // 线垂在页边的留白里，纸的左沿和标题对齐。
                .padding(.leading, Metrics.text - TagShape.lane(TagSize.large.height))
                .padding(.trailing, Metrics.page)
            }
        }
        .padding(.top, 16)
    }

    // MARK: 结果

    /// 模型拆出来、而且还没被采纳成正式条件的部分。采纳过的（标签已选、地点已选、日期已选）不再重复显示。
    private var visibleIntent: SearchFilter? {
        guard var intent else { return nil }
        intent.tags.removeAll(where: tags.contains)
        if place != nil || intent.place == place { intent.place = nil }
        if range != .any { intent.days = nil }
        intent.keywords.removeAll { $0.matchesLoosely(trimmed) }
        return intent.isEmpty ? nil : intent
    }

    private var results: [DiaryEntry] {
        var out = store.search(text: query, tags: tags, days: dayRange)
        if let intent = visibleIntent {
            // 模型的条件和已选条件一起查，结果并进字面匹配的结果里。
            var combined = intent
            combined.tags = (tags + intent.tags).uniqued()
            if let place { combined.place = place }
            let explicit = dayRange
            let extra = store.search(combined).filter { e in explicit.map { $0.contains(e.day) } ?? true }
            let seen = Set(out.map(\.id))
            out = (out + extra.filter { !seen.contains($0.id) }).sorted(by: DiaryEntry.newestFirst)
        }
        if range == .onThisDay {
            let ids = Set(store.onThisDay.map(\.id))
            out = out.filter { ids.contains($0.id) }
        }
        if let place { out = out.filter { $0.placeName == place } }
        return out
    }

    /// 结果和日记列表是同一种明信片，按月分开（PostcardList）。
    @ViewBuilder private var resultsList: some View {
        let results = self.results
        if results.isEmpty {
            // 不用系统的 ContentUnavailableView.search：它的文字跟系统语言，App 内切换语言时不会变。
            EmptyStamp(glyph: "empty.search", title: "没有找到", action: ("清除条件", clearFilters))
        } else {
            PostcardList(entries: results).padding(.top, 20)
        }
    }

    /// 已选的筛选条件：主题色的荷札，撕线右边一个 ✕ 去掉；日期点一下回到日历改。
    /// 还没选日期时，末尾多一个日历按钮，直接加日期。
    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    FilterToken(label: tag, spoken: Spoken.tag(tag)) {
                        withAnimation(.snappy) { tags.removeAll { $0 == tag } }
                    }
                }
                if let place {
                    FilterToken(label: place, spoken: Spoken.place(place), symbol: "glyph.place") {
                        withAnimation(.snappy) { self.place = nil }
                    }
                }
                if range != .any {
                    FilterToken(label: range == .custom ? customRangeTitle : range.title, symbol: "glyph.calendar",
                                edit: { focused = false; picking = .start }) {
                        withAnimation(.snappy) { range = .any }
                    }
                } else {
                    Button { focused = false; picking = .start } label: {
                        // 一枚还没写的签：再挂一个日期。
                        BlankSlip { Image("glyph.calendar.plus").font(.body.weight(.medium)) }
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.tag)
                    .accessibilityLabel(Text(Range.custom.title))
                }
                // 模型理解出来的条件：纸色的荷札，前面一枚 Apple Intelligence 标记。点一下采纳成正式条件。
                if let intent = visibleIntent {
                    IntelligenceMark()
                        .padding(.leading, 4)
                    ForEach(intent.tags, id: \.self) { tag in
                        IntentToken(label: tag, spoken: Spoken.tag(tag)) {
                            if !tags.contains(tag) { tags.append(tag) }
                        }
                    }
                    if let suggested = intent.place {
                        IntentToken(label: suggested, spoken: Spoken.place(suggested), symbol: "glyph.place") {
                            place = suggested
                        }
                    }
                    if let days = intent.days {
                        IntentToken(label: DiaryDates.range(days.lowerBound, days.upperBound), symbol: "glyph.calendar") {
                            customFrom = days.lowerBound
                            customTo = days.upperBound
                            range = .custom
                        }
                    }
                    ForEach(intent.keywords, id: \.self) { word in
                        IntentToken(label: word) { query = word }
                    }
                }
                // 下拉清除这个手势 VoiceOver、切换控制做不了：给他们一个按钮。
                if assistive.isRunning {
                    Button("清除筛选", action: clearFilters)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Metrics.Spacing.s)
                        .frame(minHeight: 38)
                }
            }
            // 每枚签的点按区都是 44 高。
            .padding(.vertical, 7)
        }
        .contentMargins(.horizontal, Metrics.page, for: .scrollContent)
        .scrollIndicators(.hidden)
    }

    /// 两头都有写起讫；只有一头写“某天 起”“至 某天”。
    private var customRangeTitle: String {
        switch (customFrom, customTo) {
        case let (from?, to?): return DiaryDates.range(min(from, to), max(from, to))
        case let (from?, nil):
            let date = DiaryDates.full(from)
            return String(localized: "\(date) 起", bundle: .app, locale: .app)
        case let (nil, to?):
            let date = DiaryDates.full(to)
            return String(localized: "至 \(date)", bundle: .app, locale: .app)
        case (nil, nil): return Range.custom.title
        }
    }

    private var dayRange: ClosedRange<DayStamp>? { dayRange(range) }

    /// 都是整天，按日记显示的那一天筛（DiaryStore.search）：票面和标签上写的起讫就是筛出来的范围。
    private func dayRange(_ range: Range) -> ClosedRange<DayStamp>? {
        let cal = Calendar.diary, now = Date.now
        func days(_ a: Date, _ b: Date) -> ClosedRange<DayStamp> { DayStamp(min(a, b))...DayStamp(max(a, b)) }
        switch range {
        case .any, .onThisDay: return nil
        case .month: return days(cal.date(byAdding: .day, value: -30, to: now) ?? now, now)
        case .year: return days(cal.date(byAdding: .year, value: -1, to: now) ?? now, now)
        case .custom:
            // 空着的那一头不设限。
            guard customFrom != nil || customTo != nil else { return nil }
            let from = customFrom ?? DayStamp(.distantPast), to = customTo ?? DayStamp(.distantFuture)
            return min(from, to)...max(from, to)
        }
    }

    // MARK: 查询单：标题下面，跟着滚走；写了字才吸顶

    /// iPad 那么宽时查询单还是手机上那样的长短，自己一行、居中：不拉成横贯一屏的一条，也不顶到角上（用户 2026-12-26 定）。
    private var searchBar: some View {
        slip
            .frame(maxWidth: roomy ? Self.slipWidth : .infinity)
            .padding(.horizontal, Metrics.page)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: roomy ? .center : .leading)
    }

    private static let slipWidth: CGFloat = 420

    private var slip: some View {
        HStack(spacing: 0) {
            Image("glyph.search")
                .glyphTones()
                .font(.system(size: 20, weight: .medium))
                .frame(width: 50)
                .slipStub(.leading)
                .accessibilityHidden(true)
            TextField(text: $query, prompt: Text("日记内容、地点、#标签#").foregroundStyle(Color.meta)) { Text("日记内容、地点、#标签#") }
                .font(.body)
                .focused($focused)
                .submitLabel(.search)
                .onSubmit(submit)
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .frame(minHeight: 50)
            if !query.isEmpty {
                // 清除只清空文字，键盘保留，方便接着输入（系统搜索框的做法）。
                // 没有字就不吸顶了：滚下去以后清的，跟着回到顶上。
                PaperClearButton {
                    query = ""
                    if !nearTop { slipRequests += 1 }
                }
                    .transition(.opacity)
            }
        }
        .contentShape(.rect)
        .onTapGesture { focused = true }
        .paperField(cornerRadius: 6)
        .animation(reduceMotion ? nil : .snappy, value: query.isEmpty)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// 再点标签栏里的“搜索”：先回到起点；已在起点就开始输入（系统标签栏的做法）。
    private func backToStart() {
        if isAtStart {
            focused = true
            return
        }
        focused = false
        withAnimation(.move) {
            query = ""
            intent = nil
            tags = []
            place = nil
            range = .any
        }
        startRequests += 1
    }

    /// 输入 “#旅行#” 或 “#旅行” 后回车：变成标签筛选。
    private func submit() {
        guard isTypingTag else { return }
        let name = CaptionFormat.tagName(typed: trimmed)
        if let tag = store.allTags.first(where: { $0 == name }) ?? store.allTags.first(where: { $0.localizedStandardContains(name) }) {
            if !tags.contains(tag) { tags.append(tag) }
            query = ""
        }
    }
}

/// 触发值一变就把所在的滚动视图滚回最顶上，连同大标题。
/// SwiftUI 的 scrollTo 只能到内容顶端（停在收起的导航栏下面，而且这台设备上收起后不显示小标题），
/// 所以借 UIKit 直接设偏移。
private struct ScrollToTop: UIViewRepresentable {
    let trigger: [String]
    /// 滑回去，不是一下子跳回去。
    var animated = false

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        context.coordinator.last = trigger
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard context.coordinator.last != trigger else { return }
        context.coordinator.last = trigger
        DispatchQueue.main.async {
            var ancestor: UIView? = view
            while let current = ancestor, !(current is UIScrollView) { ancestor = current.superview }
            guard let scroll = ancestor as? UIScrollView else { return }
            if animated {
                scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: true)
                return
            }
            // 先越过顶端一点，导航栏才会展开成大标题（内容边距随之变大）；下一轮再贴回新的顶端。
            scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top - 80), animated: false)
            DispatchQueue.main.async {
                scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: false)
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator { var last: [String]? }
}

/// 一个已选的筛选条件：一枚主题色的荷札，标签、地点、日期都是。撕线右边的 ✕ 是独立的按钮，点得准，也一眼看得出能去掉。
struct FilterToken: View {
    let label: String
    /// 读给 VoiceOver 的（“标签“旅行””），不写就读 label。
    var spoken: String?
    var symbol: String?
    var edit: (() -> Void)?
    let remove: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 挂上、撕下各走到几成。筛选条整条出现、整条消失时，里面的签没有自己的转场，所以自己走。
    @State private var hung: Double = 0
    @State private var torn: Double = 0

    var body: some View {
        TagSlip(selected: true) {
            if let edit {
                Button(action: edit) { TokenFace(label: label, symbol: symbol) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(spoken ?? label)
                    .accessibilityHint(Text("选择日期"))
            } else {
                TokenFace(label: label, symbol: symbol)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken ?? label)
            }
        } stub: {
            Button(action: tear) {
                Image("glyph.xmark")
                    .font(.footnote.weight(.bold))
                    // 签只有 36 高：点按区往四周让出去，够 44。
                    .contentShape(Rectangle().inset(by: -15))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("去掉“\(spoken ?? label)”"))
        }
        .frame(minHeight: 44)
        .modifier(TagAction(progress: hung) { [reduceMotion] in TagMotion.hang($0, still: reduceMotion) })
        .modifier(TagAction(progress: torn) { [reduceMotion] in TagMotion.tear($0, still: reduceMotion) })
        .onAppear { withAnimation(.linear(duration: TagMotion.hangTime)) { hung = 1 } }
    }

    /// 先撕票根；签身开始掉的同时就去掉这个条件，旁边的签一起靠过来。连着点只算一次。
    private func tear() {
        guard torn == 0 else { return }
        withAnimation(.linear(duration: TagMotion.tearTime)) { torn = 1 }
        Task {
            try? await Task.sleep(for: .seconds(TagMotion.stubTime))
            remove()
        }
    }
}

/// 模型理解出来、还没采纳的条件：同一枚签，还是纸色，点一下变成正式的筛选条件。
struct IntentToken: View {
    let label: String
    var spoken: String?
    var symbol: String?
    let accept: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: accept) {
            TagSlip { TokenFace(label: label, symbol: symbol) }
                .frame(minHeight: 44)
        }
        .buttonStyle(.tag)
        .accessibilityLabel(spoken ?? label)
        .accessibilityHint(Text("加入筛选"))
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
    }
}

/// 签上写的条件；地点、日期前面有小图标，标签没有（签本身就是标签的样子）。
private struct TokenFace: View {
    let label: String
    let symbol: String?

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(symbol).font(.footnote.weight(.semibold)) }
            Text(verbatim: label)
        }
        .contentShape(Rectangle().inset(by: -8))
    }
}
