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

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                SceneCard()
                    .id("review-top")
                // 照片库读完一遍才下结论：第一次读取还没读到时不说没有。
                if store.hasSynced, store.diaries.isEmpty {
                    EmptyStamp(glyph: "review", title: "写下第一篇，这里就有东西可看了")
                }
                OnThisDaySection()
                WeekSection()
                YearsSection()
                UnwrittenSection()
                SuggestionsSection()
                TagsSection()
            }
            .padding(.top, 8)
            .padding(.bottom, Metrics.bottomBarInset)
        }
        .collapsesTabBarOnScroll()
        // 再点“回顾”标签时滚回顶部（大标题重新展开）。
        .onChange(of: router.scrollToTopRequests[.review]) {
            withAnimation(.move) { proxy.scrollTo("review-top", anchor: .top) }
        }
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("回顾")
        .toolbarTitleDisplayMode(.large)
        .toolbar { WideAddButton() }
        // 一年回顾的显影着色器先编好，点开第一张时不卡。
        .task { await ShaderWarmup.developing() }
    }
}

// MARK: 那年今日：一次读一张照片下的旧句；多张时横向翻页，露出下一张的边缘

private struct OnThisDaySection: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: String?

    var body: some View {
        let memories = store.onThisDay
        let index = memories.firstIndex { $0.id == page } ?? 0
        // 没有往年的今天：整节不出现，回顾直接从本周开始。
        if !memories.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: String(localized: "那年今日", bundle: .app, locale: .app))
                    .padding(.horizontal, Metrics.text)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(memories) { entry in
                            OnThisDayPage(entry: entry)
                                // width 已经扣掉了两边的边距：只有一张时占满，多张时右边露出下一张 24 pt 的边。
                                .containerRelativeFrame(.horizontal) { width, _ in
                                    min(memories.count > 1 ? width - 20 : width, 520)
                                }
                                .id(entry.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                // 照片和下面的字跟标题同一条左边（不是卡片，不用再往外 4 pt）。
                .contentMargins(.horizontal, Metrics.text, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $page)
                .scrollIndicators(.hidden)
                .scrollDisabled(memories.count < 2)
                // 按第几张比，不按 id：第一次排好版时 page 从空变成第一张，不算翻页。
                .sensoryFeedback(.selection, trigger: index)

                if memories.count > 1 {
                    PageDots(count: memories.count, index: index)
                }
            }
        }
    }
}

/// 一张往年的照片：照片在上，时间和原文在下（和首页开篇同一套摘录），右边单独一个“追加感想”。
/// 点照片和文字进详情，点“+”直接追加，两个操作互不包含。
private struct OnThisDayPage: View {
    let entry: DiaryEntry
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoomNamespace) private var namespace
    @Environment(\.brand) private var brand

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink(value: Route.entry(entry.id)) {
                VStack(alignment: .leading, spacing: 14) {
                    photo
                    ExcerptText(entry: entry, meta: meta)
                        .padding(.trailing, 52)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .ignore)
            // 先说是几年前的今天，再读这篇：和看到的顺序一样。
            .accessibilityLabel(Spoken.sentences([DiaryDates.onThisDay(entry.day), entry.spokenSummary]))
            .accessibilityAddTraits(.isButton)
        }
        .overlay(alignment: .bottomTrailing) { appendButton }
    }

    /// 视差：翻页时照片比框走得慢一点，像隔着一扇窗。
    private var photo: some View {
        Color.tile
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                AssetImage(id: entry.id, allowNetwork: true)
                    .scaleEffect(reduceMotion ? 1 : 1.15)
                    .scrollTransition(.interactive, axis: .horizontal) { [reduceMotion] content, phase in
                        content.offset(x: reduceMotion ? 0 : phase.value * -40)
                    }
            }
            .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5).allowsHitTesting(false) }
            .overlay(alignment: .topTrailing) { MediaBadge(kind: entry.mediaKind).padding(Metrics.Spacing.m) }
            .clipped()
            .zoomSource(entry.id, in: namespace, cornerRadius: 0)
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
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(brand)
                .frame(width: 44, height: 44)
                .background(brand.soft(), in: .circle)
        }
        .buttonStyle(.press)
        .zoomSource(EditorRequest.appendButton(entry.id), in: namespace, cornerRadius: 22)
        .accessibilityLabel("追加感想")
        .largeContent(String(localized: "追加感想", bundle: .app, locale: .app), image: "glyph.append")
    }
}

private struct PageDots: View {
    let count: Int
    let index: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == index ? Color.ink.opacity(0.65) : Color.ink.opacity(0.18))
                    .frame(width: i == index ? 16 : 6, height: 6)
            }
        }
        .animation(.snappy, value: index)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("第 \(index + 1) 篇，共 \(count) 篇")
    }
}

// MARK: 本周写作：按说明里的写作日期，写过的日子数字换成日期印

private struct WeekSection: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Intelligence.self) private var intelligence
    @Environment(\.brand) private var brand
    /// 日期圆（和写了那天的日期印）跟着字号一起变大。
    @ScaledMetric(relativeTo: .callout) private var circle: CGFloat = 34
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let week = store.weekWriting
        let today = DayStamp.today
        let names = DiaryDates.weekdaySymbols
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: headline)
                .contentTransition(.numericText())
                .padding(.horizontal, Metrics.text)
            HStack(spacing: 0) {
                ForEach(Array(week.enumerated()), id: \.offset) { i, item in
                    let isToday = item.day == today
                    VStack(spacing: 6) {
                        // 今天的记号在星期上：ink 半粗，写没写都这样。
                        Text(names[i])
                            .font(.caption.weight(isToday ? .semibold : .regular))
                            .foregroundStyle(isToday ? Color.ink : Color.meta)
                        Group {
                            if item.wrote {
                                // 写了的那天落定了：数字本身做成一枚日期印。
                                DateSeal("\(item.day.day)", width: circle,
                                         style: SealInk.Style(tone: colorScheme == .dark ? .dark : .light))
                            } else {
                                Text("\(item.day.day)")
                                    .font(.callout.weight(isToday ? .semibold : .regular).monospacedDigit()).fontDesign(.rounded)
                                    .foregroundStyle(isToday ? .white : (item.day > today ? Color(.tertiaryLabel) : Color.ink))
                                    .frame(width: circle, height: circle)
                                    .background(isToday ? brand : .clear, in: .circle)
                            }
                        }
                        .frame(width: circle, height: circle)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(dayLabel(item, isToday: isToday))
                }
            }
            // 一行七天，字号封顶在辅助功能第一档，再大就挤不下了。
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, 8)
            .padding(.vertical, 16)
            .galleryCard(cornerRadius: Metrics.Radius.hero)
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
    @Environment(\.brand) private var brand
    @State private var text = ""

    private var key: Int {
        var hasher = Hasher()
        hasher.combine(DayStamp.today.year)
        hasher.combine(Calendar.diary.component(.weekOfYear, from: .now))
        for e in entries { hasher.combine(e.id); hasher.combine(e.caption) }
        return hasher.finalize()
    }

    var body: some View {
        // 像书里的引文：左边一道主题色细竖线。
        HStack(alignment: .top, spacing: 12) {
            Capsule()
                .fill(brand.opacity(0.45))
                .frame(width: 2)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 10) {
                IntelligenceMark()
                    .padding(.top, 3)
                Text(text)
                    .font(.diary(17, relativeTo: .body))
                    .lineSpacing(7)
                    .foregroundStyle(Color.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.interpolate)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .galleryCard(cornerRadius: Metrics.Radius.card)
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

// MARK: 一年回顾：每个能回顾的年份一张封面（往年都有；今年到 12 月、或刚写满一年时才有）

private struct YearsSection: View {
    @Environment(DiaryStore.self) private var store
    @State private var open: YearInReview?

    var body: some View {
        let reviews = store.yearReviews()
        if !reviews.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: String(localized: "一年回顾", bundle: .app, locale: .app))
                    .padding(.horizontal, Metrics.text)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(reviews) { review in
                            tile(review)
                        }
                    }
                }
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .scrollIndicators(.hidden)
                // 书的投影不被滚动区域裁掉。
                .scrollClipDisabled()
            }
            .fullScreenCover(item: $open) { review in
                YearReviewView(review: review)
            }
        }
    }

    private func tile(_ review: YearInReview) -> some View {
        Button { open = review } label: {
            AssetImage(id: review.cover, pointSize: CGSize(width: 166, height: 220))
                .frame(width: 166, height: 220)
                .overlay(alignment: .bottom) { PhotoScrim(edge: .bottom, strength: 0.6).frame(height: 120) }
                // 精装书的书脊：左边一道压痕。
                .overlay(alignment: .leading) {
                    LinearGradient(stops: [
                        .init(color: .white.opacity(0.24), location: 0),
                        .init(color: .black.opacity(0.18), location: 6.0 / 14.0),
                        .init(color: .white.opacity(0.10), location: 8.0 / 14.0),
                        .init(color: .clear, location: 1.0),
                    ], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 14)
                    .allowsHitTesting(false)
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: String(review.year))
                            .font(.diary(28, bold: true, relativeTo: .title))
                        Text("\(review.count) 篇")
                            .font(.footnote.weight(.semibold))
                            .opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                }
                .clipShape(.rect(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
                .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(String(review.year))，\(review.count) 篇", bundle: .app, locale: .app))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("year-\(review.year)")
    }
}

// MARK: 还没写的照片：横排，点“写”直接打开编辑器

private struct UnwrittenSection: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @State private var photos: [(id: String, date: Date?)] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { router.showAddFromPhotos = true } label: {
                SectionTitle(title: String(localized: "还没写的照片", bundle: .app, locale: .app), chevron: true)
            }
            .buttonStyle(.press)
            .padding(.horizontal, Metrics.text)
            if !photos.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 8) {
                        ForEach(photos, id: \.id) { photo in
                            tile(photo)
                        }
                    }
                }
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .scrollIndicators(.hidden)
                .frame(height: 152)
                // 照片的投影不被滚动区域裁掉。
                .scrollClipDisabled()
                .padding(.top, 12)
            }
        }
        .task(id: store.diaries.count) {
            let recent = await Task.detached { AssetImages.recentAssets(limit: 60) }.value
            photos = Array(recent.filter { store.entry($0.id) == nil }.prefix(12))
        }
    }

    private func tile(_ photo: (id: String, date: Date?)) -> some View {
        let label = photo.date.map(dateLabel)
        return Button {
            router.editor = EditorRequest(assetID: photo.id, mode: .new)
        } label: {
            AssetImage(id: photo.id, pointSize: CGSize(width: 152, height: 152))
                .frame(width: 152, height: 152)
                // 左上角压一层暗，日期在亮照片上也看得清。
                .overlay {
                    if label != nil {
                        LinearGradient(colors: [.black.opacity(0.36), .clear], startPoint: .topLeading, endPoint: .center)
                            .allowsHitTesting(false)
                    }
                }
                .editorialPhotoFrame(cornerRadius: Metrics.Radius.card, shadow: true)
                .overlay(alignment: .topLeading) {
                    if let label {
                        Text(label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.5), radius: 6)
                            .padding(.leading, 10)
                            .padding(.top, 8)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    Text("写")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .glassEffect(.regular, in: .capsule)
                        .environment(\.colorScheme, .dark)
                        .padding(8)
                }
        }
        .buttonStyle(.press)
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
            HStack(spacing: 14) {
                Image("glyph.suggestion")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(
                        LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: .rect(cornerRadius: Metrics.Radius.tile, style: .continuous)
                    )
                Text("手记建议")
                    .font(.headline)
                    .foregroundStyle(Color.ink)
                Spacer()
                Image("glyph.chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(.tertiaryLabel))
            }
            .padding(14)
            .galleryCard(cornerRadius: Metrics.Radius.hero)
            .contentShape(.rect(cornerRadius: Metrics.Radius.hero))
        }
        .buttonStyle(.press)
        .padding(.horizontal, Metrics.page)
        .journalingSuggestionsPicker(isPresented: $picking) { suggestion in
            await open(suggestion)
        }
        .alert("这段时间没有照片", isPresented: $noPhoto) {
            Button("好") {}
        }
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
        router.editor = EditorRequest(assetID: id, mode: store.entry(id) == nil ? .new : .append,
                                      seed: lines.isEmpty ? nil : lines.joined(separator: "\n") + "\n")
    }
    #endif
}

// MARK: 标签：两列封面（前 4 个）

private struct TagsSection: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.isWide) private var wide
    private var columns: [GridItem] {
        wide ? [GridItem(.adaptive(minimum: 200), spacing: 16)] : Array(repeating: GridItem(.flexible(), spacing: 16), count: 2)
    }

    var body: some View {
        let tags = store.tagCounts
        // 没有标签时整组不显示。
        if !tags.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink(value: Route.tags) {
                    SectionTitle(title: String(localized: "标签", bundle: .app, locale: .app), chevron: true)
                }
                .buttonStyle(.press)
                .padding(.horizontal, Metrics.text)
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(tags.prefix(4), id: \.name) { tag in
                        NavigationLink(value: Route.tag(tag.name)) {
                            TagCover(name: tag.name, detail: String(localized: "\(tag.count) 篇", bundle: .app, locale: .app))
                        }
                        .buttonStyle(.press)
                    }
                }
                .padding(.horizontal, Metrics.page)
            }
        }
    }
}
