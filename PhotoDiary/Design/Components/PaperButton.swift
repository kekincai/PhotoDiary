import SwiftUI
import UIKit

// 顶栏上的按钮：一枚圆纸片，代替系统的玻璃圆底。按下沉一点，下沿的厚度看不见了；主动作（完成）平涂主题色，里面多一道细环，和“+”一样是盖下去就算数的。

/// 圆的纸钮。`primary` 能点时平涂主题色，不能点时还是一枚纸片。图标的颜色由 `GlyphIcon` 自己给。
struct PaperDiscStyle: ButtonStyle {
    var primary = false
    /// 圆的直径；点按区不小于 44。
    var diameter: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        PaperDisc(primary: primary, pressed: configuration.isPressed, diameter: diameter) { configuration.label }
    }
}

struct PaperDisc<Label: View>: View {
    var primary = false
    var pressed = false
    var diameter: CGFloat = 40
    @ViewBuilder let label: Label
    @Environment(\.isEnabled) private var enabled
    @Paper private var paper

    var body: some View {
        let filled = primary && enabled, side = max(44, diameter + thickness * 2)
        label
            .offset(y: pressed ? thickness : 0)
            .frame(width: side, height: side)
            .background {
                PaperCanvas(drawing: DiscDrawing(diameter: diameter, thickness: thickness, pressed: pressed,
                                                 ring: filled ? (diameter * 0.075).rounded() : nil, inks: paper(filled: filled), pixel: paper.pixel))
                    .equatable()
            }
            .contentShape(.circle)
            .animation(pressed ? nil : .ticket, value: pressed)
    }

    /// 小的一点厚，大的“+”厚一点。
    private var thickness: CGFloat { diameter > 50 ? 1.5 : 1 }
}

extension ButtonStyle where Self == PaperDiscStyle {
    /// 圆的纸钮。
    static var paperDisc: PaperDiscStyle { PaperDiscStyle() }
    /// 主动作：平涂主题色。
    static var paperStamp: PaperDiscStyle { PaperDiscStyle(primary: true) }
}

/// 一张能按的单子：图标加字的按钮（“追加感想”“合并 2 个标签”）。`primary` 平涂主题色。
struct PaperSlipStyle: ButtonStyle {
    var primary = false
    var height: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, primary: primary, height: height) }

    private struct Face: View {
        let configuration: Configuration
        let primary: Bool
        let height: CGFloat
        @Environment(\.isEnabled) private var enabled
        @Paper private var paper

        var body: some View {
            let inks = paper(filled: primary && enabled), down = configuration.isPressed
            configuration.label
                .foregroundStyle(enabled ? inks.ink : Color.meta)
                .frame(minHeight: height)
                .background { PaperCanvas(drawing: SlipDrawing(radius: 8, inks: inks, pixel: paper.pixel)).equatable() }
                .contentShape(.rect)
                .offset(y: down ? 1 : 0)
                .animation(down ? nil : .ticket, value: down)
        }
    }
}

// MARK: 放进工具栏

/// 工具栏里的一枚纸钮：去掉系统垫在底下的玻璃，按钮画成圆纸片。里面放 `Button("…", glyph:)` 或 `PaperMenuButton`。
struct PaperToolbarItem<Content: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    let primary: Bool
    let content: Content

    init(placement: ToolbarItemPlacement, primary: Bool = false, @ViewBuilder content: () -> Content) {
        self.placement = placement
        self.primary = primary
        self.content = content()
    }

    var body: some ToolbarContent {
        ToolbarItem(placement: placement) { content.buttonStyle(PaperDiscStyle(primary: primary)) }
            .sharedBackgroundVisibility(.hidden)
            // 顶栏窄的时候（iPhone Duo 右边窄一条），标题让位，按钮不收进系统的“…”：返回钮收进去就找不到了。
            .visibilityPriority(.high)
    }
}

// MARK: 返回

extension View {
    /// 推入的页面：返回按钮换成纸钮。系统的返回手势（从左边沿、从内容上往右滑）照样能用。
    /// `open`：标签页里推入的页面顶上没有条（`openTop()`）；设置里推入的还是一条纸。
    func paperBackButton(open: Bool = false) -> some View { modifier(PaperBack(open: open)) }
}

extension View {
    /// 弹出来的单子（设置、选日期）顶栏是一条纸：内容滚到底下时露出平的纸色和下沿一道细线，不是系统的模糊。
    /// `line`：下面自己还有一条吸顶的（搜索框、星期行）时，线由那一条画。`paper`：铺到屏幕顶上的照片不垫纸。
    /// 不用 toolbarBackground、toolbarBackgroundVisibility：它们会把标题的墨色一起换回系统的黑。
    func paperBar(line: Bool = true, paper: Bool = true) -> some View {
        modifier(PaperBar(line: line, paper: paper))
    }
}

private struct PaperBar: ViewModifier {
    let line: Bool, paper: Bool
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectHidden(true, for: .top)
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top > 4
            } action: { _, now in
                scrolled = now
            }
            .overlay(alignment: .top) {
                Rectangle().fill(line ? Color.hairline : .clear).frame(height: 0.5)
                    .background { Color.canvas.padding(.top, -400) }
                    .opacity(paper && scrolled ? 1 : 0)
                    .animation(.easeOut(duration: 0.12), value: scrolled)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

private struct PaperBack: ViewModifier {
    let open: Bool
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        Group { if open { content.openTop() } else { content.paperBar() } }
            .navigationBarBackButtonHidden()
            .toolbar {
                PaperToolbarItem(placement: .topBarLeading) {
                    Button("返回", glyph: "back") { dismiss() }
                        // 和系统的返回按钮同名：界面测试按它找。
                        .accessibilityIdentifier("BackButton")
                }
            }
            .background { SwipeBack().frame(width: 0, height: 0).accessibilityHidden(true) }
    }
}

/// 藏了系统的返回按钮，UIKit 就连返回手势一起停了（两个手势都关掉）。这里把它们重新打开，之后 UIKit 再关也跟着打开；
/// 问原来的代理之前，先当返回按钮没有藏。
/// 其余的判断（横向滚动里不抢、转场中不响应）还是系统自己的。只管标了自己是纸钮返回的页面，编辑器藏返回按钮是为了不让滑走。
private struct SwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Marker { Marker() }
    func updateUIViewController(_ controller: Marker, context: Context) {}

    final class Marker: UIViewController {
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            mark()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            mark()
        }

        private func mark() {
            guard let stack = navigationController else { return }
            var page: UIViewController = self
            while let parent = page.parent, parent !== stack { page = parent }
            SwipeBackDelegate.attach(to: stack).add(page)
        }
    }
}

final class SwipeBackDelegate: NSObject, UIGestureRecognizerDelegate {
    /// 用纸钮返回的页面。
    let pages = NSHashTable<UIViewController>.weakObjects()
    private weak var stack: UINavigationController?
    private weak var edge: UIGestureRecognizerDelegate?
    private weak var content: UIGestureRecognizerDelegate?
    private nonisolated(unsafe) static var key = 0

    static func attach(to stack: UINavigationController) -> SwipeBackDelegate {
        if let known = objc_getAssociatedObject(stack, &key) as? SwipeBackDelegate {
            known.hook()
            return known
        }
        let delegate = SwipeBackDelegate()
        delegate.stack = stack
        objc_setAssociatedObject(stack, &key, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        delegate.hook()
        return delegate
    }

    private var watching: [NSKeyValueObservation] = []

    private var isOurs: Bool {
        guard let stack, stack.viewControllers.count > 1, let top = stack.topViewController else { return false }
        return pages.contains(top)
    }

    func add(_ page: UIViewController) {
        pages.add(page)
        enable()
    }

    private func enable() {
        guard isOurs, let stack else { return }
        for gesture in [stack.interactivePopGestureRecognizer, stack.interactiveContentPopGestureRecognizer].compactMap({ $0 }) where !gesture.isEnabled {
            gesture.isEnabled = true
        }
    }

    private func hook() {
        if watching.isEmpty {
            watching = [stack?.interactivePopGestureRecognizer, stack?.interactiveContentPopGestureRecognizer].compactMap { gesture in
                // 手势只在主线程上改。
                gesture?.observe(\.isEnabled) { [weak self] _, _ in MainActor.assumeIsolated { self?.enable() } }
            }
        }
        if let gesture = stack?.interactivePopGestureRecognizer, gesture.delegate !== self { edge = gesture.delegate; gesture.delegate = self }
        if let gesture = stack?.interactiveContentPopGestureRecognizer, gesture.delegate !== self { content = gesture.delegate; gesture.delegate = self }
    }

    private func original(_ gesture: UIGestureRecognizer) -> UIGestureRecognizerDelegate? {
        gesture === stack?.interactivePopGestureRecognizer ? edge : content
    }

    /// 当前页是不是归我们管：是就先把“藏了返回按钮”放下，问完再放回去。
    private func asIfShown<T>(_ ask: () -> T) -> T {
        guard isOurs, let top = stack?.topViewController, top.navigationItem.hidesBackButton else { return ask() }
        top.navigationItem.hidesBackButton = false
        defer { top.navigationItem.hidesBackButton = true }
        return ask()
    }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let stack, stack.viewControllers.count > 1 else { return false }
        return asIfShown { original(gesture)?.gestureRecognizerShouldBegin?(gesture) ?? true }
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        asIfShown { original(gesture)?.gestureRecognizer?(gesture, shouldReceive: touch) ?? true }
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
        asIfShown { original(gesture)?.gestureRecognizer?(gesture, shouldReceive: press) ?? true }
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive event: UIEvent) -> Bool {
        asIfShown { original(gesture)?.gestureRecognizer?(gesture, shouldReceive: event) ?? true }
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        original(gesture)?.gestureRecognizer?(gesture, shouldRecognizeSimultaneouslyWith: other) ?? false
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
        original(gesture)?.gestureRecognizer?(gesture, shouldRequireFailureOf: other) ?? false
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        original(gesture)?.gestureRecognizer?(gesture, shouldBeRequiredToFailBy: other) ?? false
    }
}
