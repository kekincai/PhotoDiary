import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 便笺弹层挂在各处的样子：表单里、全屏封面里都盖住整个窗口、左右居中；改名带输入框；一张接一张。
@Suite(.serialized)
@MainActor
struct NoteDialogTests {
    private typealias Element = EditorPageTests.Element

    init() { _ = EditorPageTests() }

    @Observable final class Box {
        var on = false
        var sheet = false
        var cover = false
        var second = false
        var text = "咖啡"
        var done: [String] = []
    }

    private func top(_ host: Host) -> UIViewController? {
        var current = host.window.rootViewController?.presentedViewController
        while let next = current?.presentedViewController { current = next }
        return current
    }

    private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<80 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
    }

    /// 从表单、全屏封面里弹出来，也是盖住整个窗口，不缩在表单里。
    @Test(arguments: [true, false]) func coversWindowFromInsidePresentations(sheet: Bool) async throws {
        struct Page: View {
            @Bindable var box: Box
            var body: some View {
                Color.white
                    .sheet(isPresented: $box.sheet) { inner }
                    .fullScreenCover(isPresented: $box.cover) { inner }
            }
            private var inner: some View {
                Color.yellow.noteDialog("重建索引？", isPresented: $box.on, actions: [.stay("取消"), .primary("重新读取") { box.done.append("重新读取") }])
            }
        }
        let box = Box()
        let host = try await Host(Page(box: box), settle: .milliseconds(300))
        defer { host.close() }
        if sheet { box.sheet = true } else { box.cover = true }
        try await Task.sleep(for: .milliseconds(1200))
        let holder = try #require(top(host))
        box.on = true
        try await wait { top(host) !== holder }
        try await Task.sleep(for: .milliseconds(700))
        let note = try #require(top(host))
        try #require(note !== holder, "便笺没有弹出来")
        #expect(note.view.convert(note.view.bounds, to: nil).size == host.window.bounds.size, "便笺没有盖住整个窗口")
        let stay = try #require(Element.all(in: note.view).first { $0.label == "取消" })
        let act = try #require(Element.all(in: note.view).first { $0.label == "重新读取" })
        #expect(abs(stay.frame.union(act.frame).midX - host.safeMidX) < 1, "便笺没有居中")
        _ = act.object.accessibilityActivate()
        try await wait { !box.done.isEmpty }
        #expect(box.done == ["重新读取"] && !box.on)
        #expect(top(host) === holder, "底下的界面跟着关掉了")
    }

    /// 改名：打开就能打字，原来的名字在框里，清除键清空后收起；空名字确定，接着弹出下一张说原因。
    @Test func renameFieldClearsAndChains() async throws {
        struct Page: View {
            @Bindable var box: Box
            var body: some View {
                Color.white
                    .noteDialog("改名为", isPresented: .constant(box.on), field: NoteField(prompt: "标签名", text: $box.text), actions: [
                        .stay("取消") { box.on = false },
                        .primary("确定") {
                            box.on = false
                            box.done.append(box.text)
                            if box.text.isEmpty { box.second = true }
                        },
                    ])
                    .noteDialog("没有完成", isPresented: $box.second, actions: [.stay("好")])
            }
        }
        let box = Box()
        let host = try await Host(Page(box: box).environment(\.locale, Locale(identifier: "zh-Hans")), settle: .milliseconds(300))
        defer { host.close() }
        host.window.makeKey()
        box.on = true
        try await wait { top(host).flatMap { Self.field(in: $0.view) }?.isFirstResponder == true }
        try await Task.sleep(for: .milliseconds(500))
        let note = try #require(top(host))
        let field = try #require(Self.field(in: note.view), "便笺里没有输入框")
        #expect(field.isFirstResponder && field.text == "咖啡")
        let clear = try #require(Element.all(in: note.view).first { $0.label == "清除" }, "没有清除键")
        #expect(clear.frame.width >= 44 && clear.frame.height >= 44)
        _ = clear.object.accessibilityActivate()
        try await wait { box.text.isEmpty && field.text?.isEmpty == true }
        #expect(box.text.isEmpty && field.isFirstResponder, "清空后键盘收掉了")
        try await Task.sleep(for: .milliseconds(200))
        #expect(!Element.all(in: note.view).contains { $0.label == "清除" }, "空的还留着清除键")
        _ = try #require(Element.all(in: note.view).first { $0.label == "确定" }).object.accessibilityActivate()
        try await wait { top(host).map { Element.all(in: $0.view).contains { $0.label == "没有完成" } } == true }
        #expect(box.done == [""])
        let next = try #require(top(host), "没有接着说原因")
        _ = try #require(Element.all(in: next.view).first { $0.label == "好" }).object.accessibilityActivate()
        try await wait { !box.second && top(host) == nil }
        #expect(!box.second && top(host) == nil)
    }

    /// 表单收起的同一刻说出错（系统照片选择器没给标识）：等表单走完，便笺照样出来。
    @Test func waitsForClosingSheet() async throws {
        struct Page: View {
            @Bindable var box: Box
            var body: some View {
                Color.white
                    .sheet(isPresented: $box.sheet) { Color.yellow }
                    .noteDialog("打不开", isPresented: $box.on, actions: [.stay("好")])
            }
        }
        let box = Box()
        let host = try await Host(Page(box: box), settle: .milliseconds(300))
        defer { host.close() }
        box.sheet = true
        try await Task.sleep(for: .milliseconds(1200))
        #expect(top(host) != nil)
        box.sheet = false
        box.on = true
        try await wait { top(host).map { Element.all(in: $0.view).contains { $0.label == "打不开" } } == true }
        #expect(top(host).map { Element.all(in: $0.view).contains { $0.label == "打不开" } } == true, "表单收起后便笺没有出来")
    }

    /// 输入框是一条纸：里面是纸卡的颜色，四边一道墨线，清除键画得出来；深色也一样分得清。
    @Test(arguments: [false, true]) func paperFieldDrawsInBothSchemes(dark: Bool) async throws {
        let field = HStack(spacing: 0) {
            Color.clear
            PaperClearButton {}
        }
        .frame(width: 240, height: 54)
        .paperField(cornerRadius: 12)
        .padding(20)
        let host = try await Host(ZStack(alignment: .topLeading) { Color.canvas; field }.ignoresSafeArea().environment(\.colorScheme, dark ? .dark : .light))
        defer { host.close() }
        host.window.overrideUserInterfaceStyle = dark ? .dark : .light
        try await Task.sleep(for: .milliseconds(300))
        let shot = host.shot()
        let paper = shot.contrast(in: CGRect(x: 60, y: 30, width: 60, height: 30))
        #expect(paper < 1.02, "纸面不干净：\(paper)")
        // 左边那道线，上下居中的一段。
        #expect(shot.contrast(in: CGRect(x: 16, y: 40, width: 10, height: 12)) > 1.4, "没有墨线的边")
        let key = shot.contrast(in: CGRect(x: 216, y: 25, width: 44, height: 44))
        #expect(key > 6, "清除键看不清：\(key)")
    }

    /// 默认的那个粗体：写明了 primary，“取消”就让成一般粗细。
    @Test func primaryTakesTheEmphasis() async throws {
        func ink(_ actions: [NoteAction]) async throws -> Int {
            let host = try await Host(NoteDialog(title: Text("改名为"), actions: actions) { _ in }, settle: .milliseconds(900))
            defer { host.close() }
            let stay = try #require(Element.all(in: host.window).first { $0.label == "取消" })
            return host.shot().pixels(in: stay.frame.insetBy(dx: 4, dy: 4)) { r, g, b in r + g + b < 300 }.count
        }
        let alone = try await ink([.plain("确定") {}, .stay("取消")])
        let beside = try await ink([.primary("确定") {}, .stay("取消")])
        #expect(alone > beside, "有了默认的动作，“取消”还是粗体（\(alone) / \(beside)）")
    }

    private static func field(in view: UIView) -> UITextField? {
        view as? UITextField ?? view.subviews.lazy.compactMap { field(in: $0) }.first
    }
}
