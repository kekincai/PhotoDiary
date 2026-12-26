import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 写日记的那张明信片背面：横格和行高对得齐，正文绕开邮票，工具条的按钮齐全，便笺弹层的动作和无障碍。
@Suite(.serialized)
@MainActor
struct EditorPageTests {
    /// 没有旁白、也没有界面测试连着时，SwiftUI 不建辅助功能树：和界面测试一样把自动化开关打开。
    init() {
        typealias Switch = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW), let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(symbol, to: Switch.self)(1)
    }

    // MARK: 横格

    /// 线距就是行高：中文、英文、夹着表情和加粗标签的行，排出来都正好隔一个线距，基线都在线的上面一点点。
    @Test func everyLineSitsOnItsRule() throws {
        let page = RuledPage()
        let text = "今天的晚霞\nHello, evening\n混着 mixed 的一行 #京都#\n👨‍👩‍👧 一起看\nさくら"
        let view = writingView(text, page: page, width: 366)
        let lines = Self.lines(of: view)
        #expect(lines.count == 5)
        for (row, line) in lines.enumerated() {
            #expect(abs(line.top - (RuledPage.top + CGFloat(row) * page.pitch)) < 0.1, "第 \(row) 行没有对在格子上 \(line)")
            #expect(abs(line.baseline - line.top - page.baseline) < 0.1, "第 \(row) 行的基线不在线上 \(line)")
        }
        #expect(page.rule - page.baseline > 0 && page.rule - page.baseline < 4)
        // 线画在每一行，路径里相邻两条正好隔一个线距。
        let ys = try ruleSegments(of: view).map(\.minY)
        #expect(ys.count > 5)
        #expect(zip(ys, ys.dropFirst()).allSatisfy { abs($1 - $0 - page.pitch) < 0.01 })
        #expect(abs(try #require(ys.first) - (RuledPage.top + page.rule)) < 0.5)
    }

    /// 字号大了，线距跟着大。
    @Test func pitchFollowsTextSize() {
        let sizes = [15, 19, 28, 48].map { RuledPage(font: .systemFont(ofSize: $0)) }
        #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $0.pitch < $1.pitch })
        for (size, page) in zip([15, 19, 28, 48] as [CGFloat], sizes) {
            #expect(page.pitch > UIFont.systemFont(ofSize: size).lineHeight)
            #expect(page.rule < page.pitch)
        }
    }

    // MARK: 绕开邮票

    /// 头几行在邮票左边就折行，往下恢复满宽；横线也一样短一截。
    @Test func textGoesAroundTheStamp() throws {
        let page = EditorStamp.page(), width: CGFloat = 366
        #expect(page.stamp.rows >= 2 && page.stamp.rows <= 4)
        let view = writingView(String(repeating: "雨", count: 120), page: page, width: width)
        let stampLeft = width - EditorStamp.reserved.width
        let lines = Self.lines(of: view)
        #expect(lines.count > page.stamp.rows + 1)
        for (row, line) in lines.enumerated() {
            if row < page.stamp.rows {
                #expect(line.right <= stampLeft + 0.5, "第 \(row) 行压到了邮票下面 \(line)")
            } else if row < lines.count - 1 {
                #expect(line.right > width - RuledPage.side - 20, "第 \(row) 行没有恢复满宽 \(line)")
            }
        }
        for (row, rule) in try ruleSegments(of: view).enumerated() {
            #expect(abs(rule.maxX - (row < page.stamp.rows ? stampLeft : width - RuledPage.side)) < 0.5, "第 \(row) 条线的右端不对")
        }
    }

    /// 前面有以前写的字：正文从它们后面开始，越过邮票那几行就不再绕。
    @Test func writingStartsBelowEarlierText() {
        var page = EditorStamp.page()
        page.earlier = 1
        #expect(page.notch(from: 1).rows == page.stamp.rows - 1)
        #expect(!page.exclusion(from: 1, width: 300).isEmpty)
        page.earlier = 6
        #expect(page.exclusion(from: 6, width: 300).isEmpty)
        let view = writingView(String(repeating: "雨", count: 60), page: page, width: 366)
        let first = Self.lines(of: view)[0]
        #expect(abs(first.top - (RuledPage.top + 6 * page.pitch)) < 0.1)
        #expect(first.right > 366 - RuledPage.side - 20)
    }

    /// 光标和字一样高、坐在线上，不顶到上一行。
    @Test func caretIsAsTallAsTheText() throws {
        let page = RuledPage(), view = writingView("第一行\n第二行", page: page, width: 366)
        for (row, offset) in [1, 6].enumerated() {
            let caret = view.caretRect(for: try #require(view.position(from: view.beginningOfDocument, offset: offset)))
            let top = RuledPage.top + CGFloat(row) * page.pitch
            #expect(caret.height < page.pitch * 0.85 && caret.height > RuledPage.size)
            #expect(caret.minY >= top && caret.maxY <= top + page.pitch, "第 \(row) 行的光标跑出了这一格 \(caret)")
        }
    }

    // MARK: 整页

    /// 追加感想：以前写的字在卡上，右上角有邮票，光标在它们下面；浅色下纸卡比页面亮，正文区里看得见一条条线。
    @Test func appendPageShowsEarlierTextAndStamp() async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "寺里的苔藓被雨淋得发亮。\n— 2026.10.31", date: date(2026, 10, 31))
        let store = await startedStore(library)
        var elements: [Element] = []
        let host = try await Host(NavigationStack { EditorView(assetID: "a", mode: .append, existingCaption: "", seed: nil) { _ in } }
            .environment(store).environment(Router()).environment(Intelligence()).environment(\.locale, AppLanguage.current.locale))
        defer { host.close() }
        elements = Element.all(in: host.window)
        let stamp = try #require(elements.first { $0.id == "editor.reference" }, "没有邮票")
        let earlier = try #require(elements.first { $0.id == "editor.earlier" }, "没有以前写的字")
        #expect(earlier.label.contains("寺里的苔藓"))
        #expect(stamp.frame.midX > host.safeMidX, "邮票不在右上角")
        #expect(stamp.frame.width > 50 && stamp.frame.height > 60)
        let text = try #require(Self.find(RuledTextView.self, in: host.window))
        let caret = text.convert(text.caretRect(for: text.endOfDocument), to: host.window)
        #expect(caret.minY >= earlier.frame.maxY - 1, "光标不在以前写的字下面")
        #expect(text.page.earlier >= 3)
    }

    /// 键盘上方的工具条：插入标签、标签、收起键盘、字数都在，从左到右排。
    @Test func barHasEveryButton() async throws {
        var tapped: [String] = []
        let bar = EditorBar(tags: ["京都", "旅行"], typing: true, editing: true, count: 30,
                            onHash: { tapped.append("#") }, onTag: { tapped.append($0) }, onDismiss: { tapped.append("收起") })
        let host = try await Host(VStack { Spacer(); bar }.environment(\.locale, AppLanguage.current.locale))
        defer { host.close() }
        let elements = Element.all(in: host.window)
        let wanted = [String(localized: "插入标签", bundle: .app, locale: .app), Spoken.tag("京都"), Spoken.tag("旅行"),
                      String(localized: "收起键盘", bundle: .app, locale: .app), String(localized: "\(30) 个字", bundle: .app, locale: .app)]
        let found = try wanted.map { label in try #require(elements.first { $0.label == label }, "没有“\(label)”") }
        #expect(zip(found, found.dropFirst()).allSatisfy { $0.frame.midX < $1.frame.midX }, "顺序不对")
        for button in [found[0], found[1], found[3]] {
            #expect(button.frame.height >= 43, "\(button.label) 太矮，不好点")
            _ = button.object.accessibilityActivate()
        }
        #expect(tapped == ["#", "京都", "收起"])
        // 两个图标都画出来了，墨色。
        let shot = host.shot()
        for button in [found[0], found[3]] {
            #expect(shot.darkest(in: button.frame.insetBy(dx: 8, dy: 8)).r < 60, "\(button.label) 的图标没画出来")
        }
    }

    // MARK: 便笺

    /// 点哪个就交出哪个，收好以后只交一次；旁白的“返回”等于留下。
    @Test func noteChoosesOnce() async throws {
        for (pick, expected) in [("放弃", "放弃"), ("继续写", "继续写"), (nil, "继续写")] as [(String?, String)] {
            var done: [String] = []
            let actions = [NoteAction.destructive("放弃") { done.append("放弃") }, .stay("继续写") { done.append("继续写") }]
            var chosen: [NoteAction?] = []
            let note = NoteDialog(title: Text("放弃这次修改？"), actions: actions) { chosen.append($0); $0?.perform() }
            let host = try await Host(note.environment(\.locale, AppLanguage(rawValue: "zh-Hans")?.locale ?? Locale(identifier: "zh-Hans")), settle: .milliseconds(700))
            defer { host.close() }
            let elements = Element.all(in: host.window)
            #expect(elements.contains { $0.label == "放弃这次修改？" && $0.object.accessibilityTraits.contains(.header) })
            if let pick {
                let button = try #require(elements.first { $0.label == pick }, "没有“\(pick)”")
                #expect(button.frame.height >= 44)
                _ = button.object.accessibilityActivate()
                _ = button.object.accessibilityActivate()
            } else {
                #expect(elements.contains { $0.object.accessibilityPerformEscape() }, "旁白的返回手势没有人接")
            }
            for _ in 0..<40 where chosen.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
            #expect(done == [expected] && chosen.count == 1, "\(pick ?? "返回")：\(done)")
        }
    }

    /// 挂在页面上：盖住整个窗口，点完收干净，绑定跟着关。
    @Test func notePresentsOverEverythingAndCleansUp() async throws {
        let state = Flag()
        let host = try await Host(NotePage(state: state).environment(\.locale, Locale(identifier: "zh-Hans")), settle: .milliseconds(300))
        defer { host.close() }
        state.on = true
        try await Task.sleep(for: .milliseconds(900))
        // 全量测试时机器忙，便笺上的按钮出来得慢：没读到就再等，最多三秒。
        func discard() -> Element? {
            host.window.rootViewController?.presentedViewController.flatMap { Element.all(in: $0.view).first { $0.label == "放弃" } }
        }
        for _ in 0..<60 where discard() == nil { try await Task.sleep(for: .milliseconds(50)) }
        let presented = try #require(host.window.rootViewController?.presentedViewController, "便笺没有弹出来")
        #expect(!(presented is UIAlertController))
        let button = try #require(discard())
        _ = button.object.accessibilityActivate()
        for _ in 0..<60 where state.discarded == 0 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(state.discarded == 1 && !state.on)
        #expect(host.window.rootViewController?.presentedViewController == nil, "动作做的时候便笺还没收走")
    }

    @Observable final class Flag { var on = false; var discarded = 0 }

    private struct NotePage: View {
        @Bindable var state: Flag
        var body: some View {
            Color.white.noteDialog("放弃这次修改？", isPresented: $state.on, actions: [.destructive("放弃") { state.discarded += 1 }, .stay("继续写")])
        }
    }

    // MARK: 工具

    private func writingView(_ text: String, page: RuledPage, width: CGFloat) -> RuledTextView {
        let view = RuledTextView(frame: CGRect(x: 0, y: 0, width: width, height: 600))
        view.textContainer.lineFragmentPadding = 0
        view.prepareLines()
        view.page = page
        view.text = text
        let controller = EditorController(text: text)
        controller.highlight(view)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        return view
    }

    struct Line { var top: CGFloat, baseline: CGFloat, right: CGFloat }

    /// 排出来的每一行，视图坐标。
    private static func lines(of view: UITextView) -> [Line] {
        guard let layout = view.textLayoutManager else { return [] }
        layout.ensureLayout(for: layout.documentRange)
        var out: [Line] = []
        let inset = view.textContainerInset
        layout.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
            for line in fragment.textLineFragments where line.characterRange.length > 0 {
                let origin = fragment.layoutFragmentFrame.origin, box = line.typographicBounds
                out.append(Line(top: inset.top + origin.y + box.minY, baseline: inset.top + origin.y + box.minY + line.glyphOrigin.y,
                                right: inset.left + origin.x + box.maxX))
            }
            return true
        }
        return out
    }

    /// 横格的每一条线，视图坐标。
    private func ruleSegments(of view: RuledTextView) throws -> [CGRect] {
        let layer = try #require(view.layer.sublayers?.compactMap { $0 as? CAShapeLayer }.first { $0.path != nil })
        var out: [CGRect] = [], start = CGPoint.zero
        layer.path?.applyWithBlock { element in
            let point = element.pointee.points[0]
            if element.pointee.type == .moveToPoint { start = point } else { out.append(CGRect(x: start.x, y: start.y, width: point.x - start.x, height: 0)) }
        }
        return out
    }

    private static func find<V: UIView>(_ type: V.Type, in view: UIView) -> V? {
        view as? V ?? view.subviews.lazy.compactMap { find(type, in: $0) }.first
    }

    /// 辅助功能树里的一项。
    struct Element {
        let object: NSObject
        let label: String
        let id: String?
        let frame: CGRect

        @MainActor static func all(in root: UIView) -> [Element] {
            var out: [Element] = [], seen: Set<ObjectIdentifier> = []
            func walk(_ object: NSObject) {
                guard seen.insert(ObjectIdentifier(object)).inserted, !object.accessibilityElementsHidden else { return }
                // SwiftUI 的节点有标识，但不声明遵循 UIAccessibilityIdentification。
                let key = "accessibilityIdentifier"
                let id = object.responds(to: Selector(key)) ? object.value(forKey: key) as? String : nil
                if let label = object.accessibilityLabel ?? id, !label.isEmpty { out.append(Element(object: object, label: label, id: id, frame: object.accessibilityFrame)) }
                (object.accessibilityElements as? [NSObject])?.forEach(walk)
                let count = object.accessibilityElementCount()
                if count != NSNotFound, count > 0 { (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }.forEach(walk) }
                (object as? UIView)?.subviews.forEach(walk)
            }
            walk(root)
            return out
        }
    }
}
