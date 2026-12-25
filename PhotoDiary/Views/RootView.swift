import SwiftUI
import Photos

struct RootView: View {
    @Environment(DiaryStore.self) private var store
    /// 只在冷启动时出现一次；切换语言重建界面时不再出现。
    @State private var splash = !LaunchSplash.finished && !Opening.finished
    /// 首次安装、大版本变了之后的第一次启动：开屏换成开场片子；放不了再换回来。
    @State private var opening = Opening.isDueNow
    /// 开屏整屏盖着的时候底下不挂界面，印按下去那一拍才挂。
    @State private var covered = !LaunchSplash.finished && !Opening.finished
        && (Opening.isDueNow || LaunchSplash.coversAtStart)
    /// 权限页在台上：授权通过了也先留着它，等画里的太阳升完再换。
    @State private var asking = false
    /// 授权通过、进主界面的次数，配触感用。
    @State private var welcomes = 0

    private var showsMain: Bool { store.canRead && !asking }

    var body: some View {
        ZStack {
            // 开屏盖着时不挂载底层界面：日记界面第一次画要占主线程半秒，挂早了开屏那一下就卡住，
            // 等印按下去再挂，正好落在那一拍的停顿里。索引照常在后台加载。
            if !covered {
                Group {
                    if showsMain {
                        MainTabs()
                    } else {
                        PermissionView {
                            asking = false
                            welcomes += 1
                        }
                        .onAppear { asking = true }
                    }
                }
                .allowsHitTesting(!splash)
                .accessibilityHidden(splash)
                .animation(.move, value: showsMain)
            }
            if splash {
                let ready = store.hasLoaded || !store.canRead
                if opening {
                    OpeningFilm(ready: ready, onUncover: { covered = false }, onUnavailable: {
                        opening = false
                        covered = LaunchSplash.coversAtStart
                    }) {
                        splash = false
                    }
                } else {
                    LaunchSplash(ready: ready, onUncover: { covered = false }) {
                        splash = false
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: welcomes)
        // 全 App 的印用设置里选的印面（设置 → 印章），改了立刻换。
        .sealFaceFromSettings()
    }
}

extension EnvironmentValues {
    /// 宽屏（iPad、横屏大 iPhone）：用系统标签栏，列表多栏。
    @Entry var isWide = false
}

/// 三个标签页（保留各自的滚动位置）。
///
/// - iPhone：隐藏系统标签栏，底部是自己的浮动玻璃标签栏 + 主题色“+”按钮；往下滚时收起成小胶囊。
///   日记往下滚（或在顶部再点“日记”）时标签栏收起，“日记”缩成左边的小胶囊，旁边换成视图切换（照片 App 的做法），每段一个小图标加名字，放不下时只留图标。
///   长按“日记”从左边升起四种视图，长按“+”从右边升起最近没写的照片和拍照（见 QuickMenu）。
///   搜索页用自己的底栏［🔍 + 搜索框］代替标签栏：🔍 先回到搜索起点，已在起点再点换出标签栏。
/// - iPad（宽屏）：系统标签栏（顶部，可展开成侧栏），搜索是独立的搜索标签；“+”在导航栏右上角，视图切换一直在底部。
private struct MainTabs: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @SceneStorage("journalMode") private var mode: JournalMode = .list
    @Namespace private var zoom

    private var wide: Bool { sizeClass == .regular }
    /// 搜索页平时用自己的底栏（🔍 + 搜索框），点 🔍 要去别的标签时才换成标签栏。
    private var showsTabBar: Bool { !wide && router.isAtRoot && (router.tab != .search || router.searchShowsTabBar) }
    /// 搜索页的搜索框自己画渐隐；放在这里会盖在搜索框上面，看起来发灰。
    private var showsFade: Bool { (showsTabBar || showsWideModeSwitcher) && !(router.tab == .journal && mode == .map) }
    /// iPad 没有自己的底栏，视图切换一直浮在底部。
    private var showsWideModeSwitcher: Bool { wide && router.tab == .journal && router.isAtRoot }

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab(value: AppTab.journal) {
                NavigationStack(path: $router.journalPath) { JournalView(mode: $mode).routes() }
                    .toolbarVisibility(wide ? .automatic : .hidden, for: .tabBar)
            } label: {
                Label { Text(AppTab.journal.title) } icon: { Image.bridged(AppTab.journal.symbol) }
            }
            Tab(value: AppTab.review) {
                NavigationStack(path: $router.reviewPath) { ReviewView().routes() }
                    .toolbarVisibility(wide ? .automatic : .hidden, for: .tabBar)
            } label: {
                Label { Text(AppTab.review.title) } icon: { Image.bridged(AppTab.review.symbol) }
            }
            // 写明标题：系统默认的“搜索”跟系统语言，App 内切换语言时不会变。
            Tab(value: AppTab.search, role: .search) {
                NavigationStack(path: $router.searchPath) { SearchView().routes() }
                    .toolbarVisibility(wide ? .automatic : .hidden, for: .tabBar)
            } label: {
                Label { Text(AppTab.search.title) } icon: { Image.bridged(AppTab.search.symbol) }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .background(Color.canvas.ignoresSafeArea())
        .environment(\.zoomNamespace, zoom)
        .environment(\.isWide, wide)
        .overlay(alignment: .bottom) {
            if showsFade {
                BottomFade(height: router.tabBarCollapsed || wide ? 110 : 140)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if showsWideModeSwitcher {
                // 再点当前视图也回到顶部，和点标签一样。
                GlassSegmented(options: JournalMode.allCases, selection: $mode, title: \.title, glyph: \.smallSymbol,
                               onReselect: { router.scrollToTop(.journal) })
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("视图")
                    .accessibilityIdentifier("journal-modes")
                    .padding(.bottom, Metrics.Spacing.l)
                    .transition(.opacity)
            } else if showsTabBar {
                FloatingTabBar(mode: $mode, current: router.tab, collapsed: router.tabBarCollapsed)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        // 长按“日记”或“+”：盖在标签栏上面。
        .overlay { QuickMenuOverlay(mode: $mode) }
        .animation(.move, value: router.isAtRoot)
        .animation(.move, value: router.tab == .search)
        .animation(.move, value: router.searchShowsTabBar)
        .animation(.snappy, value: router.tab == .journal)
        .animation(.move, value: router.tabBarCollapsed)
        .sensoryFeedback(.warning, trigger: router.warnings)
        // 长按菜单的“在地图上看”：换到地图视图，地图自己接着居中。
        .onChange(of: router.mapFocus) { _, id in if id != nil { mode = .map } }
        .sheet(isPresented: $router.showAddFromPhotos) {
            AddFromPhotosView(day: router.addFromPhotosDay)
        }
        .sheet(item: $router.editor) { request in
            EditorSheet(request: request)
                .environment(\.zoomNamespace, zoom)
        }
    }
}

extension View {
    /// 各标签页共用的导航目的地。
    func routes() -> some View {
        modifier(Routes())
    }
}

private struct Routes: ViewModifier {
    @Environment(\.isWide) private var wide

    func body(content: Content) -> some View {
        content.navigationDestination(for: Route.self) { route in
            Group {
                switch route {
                case .entry(let id): EntryDetailView(id: id)
                case .tag(let name, let zooms): TagEntriesView(tag: name, zooms: zooms)
                case .tags: TagsView()
                case .day(let day): DayEntriesView(day: day)
                case .place(let name): PlaceEntriesView(place: name)
                }
            }
            .toolbarVisibility(wide ? .automatic : .hidden, for: .tabBar)
        }
    }
}

/// iPad 上导航栏右上角的“+”；iPhone 上在底部标签栏旁边。
struct WideAddButton: ToolbarContent {
    @Environment(Router.self) private var router
    @Environment(\.isWide) private var wide
    @Environment(\.brand) private var brand

    var body: some ToolbarContent {
        if wide {
            ToolbarItem(placement: .topBarTrailing) {
                Button("从照片写日记", glyph: "plus", color: .white) { router.showAddFromPhotos = true }
                    .buttonStyle(.glassProminent)
                    .tint(brand)
            }
        }
    }
}

/// 玻璃胶囊［日记 · 回顾 · 搜索］+ 主题色“+”。收起时只剩当前标签的小胶囊，两个玻璃体之间会融合过渡；
/// 日记收起时小胶囊只留图标，中间空出来的地方是视图切换［列表 · 日历 · 照片 · 地图］。
private struct FloatingTabBar: View {
    @Binding var mode: JournalMode
    /// 当前标签和收起状态由 RootView 传进来，不在这里读 Router：标签栏刚收起（搜索页点“搜索”）又马上换出来（点 🔍）时，
    /// SwiftUI 会把还在退场动画里的这一份直接拿回来用，它对 Router 的观察已经断了，之后切标签不再重画，
    /// 内容到了日记、标签栏还亮着“搜索”。作为参数传进来，父视图一重画它就跟着更新。
    let current: AppTab
    let collapsed: Bool
    @Environment(Router.self) private var router
    @Environment(\.brand) private var brand
    @Namespace private var selection
    @Namespace private var glass
    @Namespace private var modePill
    /// 点了几次“+”，配触感用（从别处打开“从照片添加”的，触感在那边）。
    @State private var plusTaps = 0

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Group {
                    if collapsed {
                        Button {
                            guard !router.quickMenu.swallowsTap else { return }
                            router.expandTabBar()
                        } label: {
                            compactItem(current, iconOnly: showsModes)
                        }
                        .buttonStyle(.press)
                        .quickMenuTrigger(.journal, menu: router.quickMenu, enabled: current == .journal, accessibilityName: "视图")
                        .accessibilityLabel(Text("展开标签栏，当前是\(current.title)"))
                        .largeContent(current.title, image: current.symbol)
                    } else {
                        HStack(spacing: 0) {
                            ForEach(AppTab.allCases, id: \.self) { tab in
                                item(tab)
                            }
                        }
                        .padding(Metrics.Spacing.xs)
                        .animation(.snappy, value: current)
                    }
                }
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("tabs", in: glass)
                .sensoryFeedback(.selection, trigger: current)

                // 收起时小胶囊留在左边，“+”留在右边，和系统标签栏收起后的布局一样；日记的中间是视图切换。
                if showsModes {
                    modeBar
                        .glassEffect(.regular.interactive(), in: .capsule)
                        .glassEffectID("modes", in: glass)
                } else if collapsed {
                    Spacer(minLength: 0)
                }

                Button {
                    guard !router.quickMenu.swallowsTap else { return }
                    plusTaps += 1
                    router.showAddFromPhotos = true
                } label: {
                    Image("glyph.plus")
                        .font(.system(size: collapsed ? 23 : 28, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: plusSize, height: plusSize)
                        .contentShape(.circle)
                }
                .buttonStyle(PlusPressStyle())
                // 不用 .interactive()：玻璃自己跟踪触摸，长按弹出浮层时被打断，之后会卡在按下的样子、吞掉下一次触摸。按下的反馈由 .press 给。
                .glassEffect(.regular.tint(brand), in: .circle)
                .glassEffectID("plus", in: glass)
                // 长按：最近没写的照片、拍照。
                .quickMenuTrigger(.add, menu: router.quickMenu, accessibilityName: "最近照片")
                .accessibilityLabel("从照片写日记")
                .largeContent(String(localized: "从照片写日记", bundle: .app, locale: .app), image: "glyph.plus")
                .sensoryFeedback(.impact(weight: .light), trigger: plusTaps)
            }
        }
        .padding(.horizontal, Metrics.page)
        .padding(.bottom, 6)
        // 和系统标签栏一样：字号固定在一定范围，更大的字号长按看大字。
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private var showsModes: Bool { collapsed && current == .journal }

    /// 视图切换：和小胶囊一样高；再点当前视图回到顶部（标签栏随之展开）。
    /// 图标加名字放得下就都放；手机上名字小一号，再放不下（窄屏、大字号、名字长的语言）只留图标。
    private var modeBar: some View {
        ViewThatFits(in: .horizontal) {
            modeRow(titleFont: .subheadline)
            modeRow(titleFont: .footnote)
            modeRow(titleFont: nil)
        }
        .frame(maxWidth: .infinity)
        .padding(Metrics.Spacing.xs)
        .animation(.snappy, value: mode)
        .sensoryFeedback(.selection, trigger: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("视图")
        .accessibilityIdentifier("journal-modes")
    }

    private func modeRow(titleFont: Font?) -> some View {
        FittedRow {
            ForEach(JournalMode.allCases) { option in
                let selected = option == mode
                Button {
                    if selected { router.scrollToTop(.journal) } else { mode = option }
                } label: {
                    SegmentLabel(title: option.title, glyph: option.smallSymbol, titleFont: titleFont, selected: selected)
                        .foregroundStyle(selected ? Color.ink : Color.inkSecondary)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46 - Metrics.Spacing.xs * 2)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Color.primary.opacity(0.065))
                                    .overlay { Capsule().strokeBorder(Color.rim, lineWidth: 0.5) }
                                    .matchedGeometryEffect(id: titleFont, in: modePill)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.press)
                .accessibilityLabel(Text(option.title))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .largeContent(option.title, image: option.symbol)
            }
        }
    }

    /// 展开时 62（比 60 高的玻璃胶囊略大一点，照片 App 的比例），中心在同一条水平线上；收起时和小胶囊一样高（46）。
    private var plusSize: CGFloat { collapsed ? 46 : Metrics.primaryAction }

    private func item(_ tab: AppTab) -> some View {
        let selected = current == tab
        return Button {
            // 内容立即切换，只有选中的滑块做动画；点当前标签回到根页面或顶部。
            guard !router.quickMenu.swallowsTap else { return }
            router.select(tab)
        } label: {
            VStack(spacing: 2) {
                Image(tab.symbol)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(selected ? brand : Color.ink, Color.glyphTone, Color.sun)
                    .font(.system(size: 22, weight: .medium))
                    .frame(height: 26)
                    .symbolEffect(.bounce.down.byLayer, value: selected)
                Text(tab.title)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(selected ? brand : Color.ink)
            .frame(maxWidth: .infinity)
            // 内胶囊 52 + 上下各 4 的边距 = 外胶囊 60，和照片 App 的标签栏一样大。
            .frame(height: Metrics.control)
            .background {
                if selected {
                    Capsule()
                        .fill(Color.primary.opacity(0.065))
                        .overlay {
                            Capsule().strokeBorder(Color.rim, lineWidth: 0.5)
                        }
                        .matchedGeometryEffect(id: "selection", in: selection)
                }
            }
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .largeContent(tab.title, image: tab.symbol)
        // 长按“日记”直接换视图（快捷方式；主入口在标签栏上方）。从别的标签长按时，选完也切回日记。
        .quickMenuTrigger(.journal, menu: router.quickMenu, enabled: tab == .journal, accessibilityName: "视图")
    }

    /// 收起时的小胶囊：当前标签的图标 + 名字；旁边有视图切换时只留图标。
    private func compactItem(_ tab: AppTab, iconOnly: Bool) -> some View {
        HStack(spacing: 6) {
            Image(tab.symbol)
                .font(.system(size: 17, weight: .medium))
            if !iconOnly {
                Text(tab.title)
                    .font(.subheadline.weight(.semibold))
            }
        }
        .foregroundStyle(brand)
        .padding(.horizontal, iconOnly ? 0 : Metrics.Spacing.l)
        .frame(minWidth: 46, minHeight: 46)
        .contentShape(.capsule)
    }
}

/// “+”按下时除了整个缩一点，横画也先收短，松手弹回来，像落笔。
private struct PlusPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && !reduceMotion
        configuration.label
            .scaleEffect(x: pressed ? 0.86 : 1)
            .animation(configuration.isPressed ? nil : .drawer, value: configuration.isPressed)
            .scaleEffect(pressed ? 0.97 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.75 : 1)
            .animation(configuration.isPressed ? nil : .snappy, value: configuration.isPressed)
    }
}

/// 一行排开，各取所需：每项先拿到自己文字的宽度，剩下的平分；放不下才一起按比例缩。
/// 平分的话，“Calendar”“カレンダー”这样长的名字会被单独缩小，挤在选中的胶囊里。
private struct FittedRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let total = ideal.reduce(0) { $0 + $1.width }
        let width = proposal.width.map { $0.isFinite ? $0 : total } ?? total
        return CGSize(width: width, height: ideal.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let total = ideal.reduce(0, +)
        guard !subviews.isEmpty, total > 0 else { return }
        let spare = (bounds.width - total) / CGFloat(subviews.count)
        var x = bounds.minX
        for (subview, natural) in zip(subviews, ideal) {
            let width = spare >= 0 ? natural + spare : natural * bounds.width / total
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}
