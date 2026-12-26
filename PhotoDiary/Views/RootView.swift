import SwiftUI
import Photos

struct RootView: View {
    @Environment(DiaryStore.self) private var store
    /// 只在冷启动时出现一次；切换语言重建界面时不再出现。
    @State private var splash = !LaunchSplash.finished && !Opening.finished
    /// 首次安装、版本号变了之后的第一次启动：开屏换成开场片子；放不了再换回来。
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
    }
}

extension EnvironmentValues {
    /// 宽屏（iPad、横屏大 iPhone）：列表多栏；底栏还是那一条，收窄了居中。
    @Entry var isWide = false
}

/// 三个标签页（保留各自的滚动位置）。
///
/// 隐藏系统标签栏，底部是自己的浮动玻璃标签栏 + 主题色“+”按钮；往下滚时收起成小胶囊。
///   日记往下滚（或在顶部再点“日记”）时标签栏收起，“日记”缩成左边的小胶囊，旁边换成视图切换（照片 App 的做法），每段一个小图标加名字，放不下时只留图标。
///   长按“日记”从左边升起四种视图，长按“+”从右边升起最近没写的照片和拍照（见 QuickMenu）。
///   搜索框在页面顶上，拿着键盘时标签栏让开。
/// iPad（宽屏）也是这一条，不用系统的侧栏和顶部标签栏：收窄了居中；地方够，日记页上视图切换一直并排摆着，不用等收起。
private struct MainTabs: View {
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    @SceneStorage(JournalMode.storageKey) private var mode: JournalMode = .list
    @Namespace private var zoom
    /// 状态栏多高：日记页的内容从它下沿排起，不给导航栏留空。
    @State private var statusBar: CGFloat = 0

    private var wide: Bool { sizeClass == .regular }

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab(value: AppTab.journal) {
                NavigationStack(path: $router.journalPath) { JournalView(mode: $mode).routes() }
                    .toolbarVisibility(.hidden, for: .tabBar)
            } label: {
                Label { Text(AppTab.journal.title) } icon: { Image.bridged(AppTab.journal.symbol) }
            }
            Tab(value: AppTab.review) {
                NavigationStack(path: $router.reviewPath) { ReviewView().openTop().toolbarVisibility(.hidden, for: .navigationBar).routes() }
                    .toolbarVisibility(.hidden, for: .tabBar)
            } label: {
                Label { Text(AppTab.review.title) } icon: { Image.bridged(AppTab.review.symbol) }
            }
            // 普通的标签，不用 role: .search：搜索框在页面自己顶上，系统不要再在底部变出一个。
            Tab(value: AppTab.search) {
                NavigationStack(path: $router.searchPath) { SearchView().openTop().toolbarVisibility(.hidden, for: .navigationBar).routes() }
                    .toolbarVisibility(.hidden, for: .tabBar)
            } label: {
                Label { Text(AppTab.search.title) } icon: { Image.bridged(AppTab.search.symbol) }
            }
        }
        .background(Color.canvas.ignoresSafeArea())
        .environment(\.zoomNamespace, zoom)
        .environment(\.isWide, wide)
        .environment(\.statusBarInset, statusBar)
        .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { statusBar = $0 }
        // 标签栏收起没收起，只有底下这两层自己读：在这里读的话，每收起、展开一次，三个标签页连同系统那条藏着的标签栏都跟着重算一遍，
        // 正赶上手指在滑，那一帧就掉了。
        .overlay(alignment: .bottom) { BottomFadeLayer(mode: mode) }
        .overlay(alignment: .bottom) { TabBarLayer(mode: $mode, wide: wide) }
        // 长按“日记”或“+”：盖在标签栏上面。
        .overlay { QuickMenuOverlay(mode: $mode) }
        .animation(.move, value: router.isAtRoot)
        .animation(.move, value: router.isTypingSearch)
        .animation(.snappy, value: router.tab == .journal)
        .sensoryFeedback(.warning, trigger: router.warnings)
        // 长按菜单的“在地图上看”：换到地图视图，地图自己接着居中。
        .onChange(of: router.mapFocus) { _, id in if id != nil { mode = .map } }
        .sheet(isPresented: $router.showAddFromPhotos) {
            AddFromPhotosView(day: router.addFromPhotosDay)
                .environment(\.isWide, wide)
        }
        .editor($router.editor, fullScreen: wide, zoom: zoom)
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
            .paperBackButton(open: true)
            .toolbarVisibility(.hidden, for: .tabBar)
        }
    }
}

extension Router {
    /// 底部的标签栏在不在：只在各标签的根页面上，搜索框拿着键盘时让开。
    fileprivate var showsTabBar: Bool { isAtRoot && !(tab == .search && isTypingSearch) }
}

/// 标签栏底下那一层渐隐。一直挂着，在不在由里面定。
private struct BottomFadeLayer: View {
    let mode: JournalMode
    @Environment(Router.self) private var router

    var body: some View {
        Group {
            if router.showsTabBar, !(router.tab == .journal && mode == .map) {
                BottomFade(height: router.tabBarCollapsed ? 110 : 140)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.opacity)
            }
        }
        .animation(.move, value: router.tabBarCollapsed)
    }
}

/// 标签栏那一层。一直挂着，标签栏在不在由里面定：当前标签和收起状态从这里传给 `FloatingTabBar`（它自己不读，见那边的说明）。
private struct TabBarLayer: View {
    @Binding var mode: JournalMode
    let wide: Bool
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if router.showsTabBar {
                FloatingTabBar(mode: $mode, current: router.tab, collapsed: router.tabBarCollapsed, wide: wide)
                    // 键盘升起时不跟着往上走，直接让开。
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.move, value: router.tabBarCollapsed)
    }
}

/// 玻璃胶囊［日记 · 回顾 · 搜索］+ 主题色“+”。收起时只剩当前标签的小胶囊，两个玻璃体之间会融合过渡；
/// 日记收起时小胶囊只留图标，中间空出来的地方是视图切换［列表 · 日历 · 照片 · 地图］。
private struct FloatingTabBar: View {
    @Binding var mode: JournalMode
    /// 当前标签和收起状态由 `TabBarLayer` 传进来，不在这里读 Router：标签栏刚收起（例如搜索框拿到键盘）又马上换出来时，
    /// SwiftUI 会把还在退场动画里的这一份直接拿回来用，它对 Router 的观察已经断了，之后切标签不再重画，
    /// 内容到了日记、标签栏还亮着“搜索”。作为参数传进来，父视图一重画它就跟着更新。
    let current: AppTab
    let collapsed: Bool
    /// 宽屏：整条收窄了居中，日记页上视图切换一直并排摆着。
    let wide: Bool
    @Environment(Router.self) private var router
    @Environment(\.brand) private var brand
    @Namespace private var selection
    @Namespace private var glass
    /// 点了几次“+”，配触感用（从别处打开“从照片添加”的，触感在那边）。
    @State private var plusTaps = 0

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            // 宽屏上两段都大，离远一点，玻璃不融成一块。
            HStack(spacing: gap) {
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
                    ModeBar(mode: $mode, wide: wide)
                        // 高度定在这一排外面：收起、展开时只有这一个数在变，里面四项不用重建也不用重量。
                        .frame(height: modeHeight)
                        .frame(maxWidth: wide ? Self.wideModes : .infinity)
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
        .frame(maxWidth: wideWidth ?? .infinity)
        .padding(.horizontal, Metrics.page)
        .padding(.bottom, 6)
        // 和系统标签栏一样：字号固定在一定范围，更大的字号长按看大字。
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private var showsModes: Bool { current == .journal && (collapsed || wide) }

    /// 宽屏上视图切换那一段多宽、三个标签那一段多宽。
    private static let wideModes: CGFloat = 340
    private static let wideTabs: CGFloat = 300
    /// 宽屏上整条多宽：收起时小胶囊、视图切换、“+”；展开时三个标签（日记页再加视图切换）和“+”。
    private var wideWidth: CGFloat? {
        guard wide else { return nil }
        if collapsed { return 46 + gap + Self.wideModes + gap + 46 }
        return Self.wideTabs + (showsModes ? Self.wideModes + gap : 0) + gap + plusSize
    }
    private var gap: CGFloat { wide && !collapsed ? 16 : 10 }
    /// 视图切换那一段多高：收起时和小胶囊一样（46），宽屏上展开时和三个标签那一段一样（60）。
    private var modeHeight: CGFloat { collapsed ? 46 : Metrics.control + Metrics.Spacing.xs * 2 }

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

/// 视图切换［列表 · 日历 · 照片 · 地图］：再点当前视图回到顶部（标签栏随之展开）。多高由外面给。
/// 只写名字，不带图标：四个图标加字挤不下，光图标又认不出。放不下就小一号。
/// 单独成一个视图，不读收起状态：标签栏收起、展开时它只是被摆得矮一点或高一点。
private struct ModeBar: View {
    @Binding var mode: JournalMode
    /// 宽屏：这一排一直摆着，宽度是定的（`FloatingTabBar.wideModes`），高度跟着标签栏的收起、展开做动画。
    let wide: Bool
    @Environment(Router.self) private var router
    @Namespace private var modePill

    /// 宽屏上字最多缩到几成：15 号的字缩到这里，是三档字号里最小那档（12 号）再缩到七成那么大。
    private static let smallest: CGFloat = 0.56

    var body: some View {
        Group {
            if wide {
                // 宽屏上不用 `ViewThatFits` 挑字号：高度在动画里每一帧都在变，它每被重新量一次就把三种字号的四项全部重排一遍，
                // 是滑动中途标签栏一收起就掉帧的一大块。这里地方够，放不下（特别大的字）时四项一起收窄，字跟着缩。
                row(titleFont: .subheadline, minimumScale: Self.smallest)
            } else {
                ViewThatFits(in: .horizontal) {
                    row(titleFont: .subheadline)
                    row(titleFont: .footnote)
                    row(titleFont: .caption)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Metrics.Spacing.xs)
        .animation(.snappy, value: mode)
        .sensoryFeedback(.selection, trigger: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("视图")
        .accessibilityIdentifier("journal-modes")
    }

    private func row(titleFont: Font, minimumScale: CGFloat = 0.7) -> some View {
        FittedRow(tall: true) {
            ForEach(JournalMode.allCases) { option in
                let selected = option == mode
                Button {
                    if selected { router.scrollToTop(.journal) } else { mode = option }
                } label: {
                    SegmentLabel(title: option.title, titleFont: titleFont, minimumScale: minimumScale, selected: selected)
                        .foregroundStyle(selected ? Color.ink : Color.inkSecondary)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
