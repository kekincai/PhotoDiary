import SealKit
import SwiftUI
import Photos
#if canImport(JournalingSuggestions) && JOURNALING_SUGGESTIONS
@preconcurrency import JournalingSuggestions
#endif

/// 回顾：参照照片 App 的精选集。那年今日、本周写作、一年回顾、还没写的照片、手记建议、标签。
struct ReviewView: View {
    @Environment(Router.self) private var router
    @Environment(DiaryStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    /// 横着的 iPad：顶上排成两栏，和日记列表的两栏同一个界限。辅助功能大字号时还是一栏。
    private var spread: Bool { width >= SpreadLayout.spreadWidth && !typeSize.isAccessibilitySize }
    /// iPad 那么宽（竖着也算；分屏窄到手机那么宽不算）：一栏还是两栏，纸件都比手机上大一档。
    private var roomy: Bool { width >= 700 && !typeSize.isAccessibilitySize }
    /// 竖着的 iPad 上有那年今日：明信片排在那幅画的右边，不另占一行。
    private var besideScene: Bool { roomy && !spread && !store.onThisDay.isEmpty }
    /// 横着的 iPad 上有那年今日：明信片和“还没写的照片”排成一行，一左一右。
    private var besideBlanks: Bool { spread && !store.onThisDay.isEmpty }
    /// 空白明信片、荷札、年票放大多少：屏幕大了，手机上的大小显得小。
    private static let growth: CGFloat = 1.25
    /// 一栏时七联票放大到正好铺满一行，和手机上一样两头顶到页边。
    private var weekGrowth: CGFloat { roomy ? min(max((width - Metrics.page * 2) / WeekTicketsLayout.widest, 1), 1.6) : 1 }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(spacing: 12) {
                    PageTitle(title: String(localized: "回顾", bundle: .app, locale: .app))
                    // 一栏时画不跟着屏幕放大：竖着的 iPad 上居中一块（铺满的话占大半屏高）。
                    if spread { ReviewSpread() } else if besideScene { MemorySpread(width: width) } else { SceneCard() }
                }
                .id("review-top")
                // 照片库读完一遍才下结论：第一次读取还没读到时不说没有。
                if store.hasSynced, store.diaries.isEmpty {
                    EmptyStamp(glyph: "review", title: "写下第一篇，这里就有东西可看了")
                }
                if !besideScene, !besideBlanks { OnThisDaySection() }
                if !spread {
                    WeekSection().environment(\.paperGrowth, weekGrowth)
                    YearsSection().environment(\.paperGrowth, roomy ? Self.growth : 1)
                }
                Group {
                    if besideBlanks { MemoryRow() } else { UnwrittenSection() }
                }
                .environment(\.paperGrowth, roomy ? Self.growth : 1)
                SuggestionsSection()
                if spread, !store.tagCounts.isEmpty {
                    // 横着的 iPad：挂荷札的杆和挂暖帘的竹竿排在一条线上，一左一右，和顶上的两栏对着。
                    HStack(alignment: .rod, spacing: 0) {
                        TagsSection().frame(maxWidth: .infinity).environment(\.paperGrowth, Self.growth)
                        SettingsSlip().frame(maxWidth: .infinity)
                    }
                } else {
                    TagsSection().environment(\.paperGrowth, roomy ? Self.growth : 1)
                    SettingsSlip()
                }
            }
            .padding(.top, 8)
            .padding(.bottom, Metrics.bottomBarInset)
        }
        .collapsesTabBarOnScroll()
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        // 再点“回顾”标签时滚回顶部。
        .onChange(of: router.scrollToTopRequests[.review]) {
            withAnimation(.move) { proxy.scrollTo("review-top", anchor: .top) }
        }
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("回顾")
        // 一年回顾的显影着色器先编好，点开第一张时不卡。
        .task { await ShaderWarmup.developing() }
    }
}

private extension Metrics {
    /// 节标题到内容，和搜索页一样。
    static let reviewTitleGap: CGFloat = 14
}

private extension VerticalAlignment {
    /// 挂东西的那根杆的中线：横屏上标签的横杆和设置的竹竿对在这条线上。
    private enum Rod: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
    }
    static let rod = VerticalAlignment(Rod.self)
}

// MARK: 横着的 iPad：那幅画在左栏，“这周”和“一年回顾”叠在右栏，加起来和画一样高

private struct ReviewSpread: View {
    @State private var scene: CGFloat = 0
    @State private var week: CGFloat = 0
    /// 右栏里能排多宽。
    @State private var column: CGFloat = 0

    var body: some View {
        // 两栏一样宽，都不写死宽度：屏幕转回竖着时跟着收窄。右栏里各节自己留边，所以它往两边各多出一个页边距。
        HStack(alignment: .top, spacing: Metrics.page) {
            SceneCard(fills: true)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { scene = $0 }
            VStack(alignment: .leading, spacing: 32) {
                // 七联票放大到正好排满这一栏，到一倍三为止。
                WeekSection()
                    .environment(\.paperGrowth, column > 0 ? min(max(column / WeekTicketsLayout.widest, 1), 1.3) : 1)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { week = $0 }
                // 画有多高，年票就长到多高：两栏的下沿是同一条。
                YearsSection(height: scene > 0 && week > 0 ? scene - week - 32 : nil)
            }
            .padding(.horizontal, -Metrics.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { column = $0 }
        }
        .padding(.horizontal, Metrics.page)
    }
}

// MARK: 竖着的 iPad：那幅画在左，那年今日的明信片在右，两边一样高

private struct MemorySpread: View {
    /// 这一页多宽。
    let width: CGFloat
    /// 右栏除了照片那一块还有多高（节标题、白边、写字的地方、翻页的点）：和宽度无关，量出来。
    @State private var extra: CGFloat?

    var body: some View {
        let room = width - Metrics.page * 3, scene = 1 - StampScene.liveTop
        // 画的高 = 明信片那一栏的高：(room − 卡宽) × 画的高宽比 = 卡宽 × 照片的高宽比 + extra。
        let card = extra.map { min(max(((room * scene - $0) / (scene + MemoryCardLayout.pictureAspect)).rounded(), 300), room / 2) } ?? (room * 0.43).rounded()
        HStack(alignment: .top, spacing: Metrics.page) {
            SceneCard(fills: true)
            OnThisDaySection(column: card)
                .frame(width: card)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height - $0.size.width * MemoryCardLayout.pictureAspect }) { new in
                    // 照片的高取整，差一点点不重排，免得两个宽度之间来回跳。
                    if abs(new - (extra ?? -100)) > 1.5 { extra = new }
                }
        }
        .padding(.horizontal, Metrics.page)
    }
}

// MARK: 横着的 iPad：那年今日的明信片在左，还没写的照片在右排成两行，两边一样高

private struct MemoryRow: View {
    /// 左栏除了照片那一块还有多高，右栏一共多高：量出来。
    @State private var extra: CGFloat?
    @State private var blanks: CGFloat = 0

    var body: some View {
        // 明信片的宽由右边那两行的高定；右边没有照片（只有一句话）时用手机上的大小。
        let card = extra.flatMap { blanks > 300 ? min(max(((blanks - $0) / MemoryCardLayout.pictureAspect).rounded(), 320), 620) : nil } ?? 390
        HStack(alignment: .top, spacing: Metrics.page) {
            OnThisDaySection(column: card)
                .frame(width: card)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height - $0.size.width * MemoryCardLayout.pictureAspect }) { new in
                    if abs(new - (extra ?? -100)) > 1.5 { extra = new }
                }
            UnwrittenSection(column: true)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { blanks = $0 }
        }
        .padding(.leading, Metrics.page)
    }
}

// MARK: 那年今日：从那一年寄来的明信片；多张时横向翻页，露出下一张的边缘

private struct OnThisDaySection: View {
    /// 排在一栏里（iPad，画或者空白明信片的旁边），这一栏多宽：一张占满这一栏，不留页边、不露下一张，翻页时不滑到栏外面去。
    /// 宽度直接给，不让明信片去问滚动区域多宽：那样高度比宽度晚一拍，旁边按高度对齐的版面会来回跳个不停。
    var column: CGFloat?
    @Environment(DiaryStore.self) private var store
    @State private var page: String?

    var body: some View {
        let memories = store.onThisDay
        let index = memories.firstIndex { $0.id == page } ?? 0
        // 没有往年的今天：整节不出现，回顾直接从本周开始。
        if !memories.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.reviewTitleGap) {
                SectionTitle(title: String(localized: "那年今日", bundle: .app, locale: .app))
                    .padding(.horizontal, column != nil ? Metrics.text - Metrics.page : Metrics.text)
                ScrollView(.horizontal) {
                    // 一栏里不用懒加载的那种：它的高是按头一次排版的宽度记下的，栏宽一变（两边对齐要排两遍）就多出一截空白。最多几张，不用懒。
                    if let column {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(memories) { OnThisDayPage(entry: $0).frame(width: column).id($0.id) }
                        }
                        .scrollTargetLayout()
                    } else {
                        LazyHStack(alignment: .top, spacing: 12) { pages(memories) }.scrollTargetLayout()
                    }
                }
                // 一栏里要裁：翻过去的那张不能盖到左边的画上。四周让出 8 pt 给投影。
                .contentMargins(.horizontal, column != nil ? 8 : Metrics.page, for: .scrollContent)
                .contentMargins(.vertical, column != nil ? 8 : 0, for: .scrollContent)
                .padding(column != nil ? -8 : 0)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $page)
                .scrollIndicators(.hidden)
                // 明信片的投影不被滚动区域裁掉。
                .scrollClipDisabled(column == nil || memories.count < 2)
                .scrollDisabled(memories.count < 2)
                // 按第几张比，不按 id：第一次排好版时 page 从空变成第一张，不算翻页。
                .sensoryFeedback(.selection, trigger: index)

                if memories.count > 1 {
                    PageDots(count: memories.count, index: index)
                }
            }
        }
    }

    private func pages(_ memories: [DiaryEntry]) -> some View {
        ForEach(memories) { entry in
            OnThisDayPage(entry: entry)
                // width 已经扣掉了两边的边距：只有一张时占满，多张时右边露出下一张 24 pt 的边。
                .containerRelativeFrame(.horizontal) { width, _ in
                    min(memories.count > 1 ? width - 20 : width, 520)
                }
                .id(entry.id)
        }
    }
}

/// 从那一年寄来的一张明信片（`MemoryCard`），右下角单独一个“追加感想”。
/// 点明信片进详情，点按钮直接追加，两个操作互不包含。
private struct OnThisDayPage: View {
    let entry: DiaryEntry
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoomNamespace) private var namespace
    @Environment(\.brand) private var brand
    /// 戳底下那块照片亮不亮。
    @State private var bright = false

    var body: some View {
        NavigationLink(value: Route.entry(entry.id)) {
            MemoryCard(entry: entry, meta: meta, bright: bright) { photo }
                .zoomSource(entry.id, in: namespace, cornerRadius: MemoryCardLayout.corner)
        }
        .buttonStyle(.card)
        .accessibilityElement(children: .ignore)
        // 先说是几年前的今天，再读这篇：和看到的顺序一样。
        .accessibilityLabel(Spoken.sentences([DiaryDates.onThisDay(entry.day), entry.spokenSummary]))
        .accessibilityAddTraits(.isButton)
        .entryContextMenu(entry)
        .overlay(alignment: .bottomTrailing) { appendButton.padding(12) }
        .task(id: entry.id) {
            // 戳在照片里占哪一块和宽度几乎无关，按 350 宽算。
            let spot = MemoryCardLayout(width: 350).markOnPicture
            for await image in AssetImages.shared.images(for: entry.id, pixelSize: CGSize(width: 96, height: 96), contentMode: .aspectFill) {
                bright = Postmark.isBright(image, in: spot)
            }
        }
    }

    /// 视差：翻页时照片比框走得慢一点，像隔着一扇窗。
    private var photo: some View {
        AssetImage(id: entry.id, allowNetwork: true)
            .scaleEffect(reduceMotion ? 1 : 1.15)
            .scrollTransition(.interactive, axis: .horizontal) { [reduceMotion] content, phase in
                content.offset(x: reduceMotion ? 0 : phase.value * -40)
            }
            // 右上角是邮票，视频、实况的角标让到左上。
            .overlay(alignment: .topLeading) { MediaBadge(kind: entry.mediaKind).padding(Metrics.Spacing.m) }
    }

    /// 3 年前的今天 · 京都
    private var meta: String {
        [DiaryDates.onThisDay(entry.day), entry.placeName].compactMap { $0 }.joined(separator: " · ")
    }

    private var appendButton: some View {
        Button {
            router.editor = EditorRequest(assetID: entry.id, mode: .append, zoomSource: EditorRequest.appendButton(entry.id))
        } label: {
            Image("glyph.append")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(brand)
        }
        .buttonStyle(.paperDisc)
        .zoomSource(EditorRequest.appendButton(entry.id), in: namespace, cornerRadius: 22)
        .accessibilityLabel("追加感想")
        .largeContent(String(localized: "追加感想", bundle: .app, locale: .app), image: "glyph.append")
    }
}

// MARK: 本周写作：一条七联的票，按说明里的写作日期，写过的那天盖日期印

private struct WeekSection: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Intelligence.self) private var intelligence

    var body: some View {
        let today = DayStamp.today
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: headline)
                .contentTransition(.numericText())
                .padding(.horizontal, Metrics.text)
                // 票的上面已经留了今天那联抬起的一截。
                .padding(.bottom, Metrics.reviewTitleGap - 12 - WeekTicketsLayout.lift)
            WeekTickets(week: store.weekWriting, today: today) { dayLabel($0, isToday: $0.day == today) }
                .padding(.horizontal, Metrics.page)
            if intelligence.isEnabled, !store.weekEntries.isEmpty {
                WeeklyReviewText(entries: store.weekEntries)
                    .padding(.horizontal, Metrics.page)
            }
        }
    }

    private func dayLabel(_ item: DiaryStore.WeekDay, isToday: Bool) -> String {
        let date = DiaryDates.short(item.day)
        let label = item.wrote ? String(localized: "\(date)，写了日记", bundle: .app, locale: .app) : date
        return isToday ? String(localized: "今天，\(label)", bundle: .app, locale: .app) : label
    }

    private var headline: String {
        let n = store.writtenThisWeek
        return n == 0 ? String(localized: "这周还没写", bundle: .app, locale: .app) : String(localized: "这周写了 \(n) 篇", bundle: .app, locale: .app)
    }
}

/// 本周回顾：模型按这周的日记写两三句，日记字体，像日记本身；逐字流出来。
/// 每次打开重新生成，只在内存里按“这周 + 这些日记”缓存，不写进照片。
private struct WeeklyReviewText: View {
    let entries: [DiaryEntry]
    @Environment(DiaryStore.self) private var store
    @Environment(Intelligence.self) private var intelligence
    @State private var text = ""

    private var key: Int {
        var hasher = Hasher()
        hasher.combine(DayStamp.today.year)
        hasher.combine(Calendar.diary.component(.weekOfYear, from: .now))
        for e in entries { hasher.combine(e.id); hasher.combine(e.caption) }
        return hasher.finalize()
    }

    var body: some View {
        ReviewNote(text: text)
        .opacity(text.isEmpty ? 0 : 1)
        .animation(.move, value: text.isEmpty)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("本周回顾"))
        .accessibilityValue(text)
        .task(id: key) {
            if let cached = intelligence.reviewCache, cached.key == key {
                text = cached.text
                return
            }
            text = ""
            let input = WeeklyReviewInput(entries: entries, week: Set(store.weekWriting.map(\.day)), language: Intelligence.languageName)
            do {
                for try await partial in intelligence.engine.weeklyReview(input) {
                    guard !Task.isCancelled else { return }
                    text = partial
                }
                if !text.isEmpty { intelligence.reviewCache = (key, text) }
            } catch {
                text = ""
            }
        }
    }
}

// MARK: 一年回顾：每个能回顾的年份一枚票（往年都有；今年到 12 月、或刚写满一年时才有）

private struct YearsSection: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.zoomNamespace) private var namespace
    @Environment(\.colorScheme) private var scheme
    @State private var open: YearInReview?
    @State private var title: CGFloat = 0
    @Environment(\.paperGrowth) private var growth
    /// 横着的 iPad 上排在右栏：整节这么高，票跟着长大；滑出栏的票不盖到左边那幅画上。
    var height: CGFloat? = nil

    /// 票的宽：平时是 166；给了高度就按高度算，不比平时小，也不大过一倍半。
    private var stamp: CGFloat {
        guard let height, title > 0 else { return (YearStampLayout().width * growth).rounded() }
        let k = (height - title - Metrics.reviewTitleGap) / YearStampLayout().size.height
        return (YearStampLayout().width * min(max(k, 1), 1.5)).rounded(.down)
    }

    var body: some View {
        let reviews = store.yearReviews()
        if !reviews.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.reviewTitleGap) {
                SectionTitle(title: String(localized: "一年回顾", bundle: .app, locale: .app))
                    .padding(.horizontal, Metrics.text)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { title = $0 }
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(reviews) { review in
                            tile(review)
                        }
                    }
                }
                .contentMargins(.horizontal, Metrics.page, for: .scrollContent)
                .scrollIndicators(.hidden)
                // 票的投影不被滚动区域裁掉；在栏里只放开上下，左右照栏的边裁。
                .scrollClipDisabled()
                .mask { Rectangle().padding(.vertical, height == nil ? -40 : -24).padding(.horizontal, height == nil ? -4000 : 0) }
            }
            .fullScreenCover(item: $open) { review in
                YearReviewView(review: review)
                    .environment(\.stampScheme, scheme)
                    .zoomDestination(Self.zoomID(review), in: namespace)
            }
        }
    }

    /// 从这一枚票放大成全屏。
    private static func zoomID(_ review: YearInReview) -> String { "year:\(review.year)" }

    private func tile(_ review: YearInReview) -> some View {
        Button { open = review } label: {
            YearStamp(review: review, width: stamp) { id, size in AssetImage(id: id, pointSize: size) }
                .environment(\.stampScheme, scheme)
                .zoomSource(Self.zoomID(review), in: namespace, cornerRadius: 0)
                .cardShadow(dark: scheme == .dark)
        }
        .buttonStyle(.card)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(String(review.year))，\(review.count) 篇", bundle: .app, locale: .app))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("year-\(review.year)")
    }
}

// MARK: 还没写的照片：一排还没寄出的明信片，点一张直接打开编辑器

private struct UnwrittenSection: View {
    /// 排在一栏里（横着的 iPad，那年今日的右边）：两行，左边到栏为止，右边一直滑到屏幕外。
    var column = false
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @State private var photos: [(id: String, date: Date?)] = []
    /// 读过一遍，照片库里有照片，但最近的都写过了。
    @State private var allWritten = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { router.showAddFromPhotos = true } label: {
                SectionTitle(title: String(localized: "还没写的照片", bundle: .app, locale: .app))
            }
            .buttonStyle(SectionLinkStyle())
            .padding(.leading, column ? Metrics.text - Metrics.page : Metrics.text)
            .padding(.trailing, Metrics.text)
            if !photos.isEmpty {
                ScrollView(.horizontal) {
                    if column {
                        // 两行：一列两张，从上到下、从左到右。最多十二张，不用懒加载。
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(Array(stride(from: 0, to: photos.count, by: 2)), id: \.self) { i in
                                VStack(spacing: 12) {
                                    tile(photos[i])
                                    if i + 1 < photos.count { tile(photos[i + 1]) }
                                }
                            }
                        }
                    } else {
                        LazyHStack(spacing: 12) {
                            ForEach(photos, id: \.id) { photo in
                                tile(photo)
                            }
                        }
                    }
                }
                // 一栏里左边要裁：滑过去的不能盖到左边的明信片上。让出 8 pt 给投影。
                .contentMargins(.leading, column ? 8 : Metrics.page, for: .scrollContent)
                .contentMargins(.trailing, Metrics.page, for: .scrollContent)
                .contentMargins(.vertical, column ? 8 : 0, for: .scrollContent)
                .padding(.leading, column ? -8 : 0)
                .padding(.vertical, column ? -8 : 0)
                .scrollIndicators(.hidden)
                // 明信片的投影不被滚动区域裁掉。
                .scrollClipDisabled(!column)
                .padding(.top, Metrics.reviewTitleGap)
            } else if allWritten {
                EmptyStamp(glyph: "checkmark", title: "最近的照片都写过了", stamped: true)
            }
        }
        .task(id: store.diaries.count) {
            let recent = await Task.detached { AssetImages.recentAssets(limit: 60) }.value
            photos = Array(recent.filter { store.entry($0.id) == nil }.prefix(12))
            allWritten = !recent.isEmpty && photos.isEmpty
        }
    }

    private func tile(_ photo: (id: String, date: Date?)) -> some View {
        let label = photo.date.map(dateLabel)
        return Button {
            router.editor = EditorRequest(assetID: photo.id, mode: .new)
        } label: {
            BlankCard(date: label) { AssetImage(id: photo.id, pointSize: $0) }
        }
        .buttonStyle(.card)
        .accessibilityLabel(label.map { Text("给\($0)的照片写日记") } ?? Text("给这张照片写日记"))
    }

    private func dateLabel(_ date: Date) -> String {
        let day = DayStamp(date)
        return day == .today ? String(localized: "今天", bundle: .app, locale: .app) : DiaryDates.short(day)
    }
}

// MARK: 手记建议：系统整理的最近时刻（地点、照片、听过的歌），挑一个就打开那张照片的编辑器

/// 系统只开放挑选面板，App 读不到建议列表，所以这里是一个打开面板的入口。
/// 需要付费开发者账号的权限，没开 JOURNALING_SUGGESTIONS 时整组不编译（见 project.yml）；模拟器的 SDK 也没有这个框架。
private struct SuggestionsSection: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @State private var picking = false
    @State private var noPhoto = false

    var body: some View {
        #if canImport(JournalingSuggestions) && JOURNALING_SUGGESTIONS
        Button { picking = true } label: {
            SuggestionSlip()
        }
        .buttonStyle(.card)
        .padding(.horizontal, Metrics.page)
        .journalingSuggestionsPicker(isPresented: $picking) { suggestion in
            await open(suggestion)
        }
        .noteDialog("这段时间没有照片", isPresented: $noPhoto, actions: [.stay("好")])
        #endif
    }

    #if canImport(JournalingSuggestions) && JOURNALING_SUGGESTIONS
    /// 找回建议里那张照片（或那段时间的第一张），歌曲、播客预先写进正文。
    private func open(_ suggestion: JournalingSuggestion) async {
        let photos = await suggestion.content(forType: JournalingSuggestion.Photo.self)
        let livePhotos = await suggestion.content(forType: JournalingSuggestion.LivePhoto.self)
        let dates = photos.compactMap(\.date) + livePhotos.compactMap(\.date)
        let interval = suggestion.date
        let id = await Task.detached { AssetImages.asset(takenAt: dates, orIn: interval) }.value
        guard let id else { noPhoto = true; return }

        let songs = await suggestion.content(forType: JournalingSuggestion.Song.self)
            .map { [$0.song, $0.artist].compactMap { $0 }.joined(separator: " – ") }
        let podcasts = await suggestion.content(forType: JournalingSuggestion.Podcast.self)
            .map { [$0.episode, $0.show].compactMap { $0 }.joined(separator: " – ") }
        let lines = (songs + podcasts).filter { !$0.isEmpty }.map { "♪ \($0)" }
        router.editor = EditorRequest(assetID: id, mode: store.writeMode(for: id),
                                      seed: lines.isEmpty ? nil : lines.joined(separator: "\n") + "\n")
    }
    #endif
}

// MARK: 标签：一根横杆上挂着的荷札，写得越多垂得越低（前 6 个）

private struct TagsSection: View {
    @Environment(DiaryStore.self) private var store

    var body: some View {
        let tags = store.tagCounts
        // 没有标签时整组不显示。
        if !tags.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.reviewTitleGap) {
                NavigationLink(value: Route.tags) {
                    SectionTitle(title: String(localized: "标签", bundle: .app, locale: .app))
                }
                .buttonStyle(SectionLinkStyle())
                .padding(.horizontal, Metrics.text)
                TagRail(tags: Array(tags.prefix(6)))
                    .alignmentGuide(.rod) { $0[.top] + TagRailLayout.rodY }
            }
        }
    }
}

/// 回顾页最底下的设置入口：一道暖帘。设置页是邮局的窗口，这里就是它的门口——
/// 竹竿上挂着三幅藏青的布，中间一幅染着白色的丸纹，里面是设置的图标；按下去布往两边荡开一点。帘子下面写“设置”和里面有什么。
private struct SettingsSlip: View {
    @Environment(Router.self) private var router

    var body: some View {
        Button { router.showSettings = true } label: { NorenFace() }
            .buttonStyle(.card)
            .frame(maxWidth: 520)
            .padding(.horizontal, Metrics.page + 6)
            .padding(.top, 14)
            .frame(maxWidth: .infinity)
            .alignmentGuide(.rod) { $0[.top] + 14 + NorenFace.rodY }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
    }
}

private struct NorenFace: View {
    @Environment(\.cardPressed) private var pressed
    @Environment(\.colorScheme) private var scheme

    private static let height: CGFloat = 104
    /// 竹竿的中线离帘子顶上多远。
    static let rodY: CGFloat = 9

    var body: some View {
        let dark = scheme == .dark
        VStack(spacing: 12) {
            ZStack {
                Canvas { context, size in
                    let w = size.width, rodY = Self.rodY, top: CGFloat = 15, bottom = size.height - 8
                    let navy = dark ? Color(red: 0.17, green: 0.29, blue: 0.47) : Color(red: 0.10, green: 0.19, blue: 0.33)
                    let fold = navy.mix(with: .white, by: dark ? 0.10 : 0.13), deep = navy.mix(with: .black, by: 0.28)
                    let inset: CGFloat = 14, cloth = w - inset * 2, panel = cloth / 3, slit = top + (bottom - top) * 0.34, sway: CGFloat = pressed ? 5 : 0

                    // 帘子后面的门洞：一片暗下去的影，布荡开时露出来。
                    context.fill(Path(CGRect(x: inset + 2, y: top + 4, width: cloth - 4, height: bottom - top - 10)), with: .color(.black.opacity(dark ? 0.45 : 0.16)))
                    // 布在纸上的影。
                    context.fill(Path(CGRect(x: inset, y: bottom - 2, width: cloth, height: 9)),
                                 with: .linearGradient(Gradient(colors: [.black.opacity(dark ? 0.4 : 0.16), .clear]), startPoint: CGPoint(x: 0, y: bottom - 2), endPoint: CGPoint(x: 0, y: bottom + 7)))

                    // 三幅布：上面一截连着，下面各自垂着；左右两幅按下时往外荡。
                    for i in 0..<3 {
                        let x0 = inset + panel * CGFloat(i), x1 = x0 + panel, push = CGFloat(i - 1) * sway
                        var p = Path()
                        p.move(to: CGPoint(x: x0, y: top)); p.addLine(to: CGPoint(x: x1, y: top)); p.addLine(to: CGPoint(x: x1, y: slit))
                        // 下摆不是直的：布垂着有一点弧。
                        p.addQuadCurve(to: CGPoint(x: x1 - 1.2 + push, y: bottom - 1), control: CGPoint(x: x1 - 0.4 + push * 0.4, y: (slit + bottom) / 2))
                        p.addQuadCurve(to: CGPoint(x: x0 + 1.2 + push, y: bottom - 1), control: CGPoint(x: (x0 + x1) / 2 + push, y: bottom + 2.5))
                        p.addQuadCurve(to: CGPoint(x: x0, y: slit), control: CGPoint(x: x0 + 0.4 + push * 0.4, y: (slit + bottom) / 2))
                        p.closeSubpath()
                        // 每幅布中间鼓、两边暗：一道竖的褶。
                        context.fill(p, with: .linearGradient(Gradient(stops: [.init(color: deep, location: 0), .init(color: navy, location: 0.18), .init(color: fold, location: 0.5), .init(color: navy, location: 0.82), .init(color: deep, location: 1)]),
                                                              startPoint: CGPoint(x: x0, y: 0), endPoint: CGPoint(x: x1, y: 0)))
                        var inside = context
                        inside.clip(to: p)
                        // 染出来的两道白：下摆上面一粗一细。
                        let band = bottom - 19
                        inside.fill(Path(CGRect(x: x0 - 6, y: band, width: panel + 12, height: 3.2)), with: .color(.white.opacity(0.92)))
                        inside.fill(Path(CGRect(x: x0 - 6, y: band + 6, width: panel + 12, height: 1.1)), with: .color(.white.opacity(0.8)))
                        // 上沿和下摆的缝线。
                        let stitch = StrokeStyle(lineWidth: 0.7, dash: [2.4, 2])
                        inside.stroke(Path { $0.move(to: CGPoint(x: x0, y: top + 5)); $0.addLine(to: CGPoint(x: x1, y: top + 5)) }, with: .color(.white.opacity(0.4)), style: stitch)
                        inside.stroke(Path { $0.move(to: CGPoint(x: x0 - 4, y: bottom - 5)); $0.addLine(to: CGPoint(x: x1 + 4, y: bottom - 5)) }, with: .color(.white.opacity(0.35)), style: stitch)
                        // 布面一点上深下浅的褪色。
                        inside.fill(Path(CGRect(x: x0, y: top, width: panel, height: bottom - top)),
                                    with: .linearGradient(Gradient(colors: [.black.opacity(0.18), .clear, .white.opacity(0.05)]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)))
                        // 挂在竿上的布耳：每幅两个。
                        for t in [0.24, 0.76] {
                            let cx = x0 + panel * t
                            context.fill(Path(roundedRect: CGRect(x: cx - 6, y: rodY - 6, width: 12, height: top - rodY + 8), cornerRadius: 1.5), with: .color(navy))
                            context.stroke(Path { $0.move(to: CGPoint(x: cx - 6, y: top + 1)); $0.addLine(to: CGPoint(x: cx + 6, y: top + 1)) }, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 0.6, dash: [1.6, 1.4]))
                        }
                    }

                    // 竹竿：从布耳里穿过去，两头露出来，有竹节和一线高光。
                    let bamboo = Color(red: 0.78, green: 0.66, blue: 0.44), node = Color(red: 0.52, green: 0.40, blue: 0.22)
                    let rod = CGRect(x: 0, y: rodY - 3.2, width: w, height: 6.4)
                    var behind = context
                    // 只画露在布耳外面的那几段：竿在布耳里面。
                    var gaps = Path(rod)
                    for i in 0..<3 { for t in [0.24, 0.76] { gaps = gaps.subtracting(Path(CGRect(x: inset + panel * (CGFloat(i) + t) - 6, y: 0, width: 12, height: 20))) } }
                    behind.clip(to: gaps)
                    behind.fill(Path(roundedRect: rod, cornerRadius: 3.2), with: .linearGradient(Gradient(colors: [bamboo.mix(with: .white, by: 0.35), bamboo, node]), startPoint: CGPoint(x: 0, y: rod.minY), endPoint: CGPoint(x: 0, y: rod.maxY)))
                    for x in [w * 0.06, w * 0.37, w * 0.66, w * 0.95] {
                        behind.fill(Path(CGRect(x: x, y: rod.minY, width: 1.2, height: rod.height)), with: .color(node))
                    }
                    for x in [1.0, w - 3.4] { context.fill(Path(roundedRect: CGRect(x: x, y: rod.minY - 0.6, width: 2.4, height: rod.height + 1.2), cornerRadius: 1), with: .color(node)) }
                }
                // 丸纹：染在中间那幅上的白圈，里面是设置的图标。
                ZStack {
                    Circle().strokeBorder(.white.opacity(0.95), lineWidth: 2.2).frame(width: 46, height: 46)
                    Circle().strokeBorder(.white.opacity(0.7), lineWidth: 0.7).frame(width: 38, height: 38)
                    Image("glyph.settings").symbolRenderingMode(.monochrome).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                }
                .offset(y: -6)
            }
            .frame(height: Self.height)
            VStack(spacing: 3) {
                // 汉字和假名拉开一点字距，像布上染的字；拉丁字母不拉。
                Text("设置").font(.headline).tracking(Locale.app.language.languageCode?.identifier == "en" ? 0.5 : 6).foregroundStyle(Color.ink).padding(.leading, Locale.app.language.languageCode?.identifier == "en" ? 0 : 6)
                Text("外观、提醒、语言、导出").font(.footnote).foregroundStyle(Color.meta).multilineTextAlignment(.center)
            }
        }
        .contentShape(Rectangle())
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: pressed)
    }
}
