import SwiftUI
import Photos
import UIKit

enum AppTab: Hashable, CaseIterable {
    case journal, review, search

    var title: String {
        switch self {
        case .journal: String(localized: "日记", bundle: .app, locale: .app)
        case .review: String(localized: "回顾", bundle: .app, locale: .app)
        case .search: String(localized: "搜索", bundle: .app, locale: .app)
        }
    }

    /// 标签栏图标。选中时还是同一个图标，只换颜色。
    var symbol: String {
        switch self {
        case .journal: "glyph.journal"
        case .review: "glyph.review"
        case .search: "glyph.search"
        }
    }
}

enum Route: Hashable {
    case entry(String)
    /// `zooms`：从标签页点封面进来，封面放大成详情；别处（详情页的标签、回顾）没有对应的封面，照常推入。
    case tag(String, zooms: Bool = false)
    case tags
    case day(DayStamp)
    case place(String)
}

struct EditorRequest: Identifiable, Hashable {
    let id = UUID()
    let assetID: String
    let mode: DiaryStore.WriteMode
    /// 预先填进编辑器的文字（例如手记建议里的歌曲）。
    var seed: String? = nil
    /// 点哪个按钮打开的（matchedTransitionSource 的 id）：编辑器从这个按钮放大出来。
    var zoomSource: String? = nil
    /// 从详情页追加：保存后回到详情，让刚写的那段露出来（见 Router.appendLanding）。
    var landsInDetail = false

    /// “追加感想”按钮的 zoom 来源 id。
    static func appendButton(_ assetID: String) -> String { "append:\(assetID)" }
}

/// 每个标签页各自一条导航路径；推入详情时隐藏底部标签栏。
@Observable
final class Router {
    var tab: AppTab = .journal {
        didSet { if tab != oldValue { tabBarCollapsed = false; quickMenu.close() } }
    }
    var journalPath: [Route] = []
    var reviewPath: [Route] = []
    var searchPath: [Route] = []

    /// 再点一次已在根页面的当前标签时加一；对应页面据此滚回顶部。
    private(set) var scrollToTopRequests: [AppTab: Int] = [:]

    /// 往下滚时标签栏收起成只剩当前标签的小胶囊（系统标签栏的做法），往上滚或回到顶部时展开。
    /// 日记收起时小胶囊旁边换成视图切换（照片 App 的做法）。
    private(set) var tabBarCollapsed = false
    /// 各标签根页面是否在顶部附近：在顶部再点当前标签不用再滚，换成收起（日记露出视图切换）。
    private var nearTop: [AppTab: Bool] = [:]

    /// 搜索框正拿着键盘：底部的标签栏让开。
    var isTypingSearch = false

    /// 详情页上追加感想保存成功、表单收起后的一次性通知：哪张照片、这是第几次。
    /// 详情页看到自己的照片就把新的那段滚出来、洇一次墨，然后清掉；取消、失败、别处同步来的改动都不会有它。
    var appendLanding: AppendLanding?

    struct AppendLanding: Equatable {
        let assetID: String
        let id = UUID()
    }

    var showAddFromPhotos = false {
        didSet { if !showAddFromPhotos { addFromPhotosDay = nil } }
    }
    /// “从照片添加”打开后停在哪一天的照片上（日历里点空日子、某一天页的“从照片写”）；关掉就清空。
    private(set) var addFromPhotosDay: DayStamp?
    /// 日记的地图要居中到哪一篇（长按菜单的“在地图上看”）。根视图看到它就换到地图视图，地图接过去后清空。
    var mapFocus: String?
    /// 长按底栏按钮弹出的浮层（“日记”：四种视图；“+”：最近没写的照片、拍照）。只在 iPhone 的浮动标签栏上有。
    let quickMenu = QuickMenu()
    /// “从照片添加”打开后直接进拍照或系统相册（快捷写法里点的），用过就清掉。
    var addFromPhotosStart: AddFromPhotosStart?

    enum AddFromPhotosStart { case camera, album }
    /// 设备有没有相机（Mac、部分 iPad 和模拟器没有）。界面上问“能不能拍照”都问这里；测试里改它。
    var hasCamera = HomeScreenShortcuts.deviceHasCamera
    var showSettings = false
    var editor: EditorRequest?
    /// 快捷指令带来的搜索文字，搜索页接过去后清空。
    var searchRequest: String?

    /// 有编辑器开着、里面写了还没保存的字（表单里的和“从照片添加”里推入的都算）。
    /// 这时从外面来的（链接、晚间提醒）不顶掉编辑器，等它关掉（保存或放弃）再打开。
    var editorIsDirty = false {
        didSet { if oldValue, !editorIsDirty { openWaiting() } }
    }
    /// 从外面来、要打开的东西：一个链接，或者一个现成的编辑器（晚间提醒，带着通知里回复的字）。
    private enum Arrival {
        case link(DeepLink, LatestPhoto?)
        case editor(EditorRequest)
    }
    /// 等编辑器关掉再打开的那一个；等的时候又来了新的，只留最后来的。
    private var waiting: Arrival?
    /// 没保存就被收起的编辑器留下的字（zoom 转场的下拉、捏合返回不经过“放弃这次修改？”）。
    /// 下次打开同一张照片的同一种编辑器时放回去；只在内存里。
    private var drafts: [String: String] = [:]

    var isAtRoot: Bool {
        switch tab {
        case .journal: journalPath.isEmpty
        case .review: reviewPath.isEmpty
        case .search: searchPath.isEmpty
        }
    }

    /// 点标签栏（iOS 惯例）：切到别的标签只切换；点当前标签时，在子页面先回到根页面，已在根页面则滚回顶部。
    func select(_ tab: AppTab) {
        guard tab == self.tab else { self.tab = tab; return }
        guard isAtRoot else { popToRoot(); return }
        // 日记已在顶部：收起标签栏，露出视图切换（地图、短列表滚不动，靠这里换视图）。
        if tab == .journal, !tabBarCollapsed, nearTop[.journal] ?? true {
            setCollapsed(true)
        } else {
            scrollToTop(tab)
        }
    }

    func scrollToTop(_ tab: AppTab) {
        scrollToTopRequests[tab, default: 0] += 1
        tabBarCollapsed = false
    }

    func popToRoot() {
        switch tab {
        case .journal: journalPath.removeAll()
        case .review: reviewPath.removeAll()
        case .search: searchPath.removeAll()
        }
    }

    func push(_ route: Route) {
        switch tab {
        case .journal: journalPath.append(route)
        case .review: reviewPath.append(route)
        case .search: searchPath.append(route)
        }
    }

    /// 打开“从照片添加”，停在这一天的照片上。
    func addFromPhotos(on day: DayStamp) {
        addFromPhotosDay = day
        showAddFromPhotos = true
    }

    /// 在地图上看这一篇：回到日记的根页面，换成地图视图，居中到它。
    func showOnMap(_ id: String) {
        tab = .journal
        journalPath = []
        mapFocus = id
    }

    /// 写完新日记后：回到日记列表并打开这篇。
    func showNewEntry(_ id: String) {
        tab = .journal
        journalPath = [.entry(id)]
        stampOnArrival = id
    }

    /// 刚写好一篇（新写，或从选图追加）后打开的详情：今天写的那一段段尾的小印在详情页上盖下去一次。
    /// 详情页看到自己的照片就清掉；平时打开详情没有它，印直接在那儿。
    var stampOnArrival: String?

    /// 不可撤销的事做完了（删除照片、重建索引）时加一，根视图配一次 warning 触感。
    /// 放在这里：做完时详情页、设置正在收起，挂在它们自己身上的触感可能跟着没了。
    private(set) var warnings = 0

    func warn() { warnings += 1 }

    // MARK: 从外面打开（小组件、控制中心、快捷指令、桌面长按图标）

    /// 最新一张照片和它写没写过日记；只有“写最新一张”要用，由调用方去照片库查。
    struct LatestPhoto: Equatable {
        var id: String
        var hasDiary: Bool
    }

    /// 打开一个 photodiary:// 链接。原来开着的面板先关掉，再到链接指的地方。
    /// 编辑器里有没保存的字时先记下，等编辑器关掉再打开（程序关掉编辑器不经过“放弃这次修改？”，字会丢）。
    func open(_ link: DeepLink, latestPhoto: LatestPhoto? = nil) {
        if editorIsDirty {
            waiting = .link(link, latestPhoto)
            return
        }
        // 照片库里一张照片都没有：“写最新一张”什么也不做，开着的东西也不动。
        if link == .writeLatest, latestPhoto == nil { return }
        let hadSheet = closeSheets()
        switch link {
        case .writeLatest:
            guard let latestPhoto else { return }
            present(EditorRequest(assetID: latestPhoto.id, mode: latestPhoto.hasDiary ? .append : .new), afterSheet: hadSheet)
        case .camera:
            // 和长按“+”里的“拍照”同一条路：选图页升上来后直接进相机。没有相机就停在选图页。
            editor = nil
            let start: AddFromPhotosStart? = hasCamera ? .camera : nil
            if !hadSheet {
                addFromPhotosStart = start
                showAddFromPhotos = true
            } else {
                // 已经开着一个面板：等它收起再弹选图页，同时换会被 SwiftUI 吞掉。
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    addFromPhotosStart = start
                    showAddFromPhotos = true
                }
            }
        case .today:
            editor = nil
            tab = .journal
            journalPath = [.day(.today)]
        case .onThisDay:
            editor = nil
            tab = .review
            reviewPath = []
            scrollToTop(.review)
        case .entry(let id):
            editor = nil
            tab = .journal
            journalPath = [.entry(id)]
        case .search(let query):
            editor = nil
            tab = .search
            searchPath = []
            searchRequest = query
        }
    }

    /// 从外面来的一个现成的编辑器（晚间提醒：点了通知，或者在通知里回了一句）。和链接是同一套规矩：
    /// 编辑器里有没保存的字就等它关掉，请求（连同带来的字）留着不丢；别的面板先收起。
    func open(_ request: EditorRequest) {
        if editorIsDirty {
            waiting = .editor(request)
            return
        }
        present(request, afterSheet: closeSheets())
    }

    /// 收起开着的面板和浮层（编辑器留给调用的地方换）。返回原来有没有面板开着。
    private func closeSheets() -> Bool {
        let hadSheet = showAddFromPhotos || showSettings || editor != nil
        quickMenu.close()
        PaperMenus.shared.dismiss()
        showAddFromPhotos = false
        showSettings = false
        return hadSheet
    }

    private func present(_ request: EditorRequest, afterSheet: Bool) {
        guard afterSheet else {
            editor = request
            return
        }
        // 已经开着一个面板：等它收起再弹编辑器，同时换会被 SwiftUI 吞掉。
        editor = nil
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            editor = request
        }
    }

    private func openWaiting() {
        guard let arrival = waiting else { return }
        waiting = nil
        Task {
            // 编辑器正在收起：等它收完再开别的面板，同时换会被 SwiftUI 吞掉。
            try? await Task.sleep(for: .milliseconds(600))
            switch arrival {
            case .link(let link, let latestPhoto): open(link, latestPhoto: latestPhoto)
            case .editor(let request): open(request)
            }
        }
    }

    // MARK: 草稿

    private static func draftKey(_ assetID: String, _ mode: DiaryStore.WriteMode) -> String { "\(mode):\(assetID)" }

    func saveDraft(_ text: String, for assetID: String, mode: DiaryStore.WriteMode) {
        drafts[Self.draftKey(assetID, mode)] = text
    }

    /// 取出并清掉这张照片的草稿。
    func takeDraft(for assetID: String, mode: DiaryStore.WriteMode) -> String? {
        drafts.removeValue(forKey: Self.draftKey(assetID, mode))
    }

    // MARK: 标签栏收起

    /// 根页面的滚动视图每次滚动都来报一下：往下滚过一段就收起，往上滚一点就展开，靠近顶部一定展开。
    /// 靠近顶部时只有往上滚才展开：在顶部点“日记”收起后，轻轻一动或换视图时新列表报一次位置，都不该弹回去。
    func scrolled(from old: CGFloat, to new: CGFloat) {
        let delta = new - old
        nearTop[tab] = new < 48
        if new < 48 {
            if delta < -1 { setCollapsed(false) }
        } else if delta > 4 {
            setCollapsed(true)
        } else if delta < -4 {
            setCollapsed(false)
        }
    }

    func expandTabBar() { setCollapsed(false) }

    /// 换了视图：新的列表从顶上开始。
    func resetScroll(_ tab: AppTab) { nearTop[tab] = true }

    private func setCollapsed(_ collapsed: Bool) {
        guard collapsed != tabBarCollapsed else { return }
        tabBarCollapsed = collapsed
    }
}

/// 挂在根页面的滚动视图上，把滚动方向交给 Router，标签栏据此收起、展开。
/// “减少动态效果”、VoiceOver、切换控制下不收起：VoiceOver 逐项滚动时标签栏一收一放，焦点会跟着跳。
struct TabBarScrollReporter: ViewModifier {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.assistiveTechnology) private var assistive

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { old, new in
            guard !reduceMotion, !assistive.isRunning else { return }
            router.scrolled(from: old, to: new)
        }
        .onChange(of: assistive.isRunning) { _, running in
            if running { router.expandTabBar() }
        }
    }
}

extension View {
    func collapsesTabBarOnScroll() -> some View { modifier(TabBarScrollReporter()) }
}
