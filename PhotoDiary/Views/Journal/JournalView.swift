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

/// 日记：同一份日记的四种视图。顶上没有条：内容从状态栏底下穿过去，只有右上角一枚纸钮浮着；颜色交给照片。
/// 视图切换在底部：标签栏收起时“日记”小胶囊旁边就是它（往下滚，或在顶部再点“日记”）；长按“日记”标签也能切。
struct JournalView: View {
    @Binding var mode: JournalMode
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 列表的可见大小（版面按宽度排，开篇照片按高度定上限）。
    @State private var viewport: CGSize = .zero
    /// 列表顶上再往下拉 = 写今天。
    @State private var pull = PullToWrite()
    /// 照片视图里面值和题字跟着字号长多少。
    @ScaledMetric(relativeTo: .footnote) private var type: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.displayScale) private var scale
    /// 照片视图滚动时浮出的月份。
    @State private var mediaMonth = MediaMonth()
    @Environment(\.isWide) private var wide
    @Environment(\.statusBarInset) private var statusBar
    @Environment(\.assistiveTechnology) private var assistive

    var body: some View {
        Group {
            switch mode {
            case .list, .calendar: scroll
            // 还没有日记时，照片视图和列表一样显示空状态。
            case .media: if store.diaries.isEmpty { scroll } else { mediaScroll }
            case .map: JournalMap(title: title) { moreMenu }
            }
        }
        .id(mode)
        .transition(.opacity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: mode)
        .onChange(of: mode) {
            router.resetScroll(.journal)
        }

        .task { CoastView.warm() }
        .navigationTitle("日记")
        // 日历的刊头上写着“日记”；别的视图没有大标题，留一个给 VoiceOver。
        .openTop(spoken: mode == .calendar ? nil : title, veil: mode != .map)
        // 有导航栏在，系统会给地图垫一条模糊的亮底：手机上地图视图不要导航栏，那两枚纸件由地图自己放在同一个位置。
        .toolbarVisibility(mode == .map && !wide ? .hidden : .automatic, for: .navigationBar)
        .toolbar {
            WideAddButton()
            PaperToolbarItem(placement: .topBarTrailing) { moreMenu }
        }
    }

    private var title: String { String(localized: "日记", bundle: .app, locale: .app) }

    // MARK: 列表、日历

    /// 再点“日记”标签时滚回到这个元素：对齐到第一个元素，导航栏下面的边距由系统算。
    /// 监听挂在滚动视图上，不挂在列表行里（滚远后行会被回收，收不到通知）。
    private static let topID = "journal-top"

    /// 第一行内容和右上角的纸钮并排：不是版铭、刊头的（进度、提示、空状态）要让到纸钮下面。
    static let buttonRow: CGFloat = 48
    /// 右上角的纸钮连左边的空，从版纸的右边纸量起占多宽。
    static let buttonWidth: CGFloat = 48

    private var scroll: some View {
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if mode == .calendar {
                    TitleBlock(subtitle: subtitle, wrote: store.writtenThisMonth > 0)
                        .id(Self.topID)
                    // 星期写在每个月自己的版上，不吸顶：吸着的话顶上又是一条。
                    CalendarContent()
                } else {
                    // 列表没有刊头：回顶锚点是一条看不见的线，第一行就是月份。
                    Color.clear.frame(height: 0).id(Self.topID)
                    ListContent(viewport: viewport, clearance: statusBar > 0 ? Self.buttonRow : 0)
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
        .reachesTop()
        .onChange(of: router.scrollToTopRequests[.journal]) {
            withAnimation(.move) { proxy.scrollTo(Self.topID, anchor: .top) }
        }
        }
    }

    private var pullsToWrite: Bool {
        PullToWrite.isAvailable(mode: mode, wide: wide, reduceMotion: reduceMotion, assistive: assistive.isRunning)
    }

    // MARK: 照片：一个月一版邮票

    private var mediaScroll: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: AlbumLayout.top).id(Self.topID)
                if album.width > 0 { AlbumContent(layout: album) }
            }
            .padding(.bottom, Metrics.bottomBarInset)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .collapsesTabBarOnScroll()
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { viewport = $0 }
        .onScrollPhaseChange { _, phase in mediaMonth.phaseChanged(to: phase) }
        // 状态栏下沿滚到了哪一张。换月、要让开题字时才报一次，不随每一帧重算。
        .onScrollGeometryChange(for: Int?.self) { [album, counts = store.months.map(\.entries.count)] geo in
            album.pillMonth(at: geo.contentOffset.y + geo.contentInsets.top - AlbumLayout.top, above: geo.contentInsets.top, counts: counts)
        } action: { _, index in
            mediaMonth.look(at: index.flatMap { store.months.indices.contains($0) ? store.months[$0].entries.first?.day : nil })
        }
        .onDisappear { mediaMonth.reset() }
        // 和右上角的纸钮在同一行，靠左。
        .overlay(alignment: .topLeading) {
            MediaMonthPill(state: mediaMonth)
                .padding(.top, AlbumLayout.pillTop)
                .padding(.leading, Metrics.page)
        }
        .onChange(of: router.scrollToTopRequests[.journal]) {
            withAnimation(.move) { proxy.scrollTo(Self.topID, anchor: .top) }
        }
        .reachesTop()
        }
    }

    private var album: AlbumLayout { AlbumLayout(width: viewport.width, wide: wide, large: typeSize.isAccessibilitySize, type: type, scale: scale) }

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

    /// 右上角只剩设置一件事，不再包一层菜单。标签在搜索页里。
    private var moreMenu: some View {
        Button("设置", glyph: "settings") { router.showSettings = true }
    }
}

/// 刊头：一行小字（小日 + 副标题）压在大标题上，下面一条细线。日历用。
/// 本月写过，小日是朱红的；没写过是一个空心圈。
private struct TitleBlock: View {
    let subtitle: String
    let wrote: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Group {
                    if wrote {
                        Circle().fill(Color.sun)
                    } else {
                        Circle().strokeBorder(Color.ink.opacity(0.3), lineWidth: 1)
                    }
                }
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
                Text(subtitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.meta)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: subtitle)
            }
            Text("日记")
                .font(.diary(34, bold: true, relativeTo: .largeTitle))
                .accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(Color.ink)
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
