import SwiftUI
import Photos
import UIKit

/// 长按底栏按钮弹出的浮层：背景模糊变暗，按住的按钮原地变成 ✕，上方升起一列玻璃胶囊。
/// 手指不松开滑到胶囊上松手就选中（系统长按菜单的手势）；松在原地，浮层留着，再点一下选。
///
/// - 长按“日记”：四种视图，从左边升起，当前视图是选中态。
/// - 长按“+”：最近两张还没写的照片（点了直接进编辑器）和拍照，从右边升起。
@Observable
final class QuickMenu {
    enum Kind { case journal, add }

    /// 最近拍的照片（还没按有没有写过筛，显示时再筛：写过一张不用重新取）。
    struct RecentPhoto: Sendable, Identifiable {
        let id: String
        let date: Date?
    }

    private(set) var kind: Kind?
    /// 按住的那个按钮在屏幕上的位置：✕ 盖在它上面，胶囊从它上方升起。
    private(set) var anchor: CGRect = .zero
    /// 手指滑到了哪颗胶囊上。
    private(set) var hovered: String?
    private(set) var recent: [RecentPhoto] = []
    /// 弹出浮层的那根手指还按着：这时浮层不接收触摸，让这次按压在原来的按钮上走完。
    /// 不这样的话，浮层在手指底下冒出来就会接走这次触摸，收起后下一次按“+”整个丢掉（甚至落到底下的日记上）。
    private(set) var pressing = false

    /// 各颗胶囊在屏幕上的位置，手指松开时据此判断落在哪颗上。
    @ObservationIgnored var itemFrames: [String: CGRect] = [:]
    /// 浮层自己注册：手指松在某颗胶囊上时执行它。
    @ObservationIgnored var commit: ((String) -> Void)?
    @ObservationIgnored private var closedAt: Date = .distantPast
    @ObservationIgnored private var fetch: Task<Void, Never>?

    var isOpen: Bool { kind != nil }

    func open(_ kind: Kind, anchor: CGRect, pressing: Bool = false) {
        guard self.kind == nil else { return }
        self.pressing = pressing
        self.anchor = anchor
        hovered = nil
        withAnimation(.snappy) { self.kind = kind }
    }

    func close() {
        pressing = false
        guard kind != nil else { return }
        closedAt = .now
        hovered = nil
        withAnimation(.snappy) { kind = nil }
    }

    /// 按钮自己的点按要不要让路：浮层开着，或刚因为松手选中而收起（手指抬起时按钮的点按可能紧跟着到）。
    var swallowsTap: Bool { isOpen || Date.now.timeIntervalSince(closedAt) < 0.35 }

    // MARK: 按住滑动

    func track(_ location: CGPoint) {
        let hit = item(at: location)
        if hit != hovered { hovered = hit }
    }

    /// 松手：落在某颗胶囊上就选它；落在别处浮层留着，再点一下选。
    func release(_ location: CGPoint) {
        pressing = false
        hovered = nil
        if let id = item(at: location) { commit?(id) }
    }

    /// 按压结束（包括被系统取消、没有 onEnded 的情况）：浮层开始接收点击。
    func endPress() {
        pressing = false
        hovered = nil
    }

    private func item(at location: CGPoint) -> String? {
        itemFrames.first { $0.value.insetBy(dx: -4, dy: -5).contains(location) }?.key
    }

    // MARK: 最近的照片

    /// 手指一按下就去取，等长按够时间浮层出来，照片多半已经在了。
    func prepare(_ kind: Kind) {
        guard kind == .add, fetch == nil else { return }
        fetch = Task {
            let photos = await Task.detached(priority: .userInitiated) { Self.fetchRecent(limit: 30) }.value
            recent = photos
            AssetImages.shared.warm(ids: photos.prefix(6).map(\.id))
            fetch = nil
        }
    }

    nonisolated private static func fetchRecent(limit: Int) -> [RecentPhoto] {
        // 没授权时取照片会让系统自己弹出授权框。
        guard PhotoAccess.canRead else { return [] }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.includeAssetSourceTypes = LibraryScanner.sourceTypes
        options.fetchLimit = limit
        var out: [RecentPhoto] = []
        PHAsset.fetchAssets(with: options).enumerateObjects { asset, _, _ in
            out.append(RecentPhoto(id: asset.localIdentifier, date: asset.creationDate))
        }
        return out
    }
}

// MARK: - 触发：按住 0.4 秒

extension View {
    /// 按住这个按钮弹出浮层。按钮自己的点按照常；浮层开着或刚收起时，点按动作里用 `menu.swallowsTap` 让路。
    /// `accessibilityName`：VoiceOver 里这个按钮多一个同名操作，打开同一个浮层。
    func quickMenuTrigger(_ kind: QuickMenu.Kind, menu: QuickMenu, enabled: Bool = true, accessibilityName: LocalizedStringKey) -> some View {
        modifier(QuickMenuTrigger(kind: kind, menu: menu, enabled: enabled, accessibilityName: accessibilityName))
    }
}

private struct QuickMenuTrigger: ViewModifier {
    let kind: QuickMenu.Kind
    let menu: QuickMenu
    let enabled: Bool
    let accessibilityName: LocalizedStringKey
    @State private var frame: CGRect = .zero
    /// 手指按着时为 true；手势结束或被取消都会自动复位（onEnded 在被取消时不会来）。
    @GestureState private var touching = false

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame = $0 }
            .simultaneousGesture(enabled ? gesture : nil)
            .onChange(of: touching) { _, now in if !now { menu.endPress() } }
            .accessibilityActions {
                if enabled {
                    Button(accessibilityName) {
                        menu.prepare(kind)
                        menu.open(kind, anchor: frame)
                    }
                }
            }
    }

    /// 先按住够时间（弹出），接着同一根手指拖动（滑到哪颗胶囊上），松手（选中）。
    private var gesture: some Gesture {
        LongPressGesture(minimumDuration: 0.4)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .updating($touching) { _, state, _ in state = true }
            .onChanged { value in
                switch value {
                case .first(true):
                    // 手指按下：先去取最近的照片。
                    menu.prepare(kind)
                case .second(true, let drag):
                    if !menu.isOpen { menu.open(kind, anchor: frame, pressing: true) }
                    if let drag { menu.track(drag.location) }
                default:
                    break
                }
            }
            .onEnded { value in
                if case .second(true, let drag?) = value { menu.release(drag.location) }
            }
    }
}

// MARK: - 浮层

/// 盖在整个界面上（标签栏也在下面）。由 MainTabs 放在最上层。
struct QuickMenuOverlay: View {
    @Binding var mode: JournalMode
    @Environment(Router.self) private var router
    @Environment(DiaryStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.brand) private var brand

    private var menu: QuickMenu { router.quickMenu }

    private struct Item: Identifiable {
        let id: String
        let title: String
        var symbol: String? = nil
        var photo: String? = nil
        var date: Date? = nil
        var selected = false
        var accessibilityLabel: String? = nil
    }

    var body: some View {
        ZStack {
            if let kind = menu.kind {
                GeometryReader { proxy in
                    let origin = proxy.frame(in: .global).origin
                    let anchor = menu.anchor.offsetBy(dx: -origin.x, dy: -origin.y)
                    let leading = kind == .journal
                    let inset = Metrics.page
                    ZStack(alignment: .topLeading) {
                        scrim
                        CloseButton(spins: kind == .add, anchor: anchor, reduceMotion: reduceMotion) { menu.close() }
                        // 和按住的按钮对齐：“日记”那列左边齐，“+”那列右边齐（图标正好在 ✕ 上方一列）。
                        stack(items(kind), leading: leading)
                            .fixedSize()
                            .alignmentGuide(.top) { $0[.bottom] - (anchor.minY - 14) }
                            .alignmentGuide(.leading) { d in leading ? -max(anchor.minX - 4, inset) : d.width - anchor.maxX }
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(!menu.pressing)
                .transition(.opacity)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { menu.close() }
            }
        }
        // 浮层本身每次都是新出现的：触感挂在常驻的这一层上。
        .sensoryFeedback(.impact(weight: .medium), trigger: menu.isOpen) { _, open in open }
        .sensoryFeedback(.selection, trigger: menu.hovered) { _, new in new != nil }
        .onAppear { menu.commit = { perform($0) } }
    }

    /// 点背景收起。
    private var scrim: some View {
        Button { menu.close() } label: {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(colorScheme == .dark ? 0.32 : 0.16))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }

    private func stack(_ items: [Item], leading: Bool) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                Pill(item: item, leading: leading, hovered: menu.hovered == item.id,
                     order: items.count - 1 - index, reduceMotion: reduceMotion, brand: brand) {
                    perform(item.id)
                }
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { menu.itemFrames[item.id] = $0 }
                .onDisappear { menu.itemFrames[item.id] = nil }
            }
        }
        .animation(.drawer, value: items.map(\.id))
    }

    // MARK: 内容

    private func items(_ kind: QuickMenu.Kind) -> [Item] {
        switch kind {
        case .journal:
            // 离手指最近的放在最下面：列表在下，地图在上。
            return JournalMode.allCases.reversed().map {
                Item(id: "mode:\($0.rawValue)", title: $0.title, symbol: $0.symbol,
                     selected: router.tab == .journal && $0 == mode)
            }
        case .add:
            let photos = menu.recent.filter { store.entry($0.id) == nil }.prefix(2)
            var out: [Item] = photos.reversed().map { photo in
                let label = photo.date.map { String(localized: "还没写日记的照片，\(DiaryDates.dayAndTime($0))", bundle: .app, locale: .app) }
                    ?? String(localized: "还没写日记的照片", bundle: .app, locale: .app)
                return Item(id: "photo:\(photo.id)", title: photo.date.map(Self.when) ?? "", photo: photo.id,
                            date: photo.date, accessibilityLabel: label)
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                out.append(Item(id: "camera", title: String(localized: "拍照", bundle: .app, locale: .app), symbol: "glyph.camera"))
            } else {
                out.append(Item(id: "album", title: String(localized: "相册", bundle: .app, locale: .app), symbol: "glyph.album"))
            }
            return out
        }
    }

    /// 今天 14:24 / 昨天 18:02 / 12月9日 14:24
    private static func when(_ date: Date) -> String {
        let cal = Calendar.diary
        let day = cal.isDateInToday(date) ? String(localized: "今天", bundle: .app, locale: .app)
            : cal.isDateInYesterday(date) ? String(localized: "昨天", bundle: .app, locale: .app)
            : DiaryDates.short(DayStamp(date))
        return "\(day) \(DiaryDates.time(date))"
    }

    private func perform(_ id: String) {
        menu.close()
        if id.hasPrefix("mode:"), let option = JournalMode(rawValue: String(id.dropFirst(5))) {
            mode = option
            router.tab = .journal
        } else if id.hasPrefix("photo:") {
            let asset = String(id.dropFirst(6))
            router.editor = EditorRequest(assetID: asset, mode: store.entry(asset) == nil ? .new : .append)
        } else if id == "camera" {
            router.addFromPhotosStart = .camera
            router.showAddFromPhotos = true
        } else if id == "album" {
            router.addFromPhotosStart = .album
            router.showAddFromPhotos = true
        }
    }

    // MARK: 一颗胶囊

    private struct Pill: View {
        let item: Item
        let leading: Bool
        let hovered: Bool
        /// 从下往上第几颗：越靠上越晚出来，像从按钮里一颗颗冒出来。
        let order: Int
        let reduceMotion: Bool
        let brand: Color
        let action: () -> Void
        @State private var shown = false

        private static let iconSide: CGFloat = 36

        var body: some View {
            Button(action: action) {
                HStack(spacing: 12) {
                    if leading { icon }
                    Text(item.title)
                        .font(.body.weight(.semibold))
                        // 照片那几颗写的是时间：数字用圆体。
                        .fontDesign(item.photo == nil ? nil : .rounded)
                        .monospacedDigit()
                        .lineLimit(1)
                    if !leading { icon }
                }
                .foregroundStyle(item.selected ? brand : Color.ink)
                .padding(.leading, leading ? 13 : 22)
                .padding(.trailing, leading ? 22 : 13)
                .frame(height: 56)
                .contentShape(.capsule)
            }
            .buttonStyle(.press)
            .glassEffect(.regular.interactive(), in: .capsule)
            .scaleEffect(reduceMotion ? 1 : (shown ? (hovered ? 1.06 : 1) : 0.4), anchor: leading ? .bottomLeading : .bottomTrailing)
            .offset(y: shown || reduceMotion ? 0 : 18)
            .opacity(shown ? 1 : 0)
            .animation(.snappy, value: hovered)
            .onAppear {
                withAnimation(.drawer.delay(Double(order) * 0.035)) { shown = true }
            }
            .accessibilityLabel(Text(item.accessibilityLabel ?? item.title))
            .accessibilityAddTraits(item.selected ? .isSelected : [])
        }

        @ViewBuilder private var icon: some View {
            if let photo = item.photo {
                AssetImage(id: photo, pointSize: CGSize(width: Self.iconSide, height: Self.iconSide))
                    .frame(width: Self.iconSide, height: Self.iconSide)
                    .clipShape(.rect(cornerRadius: Metrics.Radius.photo, style: .continuous))
            } else if let symbol = item.symbol {
                Image(symbol)
                    .font(.system(size: 22, weight: .medium))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(item.selected ? brand : Color.ink, Color.glyphTone, Color.sun)
                    .frame(width: Self.iconSide, height: Self.iconSide)
            }
        }
    }
}

/// 按住的按钮原地变成 ✕。“+”转 45° 就是 ✕，看得出是同一颗；“日记”那里是从小长大。
private struct CloseButton: View {
    let spins: Bool
    let anchor: CGRect
    let reduceMotion: Bool
    let action: () -> Void
    @State private var shown = false

    var body: some View {
        let size = min(anchor.height, Metrics.primaryAction)
        Button(action: action) {
            Image("glyph.plus")
                .font(.system(size: size > 50 ? 28 : 23, weight: .semibold))
                .foregroundStyle(Color.ink)
                .rotationEffect(.degrees(shown || !spins || reduceMotion ? 45 : 0))
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(.press)
        .glassEffect(.regular.interactive(), in: .circle)
        .scaleEffect(shown || spins || reduceMotion ? 1 : 0.6)
        .opacity(shown || spins ? 1 : 0)
        .offset(x: anchor.midX - size / 2, y: anchor.midY - size / 2)
        .onAppear { withAnimation(.drawer) { shown = true } }
        .accessibilityLabel(Text("关闭"))
        .accessibilitySortPriority(-1)
    }
}
