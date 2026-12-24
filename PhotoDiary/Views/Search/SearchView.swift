import SwiftUI
import Photos

/// 搜索：输入前按标签、地点、时间浏览；搜索框在底部。基于本地索引。
/// 底栏左边的 🔍 是“当前标签”：有输入、筛选、键盘或滚动过时点它回到起点（浏览页顶部）；已在起点再点换出标签栏。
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

        /// 时间块左上角的图标。
        var glyph: String {
            switch self {
            case .any, .month: "calendar"
            case .year: "review"
            case .onThisDay: "onthisday"
            case .custom: "calendar.plus"
            }
        }
    }

    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Intelligence.self) private var intelligence
    @Environment(\.brand) private var brand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    /// 模型从输入的句子里拆出来的条件（“去年夏天在海边” → 日期 + 关键词）。
    @State private var intent: SearchFilter?
    @State private var tags: [String] = []
    @State private var place: String?
    @State private var range: Range = .any
    @State private var customFrom = Calendar.diary.date(byAdding: .month, value: -3, to: .now) ?? .now
    @State private var customTo = Date.now
    @State private var showCustom = false
    /// 在日历里点了几次“完成”：改已有的范围时筛选的个数没变，触感靠它。
    @State private var pickedRanges = 0
    /// 有筛选条件时往下拉：拉过这个距离松手就清掉所有条件。
    /// 下拉了多少。放在单独的对象里、只有镜子读它：放在 @State 里的话每一帧都要重算整页（含全部搜索结果）。
    @State private var pull = PullAmount()
    @State private var armed = false
    @State private var phase: ScrollPhase = .idle
    private static let clearPull: CGFloat = 96
    @FocusState private var focused: Bool
    /// 浏览页滚动位置在顶部附近（点 🔍 判断是否已在起点）。
    @State private var nearTop = true
    /// 点 🔍 回到起点时加一，没有筛选变化时也滚回顶部。
    @State private var startRequests = 0
    @Environment(\.isWide) private var wide
    @Environment(\.assistiveTechnology) private var assistive

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }
    private var isTypingTag: Bool { trimmed.hasPrefix("#") || trimmed.hasPrefix("＃") }
    private var filterKey: [String] { tags + [place ?? "", "\(range)", "\(customFrom)", "\(customTo)"] }
    private var isFiltering: Bool { !trimmed.isEmpty || !tags.isEmpty || place != nil || range != .any }
    /// 搜索页的起点：浏览页顶部，没有输入、筛选，键盘收着。
    private var isAtStart: Bool { query.isEmpty && !isFiltering && !focused && nearTop }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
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
            }
            .padding(.bottom, 40)
            // 点空白处收起键盘。
            .background {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { focused = false }
            }
            // 换了筛选条件就从头显示，连同大标题。
            .background { ScrollToTop(trigger: filterKey + ["\(startRequests)"]) }
        }
        .background(Color.canvas.ignoresSafeArea())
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
            // 换出标签栏后又滚动页面：还在搜，换回搜索框。
            if newPhase == .interacting, router.searchShowsTabBar { router.searchShowsTabBar = false }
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
        .toolbarTitleDisplayMode(.large)
        .safeAreaInset(edge: .bottom, spacing: 0) { searchBar }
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
        .sheet(isPresented: $showCustom) {
            DateRangeCalendar(initial: range == .custom ? (DayStamp(customFrom), DayStamp(customTo)) : nil) { from, to in
                customFrom = from.date
                customTo = to.date
                range = .custom
                pickedRanges += 1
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
                FlowLayout(spacing: 8) {
                    ForEach(store.tagCounts, id: \.name) { tag in
                        Button { tags = [tag.name]; focused = false } label: { tagChip(tag.name, count: tag.count) }
                            .buttonStyle(.press)
                    }
                }
                .padding(.horizontal, Metrics.page)
            }

            let places = store.places
            if !places.isEmpty {
                groupTitle(String(localized: "地点", bundle: .app, locale: .app)).padding(.top, 28)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 8) {
                        ForEach(places, id: \.name) { item in
                            Button { place = item.name; focused = false } label: { placeCard(item) }
                                .buttonStyle(.press)
                        }
                    }
                }
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .scrollIndicators(.hidden)
                .frame(height: 172)
                // 卡片的投影不被滚动区域裁掉。
                .scrollClipDisabled()
            }

            groupTitle(String(localized: "时间", bundle: .app, locale: .app)).padding(.top, 28)
            // 每段时间的日记只查一次：卡片上的篇数和封面都从这里取。
            let found = timeEntries
            let covers = timeCovers(found)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: wide ? 4 : 2), spacing: 10) {
                ForEach(timeOptions, id: \.self) { option in
                    Button {
                        focused = false
                        // 自选日期：在日历里点完“完成”才生效。
                        if option == .custom { showCustom = true } else { range = option }
                    } label: { timeTile(option, count: found[option]?.count ?? 0, cover: covers[option]) }
                        .buttonStyle(.press)
                }
            }
            .padding(.horizontal, Metrics.page)
        }
    }

    /// 那年今日没有日记时不列出来。
    private var timeOptions: [Range] {
        store.onThisDay.isEmpty ? [.month, .year, .custom] : [.onThisDay, .month, .year, .custom]
    }

    private func entries(in option: Range) -> [DiaryEntry] {
        option == .onThisDay ? store.onThisDay : store.search(text: "", tags: [], range: dateRange(option))
    }

    /// 那年今日、最近 30 天、最近一年各自的日记。
    private var timeEntries: [Range: [DiaryEntry]] {
        [.onThisDay: store.onThisDay, .month: entries(in: .month), .year: entries(in: .year)]
    }

    /// 每块时间卡片的封面：这段时间里最近写的一张。几块尽量不用同一张：最近一年去掉最近 30 天里的，
    /// “选择日期”用一年以前的；哪块没得挑了就用这段时间里的全部。
    /// 封面不轮换：正在辨认的图不会换掉；照片删了、日记变了才跟着换。
    private func timeCovers(_ found: [Range: [DiaryEntry]]) -> [Range: String] {
        let month = (found[.month] ?? []).map(\.id)
        let year = (found[.year] ?? []).map(\.id)
        let all = store.diaries.map(\.id)
        let monthSet = Set(month)
        let yearSet = Set(year)
        let yearOnly = year.filter { !monthSet.contains($0) }
        let older = all.filter { !yearSet.contains($0) }
        return [
            .onThisDay: store.onThisDay.first?.id,
            .month: month.first,
            .year: (yearOnly.isEmpty ? year : yearOnly).first,
            .custom: (older.isEmpty ? all : older).first,
        ].compactMapValues { $0 }
    }

    /// 时间范围也用照片表示，和地点卡片一样压白字。
    /// 每块左上角一个小图标。
    private func timeTile(_ option: Range, count: Int, cover: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.Radius.card, style: .continuous)
        return (cover == nil ? Color.paperCard : Color.tile)
            .frame(height: 96)
            .overlay {
                if let cover {
                    AssetImage(id: cover, pointSize: CGSize(width: 220, height: 96))
                    PhotoScrim(edge: .bottom, strength: 0.6)
                }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    if count > 0 {
                        Text("\(count) 篇")
                            .font(.caption.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                            .opacity(0.85)
                    }
                }
                .foregroundStyle(cover == nil ? Color.ink : .white)
                .padding(12)
            }
            .overlay(alignment: .topLeading) { TileGlyph(name: option.glyph, size: 16, onPhoto: cover != nil) }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(cover == nil ? Color.rim : .white.opacity(0.16), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.06), radius: 6, y: 3)
            .contentShape(shape)
            // 固定高度的照片块：字号封顶，读不清的靠 VoiceOver 和大字查看。
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .combine)
    }

    private func groupTitle(_ title: String) -> some View {
        SectionTitle(title: title)
            .padding(.horizontal, Metrics.text)
            .padding(.bottom, 14)
    }

    private func tagChip(_ name: String, count: Int) -> some View {
        Chip(fill: brand.soft(), border: brand.opacity(0.22)) {
            Text(verbatim: "#\(name)#")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(brand)
            Text("\(count)")
                .font(.footnote.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(brand.opacity(0.7))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Spoken.tag(name))，\(count) 篇"))
    }

    /// 地点卡片：封面是这个地点的代表照片，浏览时不换。
    private func placeCard(_ item: DiaryStore.PlaceGroup) -> some View {
        AssetImage(id: item.cover, pointSize: CGSize(width: 140, height: 172))
            .frame(width: 140, height: 172)
            .overlay(alignment: .bottom) {
                PhotoScrim(edge: .bottom, strength: 0.62)
                    .frame(height: 103)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.callout.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("\(item.count) 篇")
                        .font(.caption.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                        .opacity(0.85)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .overlay(alignment: .topLeading) { TileGlyph(name: "place", size: 14, onPhoto: true) }
            .clipShape(.rect(cornerRadius: Metrics.Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.Radius.card, style: .continuous)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .combine)
    }

    // MARK: 输入 # 时：标签联想

    private var tagSuggestions: some View {
        let q = String(trimmed.dropFirst()).trimmingCharacters(in: CharacterSet(charactersIn: "#＃"))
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
                FlowLayout(spacing: 8) {
                    ForEach(matches, id: \.name) { tag in
                        Button {
                            if !tags.contains(tag.name) { tags.append(tag.name) }
                            query = ""
                            focused = false
                        } label: { tagChip(tag.name, count: tag.count) }
                            .buttonStyle(.press)
                    }
                }
                .padding(.horizontal, Metrics.page)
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
        intent.keywords.removeAll { $0.compare(trimmed, options: [.caseInsensitive, .widthInsensitive]) == .orderedSame }
        return intent.isEmpty ? nil : intent
    }

    private var results: [DiaryEntry] {
        var out = store.search(text: query, tags: tags, range: dateRange)
        if let intent = visibleIntent {
            // 模型的条件和已选条件一起查，结果并进字面匹配的结果里。
            var combined = intent
            combined.tags = (tags + intent.tags).uniqued()
            if let place { combined.place = place }
            let explicit = dateRange
            let extra = store.search(combined).filter { e in explicit.map { $0.contains(e.sortDate) } ?? true }
            let seen = Set(out.map(\.id))
            out = (out + extra.filter { !seen.contains($0.id) }).sorted { $0.sortDate > $1.sortDate }
        }
        if range == .onThisDay {
            let ids = Set(store.onThisDay.map(\.id))
            out = out.filter { ids.contains($0.id) }
        }
        if let place { out = out.filter { $0.placeName == place } }
        return out
    }

    /// 结果按月分组，月份标题和日记页一样。
    @ViewBuilder private var resultsList: some View {
        let results = self.results
        if results.isEmpty {
            // 不用系统的 ContentUnavailableView.search：它的文字跟系统语言，App 内切换语言时不会变。
            EmptyStamp(glyph: "empty.search", title: "没有找到", action: ("清除条件", clearFilters))
        } else {
            ForEach(Array(months(of: results).enumerated()), id: \.element.start) { index, month in
                MonthHeading(date: month.start, count: month.entries.count)
                    .padding(.horizontal, Metrics.text)
                    .padding(.top, index == 0 ? 16 : 20)
                ForEach(month.entries) { entry in
                    NavigationLink(value: Route.entry(entry.id)) {
                        EntryRow(entry: entry, showsSeparator: entry.id != month.entries.last?.id)
                    }
                    .buttonStyle(EntryRow.pressStyle)
                    .entryContextMenu(entry)
                }
            }
        }
    }

    private func months(of entries: [DiaryEntry]) -> [(start: Date, entries: [DiaryEntry])] {
        let cal = Calendar.diary
        var out: [(start: Date, entries: [DiaryEntry])] = []
        for entry in entries {
            let start = cal.dateInterval(of: .month, for: entry.day.date)?.start ?? entry.day.date
            if out.last?.start == start { out[out.count - 1].entries.append(entry) } else { out.append((start, [entry])) }
        }
        return out
    }

    /// 已选的筛选条件：主题色实心胶囊，右边一个圆形 ✕ 去掉；日期点一下回到日历改。
    /// 还没选日期时，末尾多一个日历按钮，直接加日期。
    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    FilterToken(label: "#\(tag)#", spoken: Spoken.tag(tag)) {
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
                                edit: { focused = false; showCustom = true }) {
                        withAnimation(.snappy) { range = .any }
                    }
                } else {
                    Button { focused = false; showCustom = true } label: {
                        Image("glyph.calendar.plus")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Color.ink)
                            .frame(width: 46, height: 38)
                            .background(Color.paperCard, in: .capsule)
                            .overlay { Capsule().strokeBorder(Color.rim, lineWidth: 0.5) }
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(Text(Range.custom.title))
                }
                // 模型理解出来的条件：浅色胶囊，前面一枚 Apple Intelligence 标记。点一下采纳成正式条件。
                if let intent = visibleIntent {
                    IntelligenceMark()
                        .padding(.leading, 4)
                    ForEach(intent.tags, id: \.self) { tag in
                        IntentToken(label: "#\(tag)#", spoken: Spoken.tag(tag)) {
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
                            customFrom = days.lowerBound.date
                            customTo = days.upperBound.date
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
            .padding(.vertical, 10)
        }
        .contentMargins(.horizontal, Metrics.page, for: .scrollContent)
        .scrollIndicators(.hidden)
    }

    private var customRangeTitle: String {
        DiaryDates.range(DayStamp(min(customFrom, customTo)), DayStamp(max(customFrom, customTo)))
    }

    private var dateRange: ClosedRange<Date>? { dateRange(range) }

    private func dateRange(_ range: Range) -> ClosedRange<Date>? {
        let cal = Calendar.diary
        switch range {
        case .any, .onThisDay: return nil
        case .month: return (cal.date(byAdding: .day, value: -30, to: .now) ?? .now)...Date.now
        case .year: return (cal.date(byAdding: .year, value: -1, to: .now) ?? .now)...Date.now
        case .custom:
            let from = cal.startOfDay(for: min(customFrom, customTo))
            let to = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: max(customFrom, customTo)))!.addingTimeInterval(-1)
            return from...to
        }
    }

    // MARK: 底部：🔍 + 玻璃搜索框

    private var searchBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                // iPad 有系统标签栏，左边不需要 🔍。
                if !wide {
                    Button(action: tapSearchTab) {
                        Image(AppTab.search.symbol)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(brand)
                            .frame(width: 54, height: 54)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.press)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel(isAtStart
                        ? Text("展开标签栏，当前是\(AppTab.search.title)")
                        : Text("回到搜索首页"))
                    .accessibilityIdentifier("search-dock-tab")
                    .largeContent(AppTab.search.title, image: AppTab.search.symbol)
                }

                HStack(spacing: 10) {
                    TextField("日记内容、地点、#标签#", text: $query)
                        .font(.body)
                        .focused($focused)
                        .submitLabel(.search)
                        .onSubmit(submit)
                    if !query.isEmpty {
                        // 清除只清空文字，键盘保留，方便接着输入（系统搜索框的做法）。
                        Button { query = "" } label: {
                            Image("glyph.xmark.circle.fill")
                                .foregroundStyle(Color.meta)
                                .frame(width: 44, height: 44)
                                .contentShape(.rect)
                        }
                        .padding(.trailing, -12)
                        .accessibilityLabel("清除")
                    }
                }
                .padding(.horizontal, Metrics.page)
                .frame(minHeight: 54)
                .glassEffect(.regular.interactive(), in: .capsule)
                .onTapGesture { focused = true }
            }
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, Metrics.page)
        .padding(.bottom, 6)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            BottomFade(height: 140).ignoresSafeArea(edges: .bottom)
        }
        // 换成标签栏时只是藏起来，不拿走：拿走的话底部安全区变了，页面会跳一下。
        .opacity(hidesBar ? 0 : 1)
        .allowsHitTesting(!hidesBar)
        .accessibilityHidden(hidesBar)
        .animation(.move, value: hidesBar)
    }

    private var hidesBar: Bool { !wide && router.searchShowsTabBar }

    /// 左下角 🔍：和“再点当前标签”一样先回到起点；已在起点再点，换出标签栏去别的标签。
    private func tapSearchTab() {
        if isAtStart {
            router.searchShowsTabBar = true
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
        let name = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "#＃ "))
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

/// 一个已选的筛选条件。整颗胶囊是主题色（选中态），✕ 是独立的按钮，点得准，也一眼看得出能去掉。
private struct FilterToken: View {
    let label: String
    /// 读给 VoiceOver 的（“标签“旅行””），不写就读 label。
    var spoken: String?
    var symbol: String?
    var edit: (() -> Void)?
    let remove: () -> Void
    @Environment(\.brand) private var brand

    var body: some View {
        HStack(spacing: 0) {
            if let edit {
                Button(action: edit) { content }
                    .buttonStyle(.plain)
                    .accessibilityLabel(spoken ?? label)
                    .accessibilityHint(Text("选择日期"))
            } else {
                content
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken ?? label)
            }
            Button(action: remove) {
                Image("glyph.xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(brand)
                    .frame(width: 24, height: 24)
                    .background(.white, in: .circle)
                    .frame(width: 38, height: 38)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("去掉“\(spoken ?? label)”"))
        }
        .foregroundStyle(.white)
        .background(brand, in: .capsule)
        .padding(.trailing, 2)
    }

    private var content: some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(symbol).font(.footnote.weight(.semibold))
            }
            Text(verbatim: label)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.leading, 14)
        .padding(.trailing, 2)
        .frame(minHeight: 38)
        .contentShape(.rect)
    }
}

/// 模型理解出来、还没采纳的条件：主题色浅底（待确认态），点一下变成正式的筛选条件。
private struct IntentToken: View {
    let label: String
    var spoken: String?
    var symbol: String?
    let accept: () -> Void
    @Environment(\.brand) private var brand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: accept) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(symbol).font(.footnote.weight(.semibold))
                }
                Text(verbatim: label)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(brand)
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            .background(brand.soft(), in: .capsule)
            .overlay { Capsule().strokeBorder(brand.opacity(0.22), lineWidth: 0.5) }
            .contentShape(.capsule)
        }
        .buttonStyle(.press)
        .accessibilityLabel(spoken ?? label)
        .accessibilityHint(Text("加入筛选"))
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
    }
}

/// 时间块、地点卡片左上角的小图标：照片上是白的，底下压一层暗，亮天空上也看得清。
private struct TileGlyph: View {
    let name: String
    let size: CGFloat
    let onPhoto: Bool

    var body: some View {
        Image("glyph.\(name)")
            .font(.system(size: size, weight: .semibold))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(onPhoto ? Color.white : Color.ink)
            .shadow(color: .black.opacity(onPhoto ? 0.55 : 0), radius: 4)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                if onPhoto {
                    LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .topLeading, endPoint: .center)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
