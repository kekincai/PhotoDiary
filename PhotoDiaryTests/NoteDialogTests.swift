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
        var fault: String?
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
        // 机器忙的时候挂上去的那一下会晚些停稳，停稳了再量。
        func middle() -> CGFloat? {
            let frames = Element.all(in: note.view).filter { ["取消", "重新读取"].contains($0.label) }.map(\.frame)
            return frames.count == 2 ? frames[0].union(frames[1]).midX : nil
        }
        try await wait { middle().map { abs($0 - host.safeMidX) < 1 } == true }
        #expect(middle().map { abs($0 - host.safeMidX) < 1 } == true, "便笺没有居中：\(middle() ?? -1)，安全区正中 \(host.safeMidX)")
        let act = try #require(Element.all(in: note.view).first { $0.label == "重新读取" })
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

    /// 出错的便笺（`errorNote`）：原因一来就弹出“没有完成”和原因，点“好”收起，原因也清掉，下次同样的错还会再弹。
    @Test func errorNoteShowsTheReasonAndClears() async throws {
        struct Page: View {
            @Bindable var box: Box
            var body: some View { Color.white.errorNote($box.fault) }
        }
        let box = Box()
        let host = try await Host(Page(box: box).environment(\.locale, Locale(identifier: "zh-Hans")), settle: .milliseconds(300))
        defer { host.close() }
        #expect(top(host) == nil)
        for _ in 0..<2 {
            box.fault = "照片库不让写"
            try await wait { top(host).map { Element.all(in: $0.view).contains { $0.label == "好" } } == true }
            let note = try #require(top(host), "便笺没有弹出来")
            let labels = Element.all(in: note.view).map(\.label)
            #expect(labels.contains { $0.contains("没有完成") } && labels.contains { $0.contains("照片库不让写") }, "\(labels)")
            _ = try #require(Element.all(in: note.view).first { $0.label == "好" }).object.accessibilityActivate()
            try await wait { box.fault == nil && top(host) == nil }
            #expect(box.fault == nil && top(host) == nil)
        }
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

    // MARK: 通知单

    private static let brand = Color(hex: "#2F6690")
    private let isGreen: (Int, Int, Int) -> Bool = { r, g, b in g > r + 60 && g > b + 60 }
    private let isBrand: (Int, Int, Int) -> Bool = { r, g, b in abs(r - 0x2F) < 14 && abs(g - 0x66) < 14 && abs(b - 0x90) < 14 }
    private let isWhite: (Int, Int, Int) -> Bool = { r, g, b in r > 250 && g > 250 && b > 250 }
    private let isRed: (Int, Int, Int) -> Bool = { r, g, b in r > 220 && g < 110 && b < 110 }

    /// 离屏画一张单据，垫一块绿：该透的地方就是绿。单据宽 304，四周 10 点。
    private struct Picture {
        static let margin: CGFloat = 10
        let bytes: [UInt8], width: Int, size: CGSize

        func count(_ rect: CGRect, where match: (Int, Int, Int) -> Bool) -> Int {
            var n = 0
            for y in Int(((rect.minY + Self.margin) * 3).rounded())..<Int(((rect.maxY + Self.margin) * 3).rounded()) {
                for x in Int(((rect.minX + Self.margin) * 3).rounded())..<Int(((rect.maxX + Self.margin) * 3).rounded()) {
                    let i = (y * width + x) * 4
                    if i >= 0, i + 2 < bytes.count, match(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2])) { n += 1 }
                }
            }
            return n
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat = 1, where match: (Int, Int, Int) -> Bool) -> Int {
            count(CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side), where: match)
        }
    }

    private func card(_ title: String, message: String? = nil, field: String? = nil, actions: [NoteAction], torn: UUID? = nil, progress: Double = 0) -> some View {
        NoteSlipCard(title: Text(verbatim: title), message: message.map { Text(verbatim: $0) }, actions: actions, hasField: field != nil, torn: torn, progress: progress) {
            if let field {
                // 离屏画不出 UIKit 的输入框，用一行字代替；纸是同一张。
                HStack(spacing: 0) {
                    Text(verbatim: field).font(.diary(17)).frame(maxWidth: .infinity, alignment: .leading)
                    PaperClearButton {}
                }
                .padding(.leading, 12).frame(minHeight: 44).paperField(cornerRadius: 4)
            }
        } onChoose: { _ in }
        .frame(width: NoteSlip.maxWidth)
    }

    private func picture(_ view: some View) throws -> Picture {
        let renderer = ImageRenderer(content: view.padding(Picture.margin).background(Color(red: 0, green: 0.8, blue: 0))
            .environment(\.brand, Self.brand).environment(\.colorScheme, .light))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width,
                       size: CGSize(width: CGFloat(image.width) / 3 - Picture.margin * 2, height: CGFloat(image.height) / 3 - Picture.margin * 2))
    }

    /// 装订孔、撕线两头的缺口、撕线碰头的齿孔都是真的空的；撕线就在票根的上边。
    @Test func slipIsReallyPunchedAndTorn() throws {
        let slip = try picture(card("改名为", actions: [.stay("取消"), .primary("确定") {}]))
        let width = NoteSlip.maxWidth, tear = slip.size.height - 52
        for hole in NoteSlip.holes(width: width) {
            #expect(slip.box(hole.x, hole.y + 0.6, 3, where: isGreen) >= 75, "装订孔没有镂空")
            #expect(slip.box(hole.x + 5.5, hole.y, 1, where: isGreen) == 0, "孔外面没有补强圈")
        }
        for x in [0.8, width - 1.2] { #expect(slip.box(x, tear, 1, where: isGreen) >= 7, "撕线那头没有缺口：\(x)") }
        #expect(slip.box(width / 2, tear, 1, where: isGreen) >= 7, "两道撕线碰头的地方没有齿孔")
        for x in [0.8, width - 1.2] { #expect(slip.box(x, tear - 12, 1, where: isGreen) == 0) }
        // 撕线是一段一段的：沿着它走，深浅交替。
        let dark = slip.count(CGRect(x: 10, y: tear - 0.34, width: 120, height: 0.34)) { r, g, b in r + g + b < 520 }
        #expect((100...260).contains(dark), "撕线不是点划：\(dark)")
        #expect(slip.count(CGRect(x: 10, y: tear - 8, width: 120, height: 5)) { r, g, b in r + g + b < 520 } == 0)
    }

    /// 主动作那截平涂主题色，取消是白纸；不能撤销的是淡红底、红框，不填满。
    @Test func stubsTakeTheirColors() throws {
        let slip = try picture(card("改名为", actions: [.stay("取消"), .primary("确定") {}]))
        let y = slip.size.height - 52
        let left = CGRect(x: 6, y: y + 6, width: 140, height: 40), right = CGRect(x: 158, y: y + 6, width: 140, height: 40), area = 140 * 40 * 9
        #expect(slip.count(right, where: isBrand) > area * 8 / 10, "主动作不是主题色")
        #expect(slip.count(left, where: isBrand) == 0 && slip.count(left, where: isWhite) > area * 8 / 10, "取消不是纸色")
        let risky = try picture(card("放弃这次修改？", actions: [.destructive("放弃") {}, .stay("继续写")]))
        let stub = CGRect(x: 2, y: risky.size.height - 50, width: 148, height: 48)
        let red = risky.count(stub, where: isRed)
        #expect(red > 600 && red < 148 * 48 * 9 / 4, "不能撤销的那截：\(red)")
        #expect(risky.count(CGRect(x: 158, y: risky.size.height - 50, width: 140, height: 46), where: isRed) == 0)
        // 朱红只给印，不给按钮。
        #expect(risky.count(CGRect(origin: .zero, size: risky.size)) { r, g, b in abs(r - 0xE2) < 6 && abs(g - 0x45) < 6 && abs(b - 0x2F) < 6 } < 12)
    }

    /// 深色下“取消”那截：纸比正文亮半档；外沿和压暗的屏幕、撕线和两边的纸，对比都够 3:1。
    @Test func darkCancelStubStandsOut() {
        let traits = UITraitCollection(userInterfaceStyle: .dark)
        func rgb(_ color: Color) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
            var c = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
            UIColor(color).resolvedColor(with: traits).getRed(&c.0, green: &c.1, blue: &c.2, alpha: &c.3)
            return c
        }
        func light(_ top: Color, over: Color? = nil) -> CGFloat {
            let t = rgb(top), b = over.map(rgb) ?? t
            func part(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
                let v = x * t.3 + y * (1 - t.3)
                return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * part(t.0, b.0) + 0.7152 * part(t.1, b.1) + 0.0722 * part(t.2, b.2)
        }
        func ratio(_ a: CGFloat, _ b: CGFloat) -> CGFloat { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
        let body = NoteSlip.inks(.plain, brand: Self.brand, dark: true, high: false)
        for kind in [NoteAction.Kind.stay, .plain] {
            let stub = NoteSlip.stub(kind, size: CGSize(width: 152, height: 52), tears: .top, pressed: false, brand: Self.brand, dark: true, high: false, scale: 3).inks
            // 屏幕上能有的最亮的底：卡片，再压一层 0.25 的黑。
            for behind in [Color.canvas, .paperCard] {
                let dim = light(.black.opacity(0.25), over: behind)
                #expect(ratio(light(stub.edge), dim) > 3, "外沿和背景 \(ratio(light(stub.edge), dim))")
                #expect(ratio(light(stub.paper), dim) > 1.4, "纸和背景 \(ratio(light(stub.paper), dim))")
                #expect(ratio(light(body.edge), dim) > 3)
            }
            #expect(light(stub.paper) > light(body.paper) * 1.3, "没有比正文亮")
            #expect(ratio(light(stub.tear, over: stub.paper), light(stub.paper)) > 3 && ratio(light(body.tear, over: body.paper), light(body.paper)) > 3, "撕线看不清")
            #expect(ratio(light(stub.ink), light(stub.paper)) > 7)
        }
    }

    /// 每一行字下面一道填写线，横到纸边；没有消息就没有。
    @Test func messageSitsOnRuledLines() throws {
        /// 右边空着的那一条里，一行一行数浅灰的线（内框偏蓝，不算）。
        func rules(_ slip: Picture) -> Int {
            (0..<Int((slip.size.height - 56) * 3)).filter { row in
                slip.count(CGRect(x: 250, y: CGFloat(row) / 3, width: 30, height: 1.0 / 3)) { r, g, b in (200...225).contains(r) && b > r && b - r < 10 } == 90
            }.count
        }
        let actions: [NoteAction] = [.stay("好")]
        let none = rules(try picture(card("没有完成", actions: actions)))
        let one = rules(try picture(card("没有完成", message: "标签不能为空", actions: actions)))
        let three = rules(try picture(card("没有完成", message: "一\n二\n三", actions: actions)))
        #expect(none == 0)
        // 表头带下沿那道细线也算在里面。
        #expect(one == 2 && three == 4, "填写线 \(one - 1)、\(three - 1) 道")
        #expect(NoteSlip.rules([20.1, 47.5], scale: 3).allSatisfy { abs($0 * 3 - ($0 * 3).rounded()) < 0.001 }, "线没有落在整像素上")
    }

    /// 两个短的并排；三个一行一个；名字太长也一行一个，不截断。
    @Test func stubsStackWhenManyOrLong() throws {
        func height(_ actions: [NoteAction]) throws -> CGFloat { try picture(card("重建索引？", actions: actions)).size.height }
        let two = try height([.stay("取消"), .primary("确定") {}])
        #expect(try height([.stay("好")]) == two)
        #expect(try height([.stay("取消"), .plain("合并") {}, .primary("确定") {}]) == two + 104)
        #expect(try height([.stay("Cancel"), .primary("Rescan the entire photo library") {}]) == two + 52)
    }

    /// 出现不超过 0.3 秒、收走不超过 0.22 秒；先撕票根，单据再走。“减少动态效果”时角度、位移都是零，只淡入淡出。
    @Test func motionSettlesAndRespectsReduceMotion() {
        #expect(NoteMotion.hangTime <= 0.3 && NoteMotion.leaveTime <= 0.22)
        #expect(NoteMotion.hang(0, still: false).shift.height < -20 && NoteMotion.hang(0, still: false).angle > 1)
        #expect(NoteMotion.hang(1, still: false) == NotePose())
        #expect(abs(NoteMotion.hang(0.98, still: false).angle) < 0.1, "停下来那一刻跳了一下")
        #expect((1..<20).contains { NoteMotion.hang(Double($0) / 20, still: false).angle < -0.2 }, "没有荡过去")
        let id = NoteMotion.tearShare
        #expect(NoteMotion.leave(id, still: false) == NotePose() && NoteMotion.tear(id, still: false, stacked: false).opacity == 0, "票根没撕完单据就走了")
        #expect(NoteMotion.leave(1, still: false).shift.height < 0 && NoteMotion.leave(1, still: false, down: true).shift.height > 0)
        for t in [0, 0.3, 0.7, 1] {
            for pose in [NoteMotion.hang(t, still: true), NoteMotion.leave(t, still: true), NoteMotion.tear(t, still: true, stacked: true), NoteMotion.tear(t, still: true, stacked: false)] {
                #expect(pose.angle == 0 && pose.shift == .zero)
            }
        }
    }

    /// 样张写到 build/ideas/slips（工程目录在才写）。
    @Test func samples() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "build/ideas/slips")
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        func save(_ name: String, dark: Bool, scale: CGFloat = 3, _ view: some View) throws {
            // 弹出来时背后是压暗了 0.25 的纸色。
            let renderer = ImageRenderer(content: view.padding(24).background { Color.canvas; Color.black.opacity(0.25) }
                .environment(\.brand, Color.brand(hex: "#2F6690")).environment(\.colorScheme, dark ? .dark : .light).environment(\.displayScale, 3))
            renderer.scale = scale
            try UIImage(cgImage: #require(renderer.cgImage)).pngData()?.write(to: folder.appending(path: "\(name)\(dark ? "-dark" : "-light").png"))
        }
        let pair: [NoteAction] = [.stay("取消"), .primary("确定") {}]
        let delete = "日记写在这张照片的说明里，删除照片后日记也会一起删除。照片会移到“最近删除”。"
        for dark in [false, true] {
            try save("note-all", dark: dark, HStack(alignment: .top, spacing: 24) {
                VStack(spacing: 24) {
                    card("通知未允许", actions: [.stay("取消"), .primary("打开设置") {}])
                    card("没有完成", message: "标签不能为空、不能包含 # 或换行，最多 20 个字。", actions: [.stay("好")])
                    card("放弃这次修改？", actions: [.destructive("放弃") {}, .stay("继续写")])
                }
                VStack(spacing: 24) {
                    card("“旅行”改名为", message: "会修改所有相关照片的说明，并同步照片关键词。", field: "旅行", actions: pair)
                    card("删除这张照片？", message: delete, actions: [.destructive("删除照片和日记") {}, .stay("取消")])
                }
                VStack(spacing: 24) {
                    card("合并这两个标签？", message: "没有完成", actions: [.primary("合并") {}, .plain("只改这一个") {}, .stay("取消")])
                    card("Rebuild Index?", actions: [.stay("Cancel"), .primary("Rescan the Entire Photo Library") {}])
                }
            })
            try save("note-closeup", dark: dark, scale: 12, card("删除这张照片？", message: "照片会移到“最近删除”。", actions: [.destructive("删除") {}, .stay("取消")]))
            try save("note-closeup-primary", dark: dark, scale: 12, card("通知未允许", actions: [.stay("取消"), .primary("打开设置") {}]))
            try save("motion-hang", dark: dark, LazyVGrid(columns: Array(repeating: GridItem(.fixed(NoteSlip.maxWidth), spacing: 20), count: 4), spacing: 0) {
                ForEach(0..<8) { i in
                    card("“旅行”改名为", message: "会修改所有相关照片的说明。", actions: pair)
                        .modifier(NoteMove(progress: Double(i) / 7, anchorY: NoteSlip.holeY) { NoteMotion.hang($0, still: false) }).padding(.top, 40)
                }
            })
            try save("motion-tear", dark: dark, LazyVGrid(columns: Array(repeating: GridItem(.fixed(NoteSlip.maxWidth), spacing: 20), count: 4), spacing: 0) {
                ForEach(0..<8) { i in
                    card("“旅行”改名为", message: "会修改所有相关照片的说明。", actions: pair, torn: pair[1].id, progress: Double(i) / 7)
                        .modifier(NoteMove(progress: Double(i) / 7) { NoteMotion.leave($0, still: false) }).padding(.vertical, 40)
                }
            })
        }
    }

    private static func field(in view: UIView) -> UITextField? {
        view as? UITextField ?? view.subviews.lazy.compactMap { field(in: $0) }.first
    }
}
