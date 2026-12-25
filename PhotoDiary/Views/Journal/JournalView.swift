import SwiftUI
import Photos
import PhotosUI

enum JournalMode: String, CaseIterable, Identifiable {
    case list, calendar, media, map
    var id: String { rawValue }
    var title: String {
        switch self {
        case .list: String(localized: "列表", bundle: .app, locale: .app)
        case .calendar: String(localized: "日历", bundle: .app, locale: .app)
        case .media: String(localized: "照片", bundle: .app, locale: .app)
        case .map: String(localized: "地图", bundle: .app, locale: .app)
        }
    }

    /// 长按“日记”标签弹出的浮层里每一项的图标。
    var symbol: String {
        switch self {
        case .list: "glyph.list"
        case .calendar: "glyph.calendar"
        case .media: "glyph.photos"
        case .map: "glyph.map"
        }
    }

    /// 底部视图切换里 15 pt 的图标：列表和照片在这个大小换成线条更少的那一版。
    var smallSymbol: String {
        switch self {
        case .list, .media: symbol + ".small"
        case .calendar, .map: symbol
        }
    }
}

extension EnvironmentValues {
    @Entry var zoomNamespace: Namespace.ID? = nil
}

/// 日记：同一份日记的四种视图。白底，大标题随内容滚走；颜色交给照片。
/// 视图切换在底部：标签栏收起时“日记”小胶囊旁边就是它（往下滚，或在顶部再点“日记”）；长按“日记”标签也能切。
struct JournalView: View {
    @Binding var mode: JournalMode
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pastTitle = false
    /// 列表的可见大小（版面按宽度排，开篇照片按高度定上限）。
    @State private var viewport: CGSize = .zero
    /// 日历刊头的高度，和星期行是不是已经吸顶（刊头整个滚出去了）。
    @State private var mastheadHeight: CGFloat = 0
    @State private var weekdaysPinned = false
    /// 列表顶上再往下拉 = 写今天。
    @State private var pull = PullToWrite()
    /// 照片视图滚动时浮出的月份。
    @State private var mediaMonth = MediaMonth()
    @Environment(\.isWide) private var wide
    @Environment(\.assistiveTechnology) private var assistive

    var body: some View {
        Group {
            switch mode {
            case .list, .calendar: scroll
            // 还没有日记时，照片视图和列表一样显示空状态。
            case .media: if store.diaries.isEmpty { scroll } else { mediaScroll }
            case .map: MapContent()
            }
        }
        .id(mode)
        .transition(.opacity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: mode)
        .onChange(of: mode) {
            pastTitle = false
            weekdaysPinned = false
            router.resetScroll(.journal)
        }

        .navigationTitle("日记")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(mode == .media && !pastTitle && !store.diaries.isEmpty ? .dark : nil, for: .navigationBar)
        // 照片视图的照片一直铺到屏幕顶上，大标题滚走了才有纸。
        .paperBar(line: mode != .calendar, paper: mode != .media || pastTitle || store.diaries.isEmpty, fixed: mode == .map)
        .toolbar {
            ToolbarItem(placement: .principal) {
                // 列表用系统的行内标题，一直在；日历、照片的大标题滚走后才出现。
                Text("日记")
                    .font(.headline)
                    // 自己画的标题不跟 UINavigationBar 的 titleTextAttributes 走，墨色要自己给。
                    .foregroundStyle(Color.ink)
                    .opacity(showsInlineTitle ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: pastTitle)
                    .accessibilityHidden(!showsInlineTitle)
            }
            WideAddButton()
            PaperToolbarItem(placement: .topBarTrailing) { moreMenu }
        }
    }

    // MARK: 列表、日历

    /// 再点“日记”标签时滚回到这个元素：对齐到第一个元素，导航栏下面的边距由系统算。
    /// 监听挂在滚动视图上，不挂在列表行里（滚远后行会被回收，收不到通知）。
    private static let topID = "journal-top"

    private var showsInlineTitle: Bool { mode == .list || mode == .map || pastTitle }

    private var scroll: some View {
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                if mode == .calendar {
                    TitleBlock(subtitle: subtitle, wrote: store.writtenThisMonth > 0)
                        .id(Self.topID)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { mastheadHeight = $0 }
                    Section {
                        CalendarContent()
                    } header: {
                        WeekdayHeader()
                            .padding(.top, 16)
                            // 吸顶以后，星期行上面（它自己的上边距、导航栏、状态栏）也是纸色：
                            // 不然从星期行底下滚过去的日期和照片会在导航栏里又糊着露出来。
                            .background {
                                Color.canvas
                                    .padding(.top, -400)
                                    .opacity(weekdaysPinned ? 1 : 0)
                                    .animation(.easeOut(duration: 0.12), value: weekdaysPinned)
                            }
                    }
                } else {
                    // 列表没有刊头：回顶锚点是一条看不见的线，标题在导航栏里。
                    Color.clear.frame(height: 0).id(Self.topID)
                    ListContent(viewport: viewport)
                }
            }
            .padding(.bottom, Metrics.bottomBarInset)
            .overlay(alignment: .top) { if pullsToWrite { PullPen(pull: pull) } }
        }
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            max(0, -(geo.contentOffset.y + geo.contentInsets.top))
        } action: { _, distance in
            pull.pulled(distance)
        }
        .onScrollPhaseChange { old, new, context in
            let offset = context.geometry.contentOffset.y + context.geometry.contentInsets.top
            if pull.phaseChanged(from: old, to: new, offset: offset), pullsToWrite { router.showAddFromPhotos = true }
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .collapsesTabBarOnScroll()
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { viewport = $0 }
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > 46
        } action: { _, past in
            pastTitle = past
        }
        .onScrollGeometryChange(for: Bool.self) { geo in
            mode == .calendar && mastheadHeight > 0 && geo.contentOffset.y + geo.contentInsets.top >= mastheadHeight
        } action: { _, pinned in
            weekdaysPinned = pinned
        }
        .onChange(of: router.scrollToTopRequests[.journal]) {
            withAnimation(.move) { proxy.scrollTo(Self.topID, anchor: .top) }
        }
        }
    }

    private var pullsToWrite: Bool {
        PullToWrite.isAvailable(mode: mode, wide: wide, reduceMotion: reduceMotion, assistive: assistive.isRunning)
    }

    // MARK: 照片网格：铺到屏幕顶部，标题压在照片上

    private var mediaScroll: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
            ScrollView {
                MediaGridContent()
                    .id(Self.topID)
                    .overlay(alignment: .top) {
                        ZStack(alignment: .top) {
                            PhotoScrim(edge: .top)
                                .frame(height: max(190, viewport.safeAreaInsets.top + 92))
                            TitleBlock(subtitle: subtitle, onPhoto: true)
                                .padding(.top, viewport.safeAreaInsets.top)
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(.bottom, Metrics.bottomBarInset)
            }
            .scrollIndicators(.hidden)
            .collapsesTabBarOnScroll()
            .onScrollPhaseChange { _, phase in mediaMonth.phaseChanged(to: phase) }
            // 月份看胶囊旁边那一行（导航栏下面）。换行才报一次，不随每一帧重算。
            .onScrollGeometryChange(for: Int?.self) { geo in
                MediaGridRows.firstIndex(at: geo.contentOffset.y + viewport.safeAreaInsets.top + 25,
                                         width: geo.containerSize.width, wide: wide, count: store.diaries.count)
            } action: { _, index in
                if let index, store.diaries.indices.contains(index) { mediaMonth.look(at: store.diaries[index].day) }
            }
            .overlay(alignment: .topTrailing) {
                MediaMonthPill(state: mediaMonth)
                    .padding(.top, viewport.safeAreaInsets.top + 8)
                    .padding(.trailing, Metrics.page)
            }
            .ignoresSafeArea(edges: .top)
            .onChange(of: router.scrollToTopRequests[.journal]) {
                withAnimation(.move) { proxy.scrollTo(Self.topID, anchor: .top) }
            }
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y > 120
            } action: { _, past in
                pastTitle = past
            }
            }
        }
    }

    // MARK: 头部

    private var subtitle: String {
        if case .scanning(let done, let total) = store.syncState, total > 0 {
            let percent = Int(Double(done) / Double(total) * 100)
            return String(localized: "正在读取照片说明 \(percent)%", bundle: .app, locale: .app)
        }
        // 按写作日期数；下面的月份标题按照片日期数，所以这里不写月份名，免得两个“10月”数字对不上。
        let n = store.writtenThisMonth
        return n == 0 ? String(localized: "本月还没写", bundle: .app, locale: .app) : String(localized: "本月写了 \(n) 篇", bundle: .app, locale: .app)
    }

    private var moreMenu: some View {
        PaperMenuButton {
            [.action("标签", glyph: "tag") { router.push(.tags) },
             .divider,
             .action("设置", glyph: "settings") { router.showSettings = true }]
        } label: {
            GlyphIcon("更多选项", "more")
        }
    }
}

/// 刊头：一行小字（小日 + 副标题）压在大标题上，下面一条细线；照片网格里是白字压在照片上。
/// 本月写过，小日是朱红的；没写过是一个空心圈。
private struct TitleBlock: View {
    let subtitle: String
    var onPhoto = false
    var wrote = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Group {
                    if onPhoto {
                        Circle().fill(Color.white.opacity(0.85)).frame(width: 5, height: 5)
                    } else if wrote {
                        Circle().fill(Color.sun).frame(width: 6, height: 6)
                    } else {
                        Circle().strokeBorder(Color.ink.opacity(0.3), lineWidth: 1).frame(width: 6, height: 6)
                    }
                }
                .accessibilityHidden(true)
                Text(subtitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(onPhoto ? Color.white.opacity(0.9) : Color.meta)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: subtitle)
            }
            Text("日记")
                .font(.diary(34, bold: true, relativeTo: .largeTitle))
                .accessibilityAddTraits(.isHeader)
            if !onPhoto {
                Rectangle()
                    .fill(Color.hairline)
                    .frame(height: 0.5)
                    .padding(.top, 12)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(onPhoto ? Color.white : Color.ink)
        .shadow(color: .black.opacity(onPhoto ? 0.25 : 0), radius: 8, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.text)
        .padding(.top, 2)
    }
}

/// 只给了“有限访问”时：提示可以扩大范围。
struct LimitedAccessBanner: View {
    @Environment(DiaryStore.self) private var store

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image("glyph.album")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.ink)
                .accessibilityHidden(true)
            Text("只显示了你允许访问的照片")
                .font(.footnote)
                .foregroundStyle(Color.meta)
            Spacer(minLength: 0)
            Button("选择更多") { LimitedLibrary.present(store: store) }
                .buttonStyle(.paperText)
                .font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, Metrics.page)
        .padding(.vertical, 12)
        .galleryCard(cornerRadius: Metrics.Radius.card)
    }
}
