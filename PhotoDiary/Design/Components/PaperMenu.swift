import SwiftUI
import UIKit

// 自绘的弹出菜单，代替系统的 `Menu`、`contextMenu`：一条连票，像邮局柜台上撕下来的回数券。
// 一项是一张票，点了那张被撕走；一组是一条，组与组之间剪开。票放在自己的一层窗口里：导航栏、标签栏、表单都盖得住，表单里也能直接用，不用在每个根视图上接线。

// MARK: 内容

/// 菜单里的一项。
struct PaperMenuItem: Identifiable {
    enum Kind {
        case action(() -> Void)
        /// 点了整条翻过去，换成这几项的一条，头一张是“返回”。只有一层。
        case submenu([PaperMenuItem])
        /// 要调系统面板的（`ShareLink`）：给它这张票的样子，它自己包成按钮。
        case system((AnyView) -> AnyView)
        /// 分组：在这里剪开成两条。
        case divider
    }

    let id = UUID()
    let title: LocalizedStringKey
    var glyph: String? = nil
    let kind: Kind
    /// 不能撤销：系统的红，不用朱红。
    var destructive = false
    /// 勾选项：nil 是普通的一项。
    var selected: Bool? = nil
    var enabled = true
    var identifier: String? = nil

    /// `glyph` 是资源名去掉 `glyph.`，和 `Button(_:glyph:)` 一样。
    static func action(_ title: LocalizedStringKey, glyph: String? = nil, destructive: Bool = false, selected: Bool? = nil, enabled: Bool = true,
                       identifier: String? = nil, perform: @escaping () -> Void) -> Self {
        Self(title: title, glyph: glyph, kind: .action(perform), destructive: destructive, selected: selected, enabled: enabled, identifier: identifier)
    }

    static func submenu(_ title: LocalizedStringKey, glyph: String? = nil, items: [PaperMenuItem]) -> Self {
        Self(title: title, glyph: glyph, kind: .submenu(items))
    }

    static func system(_ title: LocalizedStringKey, glyph: String? = nil, wrap: @escaping (AnyView) -> AnyView) -> Self {
        Self(title: title, glyph: glyph, kind: .system(wrap))
    }

    static var divider: Self { Self(title: "", kind: .divider) }

    /// 按分隔剪成几条，空的不要；不能撤销的总是单独一条。
    static func groups(_ items: [PaperMenuItem]) -> [[PaperMenuItem]] {
        var out: [[PaperMenuItem]] = [[]]
        for item in items {
            if case .divider = item.kind { out.append([]) }
            else if item.destructive { out += [[item], []] }
            else { out[out.count - 1].append(item) }
        }
        return out.filter { !$0.isEmpty }
    }
}

// MARK: 用法

/// 点了从自己身上长出菜单的按钮。工具栏里也能用。
struct PaperMenuButton<Label: View>: View {
    let items: () -> [PaperMenuItem]
    @ViewBuilder let label: Label
    @Environment(\.brand) private var brand
    @State private var frame: CGRect = .zero

    init(items: @escaping () -> [PaperMenuItem], @ViewBuilder label: () -> Label) {
        self.items = items
        self.label = label()
        // 日记页的“更多”一启动就在：从这时起记着键盘在哪儿，不等第一次开菜单。
        _ = PaperMenus.shared
    }

    var body: some View {
        Button {
            // 图标外面还有工具栏的圆：按点得到的大小算，菜单不压着它。
            PaperMenus.shared.open(items(), from: frame.insetBy(dx: min(0, (frame.width - 44) / 2), dy: min(0, (frame.height - 44) / 2)), brand: brand)
        } label: {
            label.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame = $0 }
        }
    }
}

extension View {
    /// 长按（iPad、Mac 上也可以用右键）出菜单，上面浮起 `preview`。`preview` 收到被按的这一格有多大。
    /// 被按的本身就是一张看得清的大卡时给 `lift`（这张卡再画一遍）：横着的 iPad 上不另浮预览，抬起来的就是它自己。
    func paperContextMenu(items: @escaping () -> [PaperMenuItem], lift: (() -> AnyView)? = nil,
                          @ViewBuilder preview: @escaping (CGSize) -> some View) -> some View {
        modifier(PaperContextMenu(items: items, lift: lift, preview: preview))
    }
}

private struct PaperContextMenu<Preview: View>: ViewModifier {
    let items: () -> [PaperMenuItem]
    let lift: (() -> AnyView)?
    let preview: (CGSize) -> Preview
    @Environment(\.brand) private var brand
    @State private var size: CGSize = .zero
    @State private var isOpen = false

    func body(content: Content) -> some View {
        content
            .environment(\.paperMenuOpen, isOpen)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
            .gesture(PaperPress(secondary: false, action: open))
            .gesture(PaperPress(secondary: true, action: open))
    }

    private func open(at origin: CGPoint) {
        PaperMenus.shared.open(items(), from: CGRect(origin: origin, size: size), brand: brand, preview: AnyView(preview(size)),
                               lift: lift.map { AnyView($0().frame(width: size.width, height: size.height)) }) { isOpen = $0 }
    }
}

/// 长按，或者鼠标右键。用 UIKit 的识别器：和格子上的按钮、滚动同时认，认出来的那一下把它们都取消，
/// 松手不会又点进去；手指一挪就是滚动，长按自己作废。
private struct PaperPress: UIGestureRecognizerRepresentable {
    let secondary: Bool
    /// 这一格的左上角在屏幕上的位置。
    let action: (CGPoint) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// 正按着的这一下；它自己知道有哪些识别器在跟。
        weak var touch: UITouch?

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            self.touch = touch
            return true
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizer {
        let recognizer: UIGestureRecognizer
        if secondary {
            let tap = UITapGestureRecognizer()
            tap.buttonMaskRequired = .secondary
            tap.allowedTouchTypes = [UITouch.TouchType.indirectPointer.rawValue as NSNumber]
            recognizer = tap
        } else {
            let press = UILongPressGestureRecognizer()
            press.minimumPressDuration = 0.4
            recognizer = press
        }
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizer, context: Context) {
        guard recognizer.state == (secondary ? .ended : .began) else { return }
        cancelOthers(than: recognizer, on: context.coordinator.touch)
        let global = context.converter.location(in: .global), local = context.converter.localLocation
        action(CGPoint(x: global.x - local.x, y: global.y - local.y))
    }

    /// 关一下再开：正在跟这根手指的识别器（按钮、滚动）收到取消。
    private func cancelOthers(than recognizer: UIGestureRecognizer, on touch: UITouch?) {
        for other in touch?.gestureRecognizers ?? [] where other !== recognizer && other.isEnabled {
            other.isEnabled = false
            other.isEnabled = true
        }
    }
}

// MARK: 摆在哪儿

/// 菜单和预览摆在哪儿。都是窗口坐标。
struct PaperMenuPlacement: Equatable {
    var menu: CGRect
    var preview: CGRect? = nil
    /// 从卡的哪个位置长出来。
    var origin: UnitPoint
    /// 长按时票条的哪一边别在卡上：歪的时候绕着这一边。
    var pinned = HorizontalEdge.leading

    static let gap: CGFloat = 6
    /// 长按时票条别在明信片上：压住它的边。
    static let overlap: CGFloat = 6
    /// 别上去的那条略歪一点。
    static let tilt: Angle = .degrees(-1.5)

    /// 从按钮长出来：下面放得下就在下面，不行在上面，都不行挑宽敞的一边再往回收；按钮在右半边就右边对齐。
    static func button(_ anchor: CGRect, menu size: CGSize, in area: CGRect) -> Self {
        let below = area.maxY - anchor.maxY - gap, above = anchor.minY - gap - area.minY
        let down = size.height <= below || (size.height > above && below >= above)
        let height = min(size.height, area.height)
        let x = anchor.midX > area.midX ? anchor.maxX - size.width : anchor.minX
        let y = down ? anchor.maxY + gap : anchor.minY - gap - height
        let menu = clamp(CGRect(x: x, y: y, width: size.width, height: height), to: area)
        return Self(menu: menu, origin: UnitPoint(x: unit(anchor.midX - menu.minX, menu.width), y: down ? 0 : 1))
    }

    /// 横着的 iPad 上长按一张大卡：抬起来的就是这张卡自己，还在原地（露在屏幕外的挪进来），票条别在它的侧边、靠上。
    /// 右边放得下就在右边，不行在左边；两边都不行（卡差不多一屏宽）压在卡的右上角里面。
    static func lifted(_ anchor: CGRect, menu size: CGSize, in area: CGRect) -> Self {
        let card = clamp(anchor, to: area), height = min(size.height, area.height)
        let right = area.maxX - card.maxX + overlap >= size.width, left = card.minX - area.minX + overlap >= size.width
        let x = right ? card.maxX - overlap : left ? card.minX + overlap - size.width : card.maxX - size.width - inset
        let menu = clamp(CGRect(x: x, y: card.minY + inset, width: size.width, height: height), to: area)
        return Self(menu: menu, preview: card, origin: UnitPoint(x: right ? 0 : 1, y: 0), pinned: right ? .leading : .trailing)
    }

    /// 票条别在大卡侧边时，离卡的上沿多远。
    static let inset: CGFloat = 12

    /// 长按：预览浮在被按的那一格上，票条左边对齐别在它的下沿；下面放不下、上面放得下就别在上沿。
    /// 上下排不开就把预览缩小；缩到一半还不够（横屏），左右并排。`wide`（横着的 iPad）一律左右并排，预览不缩小：
    /// 上下叠着会从屏幕顶顶到底，两边空着。
    static func context(_ anchor: CGRect, preview natural: CGSize, menu size: CGSize, in area: CGRect, wide: Bool = false) -> Self {
        let height = min(size.height, area.height)
        let width = min(1, area.width / max(natural.width, 1))
        let stacked = min(width, (area.height - height + overlap) / max(natural.height, 1))
        let beside = min((area.width - size.width + overlap) / max(natural.width, 1), area.height / max(natural.height, 1), 1)
        if wide || (stacked < 0.5 && beside > stacked) {
            let card = CGSize(width: natural.width * beside, height: natural.height * beside)
            // 宽屏上被按的那一格在右半边，票条就别在预览的左边：预览不用为了让出票条的地方离开那一格。
            let right = !wide || anchor.midX <= area.midX, room = size.width - overlap
            let x = right ? min(max(anchor.midX - card.width / 2, area.minX), area.maxX - card.width - room)
                : max(min(anchor.midX - card.width / 2, area.maxX - card.width), area.minX + room)
            let preview = clamp(CGRect(x: x, y: anchor.midY - card.height / 2, width: card.width, height: card.height), to: area)
            let menu = clamp(CGRect(x: right ? preview.maxX - overlap : preview.minX - room, y: preview.minY, width: size.width, height: height), to: area)
            return Self(menu: menu, preview: preview, origin: UnitPoint(x: right ? 0 : 1, y: 0), pinned: right ? .leading : .trailing)
        }
        let scale = max(stacked, 0.2)
        let card = CGSize(width: natural.width * scale, height: natural.height * scale)
        var preview = clamp(CGRect(x: anchor.midX - card.width / 2, y: anchor.midY - card.height / 2, width: card.width, height: card.height), to: area)
        let needed = height - overlap
        let down = area.maxY - preview.maxY >= needed || preview.minY - area.minY < needed
        if down { preview.origin.y = min(preview.minY, area.maxY - needed - card.height) }
        let menu = clamp(CGRect(x: preview.minX,
                                y: down ? preview.maxY - overlap : preview.minY - needed, width: size.width, height: height), to: area)
        return Self(menu: menu, preview: preview, origin: UnitPoint(x: unit(preview.midX - menu.minX, menu.width), y: down ? 0 : 1))
    }

    private static func clamp(_ rect: CGRect, to area: CGRect) -> CGRect {
        var out = rect
        out.origin.x = max(min(rect.minX, area.maxX - rect.width), area.minX)
        out.origin.y = max(min(rect.minY, area.maxY - rect.height), area.minY)
        return out
    }

    private static func unit(_ value: CGFloat, _ length: CGFloat) -> CGFloat { min(max(value / max(length, 1), 0), 1) }
}

// MARK: 票

/// 一张票的外形：左右和票条的头尾是邮票的齿孔，票与票之间、票根与票面之间是撕线的小圆孔。孔都是真的镂空；
/// 相邻两张各咬掉半个，拼起来正好一排圆孔，撕走一张也还是完整的齿边。
nonisolated struct TicketShape: Shape {
    /// 票根的宽。
    var stub: CGFloat
    var first = true
    var last = true
    /// 检过票：右边剪一个半圆的口。
    var punched = false

    static let tooth: CGFloat = 2
    static let hole: CGFloat = 1.3
    static let punch: CGFloat = 7

    func path(in rect: CGRect) -> Path {
        var holes = Path()
        func row(_ length: CGFloat, radius: CGFloat, pitch: CGFloat, skip: ClosedRange<CGFloat>? = nil, _ point: (CGFloat) -> CGPoint) {
            for at in Perforation.centres(along: length, radius: radius, spacing: pitch) {
                if let skip, skip.contains(at) { continue }
                let c = point(at)
                holes.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            }
        }
        for (y, outer) in [(rect.minY, first), (rect.maxY, last)] {
            row(rect.width, radius: outer ? Self.tooth : Self.hole, pitch: outer ? Perforation.edge : Perforation.inner) { CGPoint(x: rect.minX + $0, y: y) }
        }
        let clear = Self.punch + Self.tooth + 0.5
        row(rect.height, radius: Self.tooth, pitch: Perforation.edge) { CGPoint(x: rect.minX, y: rect.minY + $0) }
        row(rect.height, radius: Self.tooth, pitch: Perforation.edge, skip: punched ? (rect.height / 2 - clear)...(rect.height / 2 + clear) : nil) {
            CGPoint(x: rect.maxX, y: rect.minY + $0)
        }
        row(rect.height, radius: Self.hole, pitch: Perforation.inner) { CGPoint(x: rect.minX + stub, y: rect.minY + $0) }
        if punched {
            holes.addEllipse(in: CGRect(x: rect.maxX - Self.punch, y: rect.midY - Self.punch, width: Self.punch * 2, height: Self.punch * 2))
        }
        return Path(rect).subtracting(holes)
    }
}

/// 票条走到哪一步。
enum PaperMenuPhase: Equatable {
    /// 还折着。
    case folded
    case open
    /// 收：选中的那张被撕走，其余的淡掉。
    case gone(torn: UUID?)
}

/// 几条连票。宽度跟着内容走，212 到 280；字大了折行，票跟着长高。
struct PaperMenuCard: View {
    static let widths: ClosedRange<CGFloat> = 212...280
    static let height: CGFloat = 52
    /// 剪开的两条之间。
    static let cut: CGFloat = 8

    let items: [PaperMenuItem]
    /// 在子菜单里：头一张是“返回”。
    var back: (() -> Void)? = nil
    var phase: PaperMenuPhase = .open
    /// 菜单在按钮上面：从下往上翻开。
    var upward = false
    let onChoose: (PaperMenuItem) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focused: UUID?
    @State private var backID = UUID()

    /// 一张票在菜单里的位置。
    private struct Slot: Identifiable {
        let id: UUID
        /// nil 是“返回”。
        var item: PaperMenuItem?
        var order: Int
        var first: Bool
        var last: Bool
    }

    private var strips: [[Slot]] {
        var order = 0
        var groups = PaperMenuItem.groups(items).map { $0.map(Optional.some) }
        if back != nil {
            if groups.first?.first??.destructive == false { groups[0].insert(nil, at: 0) } else { groups.insert([nil], at: 0) }
        }
        return groups.map { group in
            group.enumerated().map { index, item in
                defer { order += 1 }
                return Slot(id: item?.id ?? backID, item: item, order: order, first: index == 0, last: index == group.count - 1)
            }
        }
    }

    var body: some View {
        let strips = strips, count = strips.reduce(0) { $0 + $1.count }
        FittedWidth(range: Self.widths) {
            VStack(spacing: Self.cut) {
                ForEach(strips, id: \.first?.id) { strip in
                    VStack(spacing: 0) {
                        ForEach(strip) { slot in
                            ticket(slot)
                                .modifier(TicketMotion(phase: phase, id: slot.id, order: upward ? count - 1 - slot.order : slot.order, upward: upward, reduceMotion: reduceMotion))
                        }
                    }
                    // 整条一个影子：票与票之间不投影，孔的边也由它勾出来。
                    .compositingGroup()
                    .shadow(color: scheme == .dark ? .white.opacity(0.45) : .black.opacity(0.26), radius: 0.6)
                    .shadow(color: .black.opacity(scheme == .dark ? 0.55 : 0.2), radius: 10, y: 5)
                }
            }
        }
        // 一出来旁白就停在第一项上。
        .task(id: items.first?.id) {
            try? await Task.sleep(for: .milliseconds(450))
            focused = items.first?.id
        }
    }

    @ViewBuilder private func ticket(_ slot: Slot) -> some View {
        if let item = slot.item {
            let face = TicketFace(title: item.title, glyph: item.glyph, first: slot.first, last: slot.last,
                                  destructive: item.destructive, selected: item.selected == true, enabled: item.enabled, opens: opens(item))
            Group {
                if case .system(let wrap) = item.kind {
                    wrap(AnyView(face)).simultaneousGesture(TapGesture().onEnded { onChoose(item) })
                } else {
                    Button(role: item.destructive ? .destructive : nil) { onChoose(item) } label: { face }
                }
            }
            .buttonStyle(PiecePressStyle())
            .disabled(!item.enabled)
            .accessibilityLabel(Text(item.title))
            .accessibilityAddTraits(item.selected == true ? .isSelected : [])
            .accessibilityIdentifier(item.identifier ?? "")
            .accessibilityFocused($focused, equals: item.id)
        } else {
            Button { back?() } label: {
                TicketFace(title: "返回", glyph: "chevron.right", turned: true, first: slot.first, last: slot.last)
            }
            .buttonStyle(PiecePressStyle())
        }
    }

    private func opens(_ item: PaperMenuItem) -> Bool { if case .submenu = item.kind { true } else { false } }
}

/// 翻开、撕走。
private struct TicketMotion: ViewModifier {
    let phase: PaperMenuPhase
    let id: UUID
    let order: Int
    let upward: Bool
    let reduceMotion: Bool

    static let leave = 0.16

    func body(content: Content) -> some View {
        let folded = phase == .folded && !reduceMotion
        let torn = phase == .gone(torn: id) && !reduceMotion
        content
            .rotation3DEffect(.degrees(folded ? (upward ? 70 : -70) : 0), axis: (1, 0, 0), anchor: upward ? .bottom : .top, perspective: 0.5)
            .rotationEffect(.degrees(torn ? 4 : 0))
            .offset(x: torn ? 18 : 0)
            .animation(animation, value: phase)
            .opacity(phase == .open ? 1 : 0)
            // 撕走的那张最后才淡掉，看得见它离开；别的先让开。
            .animation((leaving ? (torn ? .easeIn(duration: Self.leave) : .easeOut(duration: Self.leave * 0.7)) : animation), value: phase)
            .zIndex(torn ? 1 : 0)
    }

    private var leaving: Bool { if case .gone = phase { true } else { false } }

    private var animation: Animation {
        if leaving { return .easeOut(duration: Self.leave) }
        return reduceMotion ? .easeOut(duration: 0.18) : .snappy.delay(Double(order) * 0.028)
    }
}

extension EnvironmentValues {
    /// 从这一格长按出来的菜单正开着；一开始收就是 false。
    @Entry var paperMenuOpen = false
}

/// 一张票：左边票根是一整块水色，正中一个图标；右边票面写着做什么。
private struct TicketFace: View {
    let title: LocalizedStringKey
    var glyph: String? = nil
    /// 图标掉个头：“返回”的 ‹。
    var turned = false
    var first: Bool
    var last: Bool
    var destructive = false
    var selected = false
    var enabled = true
    var opens = false
    @Environment(\.piecePressed) private var pressed
    @Environment(\.brand) private var brand
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 22

    /// 票根上的墨：深色下水色还是亮的，字也还是深的。
    private var stub: CGFloat { min(max(52, iconSize + 30), 72) }

    var body: some View {
        HStack(spacing: 0) {
            icon.frame(width: stub)
            HStack(spacing: 6) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(destructive ? Color.red : .ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    Circle().fill(brand).frame(width: 6, height: 6).padding(.trailing, 2)
                } else if opens {
                    Image("glyph.chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.meta)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .padding(.vertical, 11)
        }
        .opacity(enabled ? 1 : 0.4)
        .modifier(WholePoints(least: PaperMenuCard.height))
        .background { paper }
        .contentShape(.rect)
    }

    @ViewBuilder private var icon: some View {
        if let glyph {
            let line: Color = destructive ? .red : enabled ? Color.navy : .ink
            Image("glyph.\(glyph)")
                .font(.system(size: turned ? iconSize * 0.7 : iconSize, weight: .medium))
                .symbolRenderingMode(.palette)
                // 水色印在票根上了，图标里原来那块水色留成纸白。
                .foregroundStyle(line, destructive ? .red : enabled ? Color.white : .glyphTone, destructive ? .red : Color.sun)
                .rotationEffect(.degrees(turned ? 180 : 0))
        } else {
            Color.clear.frame(height: 1)
        }
    }

    private var paper: some View {
        ZStack(alignment: .leading) {
            // 禁用的那张褪成接近底色；不直接调透明度，不然整条的影子会从纸里透上来。
            Color.canvas
            Color.paperCard.opacity(enabled ? 1 : 0.4)
            Group {
                if destructive { Color.red.opacity(0.12) } else if enabled { Color.glyphTone }
            }
            .overlay { Color.black.opacity(pressed ? 0.16 : 0) }
            .frame(width: stub)
            if destructive {
                Rectangle().strokeBorder(Color.red, lineWidth: 0.75).padding(4).padding(.leading, stub)
            }
        }
        .clipShape(TicketShape(stub: stub, first: first, last: last, punched: selected))
    }
}

/// 高度取整：两张票的接缝落在整像素上，不透出一道线。
private struct WholePoints: ViewModifier {
    let least: CGFloat

    func body(content: Content) -> some View { Rounded(least: least) { content } }

    private struct Rounded: Layout {
        let least: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
            return CGSize(width: size.width, height: max(size.height.rounded(.up), least))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// 按内容的宽度，夹在最窄和最宽之间；到了最宽字就折行。
private struct FittedWidth: Layout {
    let range: ClosedRange<CGFloat>

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let width = min(max(content.sizeThatFits(.unspecified).width.rounded(.up), range.lowerBound), range.upperBound, proposal.width ?? .infinity)
        return CGSize(width: width, height: content.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

// MARK: 台面

/// 铺满窗口的一层：背后接住点空白和下滑，上面是预览和票条。
struct PaperMenuStage: View {
    let items: [PaperMenuItem]
    let anchor: CGRect
    var preview: AnyView? = nil
    /// 被按的那张卡自己：够宽（横着的 iPad）时抬起来的是它，不另浮预览。
    var lift: AnyView? = nil
    var keyboardTop: CGFloat = .infinity
    /// 从外面收起（链接来了、转屏）。
    var dismissals = PaperMenuDismissals()
    /// 点了一项，或点了空白（nil）：还在收的时候就调用，不等动画。
    let onChoose: (PaperMenuItem?) -> Void
    /// 收好了。
    let onGone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var submenu: [PaperMenuItem]?
    @State private var menuSize: CGSize = .zero
    @State private var previewSize: CGSize = .zero
    @State private var phase = PaperMenuPhase.folded
    private var shown: Bool { phase == .open }
    private var leaving: Bool { if case .gone = phase { true } else { false } }

    static let margin: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let safe = geo.frame(in: .global)
            let area = CGRect(x: safe.minX, y: safe.minY, width: safe.width, height: max(min(safe.maxY, keyboardTop) - safe.minY, 100))
                .insetBy(dx: Self.margin, dy: Self.margin)
            let wide = safe.width >= SpreadLayout.spreadWidth
            let card = wide ? lift : nil
            let place = preview == nil ? PaperMenuPlacement.button(anchor, menu: menuSize, in: area)
                : card != nil ? .lifted(anchor, menu: menuSize, in: area)
                : .context(anchor, preview: previewSize, menu: menuSize, in: area, wide: wide)
            ZStack(alignment: .topLeading) {
                backdrop
                if let shown = card ?? preview, let frame = place.preview { lifted(shown, at: frame, area: area, safe: safe) }
                menu(place, area: area)
                    .offset(x: place.menu.minX - safe.minX, y: place.menu.minY - safe.minY)
            }
            .onChange(of: geo.size) { leave(nil) }
        }
        .ignoresSafeArea(.keyboard)
        .background {
            Button("") { leave(nil) }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { leave(nil) }
        .sensoryFeedback(.impact(weight: preview == nil ? .light : .medium), trigger: shown) { _, now in now }
        // 撕下来那一下。
        .sensoryFeedback(.impact(weight: .light), trigger: phase) { _, now in if case .gone(.some) = now { true } else { false } }
        .onChange(of: ready) { if ready, phase == .folded { withAnimation(motion) { phase = .open } } }
        .onChange(of: dismissals.count) { leave(nil) }
    }

    private var ready: Bool { menuSize != .zero && (preview == nil || previewSize != .zero) }
    private var motion: Animation { reduceMotion ? .easeOut(duration: 0.18) : preview == nil ? .snappy : .drawer }

    /// 长按时压暗、轻轻模糊；从按钮出来的菜单背后什么都不画，只接点按。
    private var backdrop: some View {
        ZStack {
            if preview != nil {
                Rectangle().fill(.ultraThinMaterial).opacity(0.7)
                Color.black.opacity(scheme == .dark ? 0.34 : 0.2)
            }
            Color.black.opacity(0.001)
        }
        .opacity(shown || preview == nil ? 1 : 0)
        .ignoresSafeArea()
        .contentShape(.rect)
        .onTapGesture { leave(nil) }
        .gesture(DragGesture(minimumDistance: 12).onEnded { if $0.translation.height > 30 { leave(nil) } })
        .accessibilityHidden(true)
    }

    /// 从被按的那一格长大、浮起来。
    private func lifted(_ preview: AnyView, at frame: CGRect, area: CGRect, safe: CGRect) -> some View {
        let scale = frame.width / max(previewSize.width, 1)
        let start = reduceMotion ? 1 : min(max(anchor.width / max(frame.width, 1), 0.5), 0.96)
        let up = shown || reduceMotion
        return preview
            .clipShape(.rect(cornerRadius: 4))
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.rim, lineWidth: 0.5) }
            .fixedSize()
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { previewSize = $0 }
            // 淡出时整张一起淡，不露出里面几层纸的接缝。
            .compositingGroup()
            .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
            .scaleEffect(scale * (up ? 1 : start))
            .opacity(shown ? 1 : 0)
            .position(x: (up ? frame.midX : anchor.midX) - safe.minX, y: (up ? frame.midY : anchor.midY) - safe.minY)
            .allowsHitTesting(false)
            // 念出来的都在被按的那一行上读过了。
            .accessibilityHidden(true)
    }

    private func menu(_ place: PaperMenuPlacement, area: CGRect) -> some View {
        ZStack(alignment: .topLeading) {
            if let submenu {
                strip(submenu, back: { turn(to: nil) }, place, area: area).transition(.turn(from: .trailing))
            } else {
                strip(items, back: nil, place, area: area).transition(.turn(from: .leading))
            }
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { menuSize = $0 }
        // 别在明信片上的那条歪一点；从按钮出来的是正的。
        .rotationEffect(preview == nil ? .zero : place.pinned == .leading ? PaperMenuPlacement.tilt : -PaperMenuPlacement.tilt,
                        anchor: .init(x: place.pinned == .leading ? 0 : 1, y: place.origin.y))
        .allowsHitTesting(!leaving)
    }

    private func strip(_ items: [PaperMenuItem], back: (() -> Void)?, _ place: PaperMenuPlacement, area: CGRect) -> some View {
        let card = PaperMenuCard(items: items, back: back, phase: phase, upward: place.origin.y == 1) { item in
            if case .submenu(let children) = item.kind { turn(to: children) } else { leave(item) }
        }
        return ViewThatFits(in: .vertical) {
            card
            // 太高就在里面滚；两边留出影子的地方，不被裁掉。
            ScrollView { card.padding(.horizontal, 16) }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, -16)
        }
        .frame(maxHeight: area.height, alignment: .top)
        .fixedSize(horizontal: true, vertical: true)
    }

    private func turn(to children: [PaperMenuItem]?) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .snappy) { submenu = children }
    }

    /// 连点两下只算第一下。动作这时就做，票在一边撕走。
    private func leave(_ item: PaperMenuItem?) {
        guard !leaving else { return }
        withAnimation(.easeOut(duration: TicketMotion.leave)) { phase = .gone(torn: item?.id) }
        onChoose(item)
        Task {
            try? await Task.sleep(for: .seconds(TicketMotion.leave + 0.04))
            onGone()
        }
    }
}

extension AnyTransition {
    /// 整条绕竖边翻：进子菜单时原来的向左翻走，子项从右边翻进来。
    fileprivate static func turn(from edge: HorizontalEdge) -> AnyTransition {
        let side: CGFloat = edge == .leading ? -1 : 1
        return .modifier(active: Turn(amount: side), identity: Turn(amount: 0))
    }

    private struct Turn: ViewModifier {
        let amount: CGFloat
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        func body(content: Content) -> some View {
            content
                .rotation3DEffect(.degrees(reduceMotion ? 0 : amount * 75), axis: (0, 1, 0), anchor: amount < 0 ? .leading : .trailing, perspective: 0.5)
                .offset(x: reduceMotion ? 0 : amount * 60)
                .opacity(amount == 0 ? 1 : 0)
        }
    }
}

@Observable final class PaperMenuDismissals {
    var count = 0
}

// MARK: 窗口

/// 菜单的那层窗口：一次只开一个。
final class PaperMenus {
    static let shared = PaperMenus()

    private var window: PaperMenuWindow?
    private weak var previousKey: UIWindow?
    private var dismissals = PaperMenuDismissals()
    /// 键盘占的地方，屏幕坐标；没有键盘是空的。
    private var keyboard: CGRect = .zero

    var isOpen: Bool { window != nil }

    private init() {
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { note in
            let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
            MainActor.assumeIsolated {
                let bottom = PaperMenus.scene?.screen.bounds.maxY ?? 0
                PaperMenus.shared.keyboard = frame.minY < bottom ? frame : .zero
            }
        }
    }

    private static var scene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    func open(_ items: [PaperMenuItem], from anchor: CGRect, brand: Color, preview: AnyView? = nil, lift: AnyView? = nil,
              onChange: @escaping (Bool) -> Void = { _ in }) {
        guard window == nil, !items.isEmpty, let scene = Self.scene else { return }
        let source = scene.keyWindow ?? scene.windows.first
        // iPad 上窗口不一定贴着屏幕边：换成窗口自己的坐标。
        let keyboardTop = keyboard.height > 0 ? (source?.convert(keyboard, from: scene.screen.coordinateSpace) ?? keyboard).minY : .infinity
        let dismissals = PaperMenuDismissals()
        let window = PaperMenuWindow(windowScene: scene)
        let stage = PaperMenuStage(items: items, anchor: anchor, preview: preview, lift: lift, keyboardTop: keyboardTop, dismissals: dismissals) { [weak self] item in
            onChange(false)
            self?.chose(item)
        } onGone: { [weak self, weak window] in
            self?.gone(window)
        }
        let host = PaperMenuHost(rootView: AnyView(stage
            .environment(\.brand, brand)
            .tint(brand)
            .environment(\.locale, AppLanguage.current.locale)))
        host.statusBar = scene.statusBarManager?.statusBarStyle ?? .default
        host.view.backgroundColor = .clear
        window.overrideUserInterfaceStyle = source?.overrideUserInterfaceStyle ?? .unspecified
        window.windowLevel = .normal + 1
        window.rootViewController = host
        window.accessibilityViewIsModal = true
        window.isHidden = false
        // 键盘开着就不抢：一抢键盘会收起来。没有键盘时抢过来，外接键盘的 Esc 才收得到。
        if keyboardTop == .infinity {
            previousKey = source
            window.makeKey()
        }
        self.window = window
        self.dismissals = dismissals
        onChange(true)
    }

    func dismiss() { dismissals.count += 1 }

    private func chose(_ item: PaperMenuItem?) {
        guard let window else { return }
        // 收的那一下不挡底下的界面。
        window.passesTouches = true
        previousKey?.makeKey()
        previousKey = nil
        guard let item else { return }
        switch item.kind {
        case .action(let perform): perform()
        case .system: window.handsOff = true
        case .submenu, .divider: break
        }
    }

    private func gone(_ window: PaperMenuWindow?) {
        guard let window else { return }
        guard window.handsOff else { return close(window) }
        // 系统的面板（分享）从这层窗口上弹出：窗口等它收了再撤。卡已经看不见，也不挡点按。
        Task {
            for _ in 0..<50 where window.rootViewController?.presentedViewController == nil { try? await Task.sleep(for: .milliseconds(100)) }
            while window.rootViewController?.presentedViewController != nil { try? await Task.sleep(for: .milliseconds(200)) }
            close(window)
        }
        // 面板开着时别处的菜单照样能开。
        self.window = nil
    }

    private func close(_ window: PaperMenuWindow) {
        window.isHidden = true
        window.rootViewController = nil
        if self.window === window { self.window = nil }
    }
}

private final class PaperMenuWindow: UIWindow {
    /// 菜单在收，或只留着给系统的面板垫底：点按落到底下的界面上。
    var passesTouches = false
    var handsOff = false

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if passesTouches, rootViewController?.presentedViewController == nil { return nil }
        return super.hitTest(point, with: event)
    }
}

/// 状态栏的字色照底下的界面来：照片视图上是白的，菜单一开不能变黑。
private final class PaperMenuHost: UIHostingController<AnyView> {
    var statusBar: UIStatusBarStyle = .default
    override var preferredStatusBarStyle: UIStatusBarStyle { statusBar }
}
