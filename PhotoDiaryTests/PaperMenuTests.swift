import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 自绘的弹出菜单：摆在哪儿、每一种行画成什么样、子菜单、窗口的开和收。
@Suite(.serialized)
@MainActor
struct PaperMenuTests {
    /// SwiftUI 平时不建辅助功能树：和界面测试一样把自动化开关打开。
    init() {
        typealias Switch = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW), let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(symbol, to: Switch.self)(1)
    }

    private static let brand = Color(hex: "#2F6690")
    private func isBrand(_ r: Int, _ g: Int, _ b: Int) -> Bool { abs(r - 0x2F) < 14 && abs(g - 0x66) < 14 && abs(b - 0x90) < 14 }
    private func isRed(_ r: Int, _ g: Int, _ b: Int) -> Bool { r > 220 && g < 110 && b < 110 }

    // MARK: 位置

    private let area = CGRect(x: 8, y: 60, width: 374, height: 740)
    private let menu = CGSize(width: 200, height: 150)

    @Test func opensBelowTheButtonAlignedToItsSide() {
        let trailing = PaperMenuPlacement.button(CGRect(x: 330, y: 64, width: 44, height: 44), menu: menu, in: area)
        #expect(trailing.menu == CGRect(x: 174, y: 114, width: 200, height: 150))
        #expect(trailing.origin.y == 0)
        #expect(trailing.origin.x > 0.8, "从右上角长出来")
        let leading = PaperMenuPlacement.button(CGRect(x: 20, y: 300, width: 44, height: 44), menu: menu, in: area)
        #expect(leading.menu.minX == 20)
        #expect(leading.origin.x < 0.2)
    }

    @Test func opensAboveWhenThereIsNoRoomBelow() {
        let button = CGRect(x: 330, y: 720, width: 44, height: 44)
        let place = PaperMenuPlacement.button(button, menu: menu, in: area)
        #expect(place.menu.maxY == button.minY - PaperMenuPlacement.gap)
        #expect(place.origin.y == 1)
        // 键盘占掉下半屏：可用的地方矮了，也往上开。
        let typing = CGRect(x: 8, y: 60, width: 374, height: 400)
        let above = PaperMenuPlacement.button(CGRect(x: 20, y: 380, width: 44, height: 44), menu: menu, in: typing)
        #expect(above.menu.maxY < 380)
        #expect(typing.contains(above.menu))
    }

    /// 不管按钮在哪、菜单多大，都整个留在屏幕里；iPad 上贴着按钮，不去屏幕中间。
    @Test func menuAlwaysStaysInside() {
        for size in [menu, CGSize(width: 280, height: 700), CGSize(width: 280, height: 2000)] {
            for x in stride(from: -20.0, through: 400, by: 30) {
                for y in stride(from: 0.0, through: 860, by: 40) {
                    let place = PaperMenuPlacement.button(CGRect(x: x, y: y, width: 44, height: 44), menu: size, in: area)
                    #expect(area.contains(place.menu), "\(size) @ \(x),\(y)：\(place.menu)")
                }
            }
        }
        let pad = CGRect(x: 8, y: 32, width: 1008, height: 1300)
        let place = PaperMenuPlacement.button(CGRect(x: 960, y: 40, width: 44, height: 44), menu: menu, in: pad)
        #expect(place.menu.maxX == 1004)
        #expect(place.menu.minY == 90)
    }

    @Test func contextMenuSitsUnderOrOverThePreview() throws {
        let card = CGSize(width: 320, height: 300)
        let top = PaperMenuPlacement.context(CGRect(x: 16, y: 100, width: 358, height: 280), preview: card, menu: menu, in: area)
        var preview = try #require(top.preview)
        #expect(preview.size == card)
        #expect(top.menu.minY == preview.maxY - PaperMenuPlacement.overlap)
        #expect(top.menu.minX == preview.minX)

        let bottom = PaperMenuPlacement.context(CGRect(x: 16, y: 480, width: 358, height: 300), preview: card, menu: menu, in: area)
        preview = try #require(bottom.preview)
        #expect(bottom.menu.maxY == preview.minY + PaperMenuPlacement.overlap)
        #expect(bottom.origin.y == 1)
        // 右半边的小格子也一样：左边对齐明信片。
        let cell = PaperMenuPlacement.context(CGRect(x: 260, y: 200, width: 120, height: 120), preview: card, menu: menu, in: area)
        #expect(cell.menu.minX == cell.preview?.minX)
    }

    /// 预览很高、菜单很长、横屏：缩小或并排，两样都在屏幕里，票条只压住明信片的边。
    @Test func menuOnlyCatchesTheEdgeOfThePreview() throws {
        let landscape = CGRect(x: 60, y: 8, width: 730, height: 350)
        for area in [area, landscape, CGRect(x: 8, y: 32, width: 1008, height: 1300)] {
            for preview in [CGSize(width: 320, height: 240), CGSize(width: 320, height: 620), CGSize(width: 170, height: 150)] {
                for size in [menu, CGSize(width: 280, height: 330)] {
                    for (dx, dy) in [(0.0, 0.0), (0.5, 0.5), (1, 1), (0, 1), (1, 0)] {
                        let anchor = CGRect(x: area.minX + dx * (area.width - 120), y: area.minY + dy * (area.height - 120), width: 120, height: 120)
                        let place = PaperMenuPlacement.context(anchor, preview: preview, menu: size, in: area)
                        let card = try #require(place.preview)
                        let room = area.insetBy(dx: -0.5, dy: -0.5)
                        #expect(room.contains(place.menu) && room.contains(card), "\(area) \(preview) \(size)：\(place)")
                        let lap = card.intersection(place.menu)
                        #expect(lap.isNull || min(lap.width, lap.height) <= PaperMenuPlacement.overlap + 0.5, "\(area) \(preview) \(size)：\(place)")
                        #expect(abs(card.width / card.height - preview.width / preview.height) < 0.01, "预览变形了")
                    }
                }
            }
        }
    }

    // MARK: 票

    private func card(_ items: [PaperMenuItem], back: Bool = false) -> some View {
        PaperMenuCard(items: items, back: back ? {} : nil) { _ in }
            .environment(\.brand, Self.brand).environment(\.locale, Locale(identifier: "zh-Hans"))
    }

    private func height(_ view: some View, size: DynamicTypeSize = .large) -> CGSize {
        UIHostingController(rootView: view.dynamicTypeSize(size)).sizeThatFits(in: CGSize(width: 1000, height: 10_000))
    }

    /// 在分隔处剪开，空的不要；不能撤销的总是自己一条。
    @Test func stripsAreCutAtDividersAndAroundDestructive() {
        let groups = PaperMenuItem.groups([.divider, .action("编辑") {}, .action("分享") {}, .divider, .divider, .action("改名") {}, .divider])
        #expect(groups.map(\.count) == [2, 1])
        let danger = PaperMenuItem.groups([.action("编辑") {}, .action("删除照片…", destructive: true) {}, .action("改名") {}])
        #expect(danger.map(\.count) == [1, 1, 1])
    }

    /// 一张票高 52，连着的不留缝，剪开的隔 8；宽度夹在 212 和 280 之间；字长、字号大就折行，票跟着长高。
    @Test func ticketsKeepTheirMeasure() {
        let two = height(card([.action("编辑", glyph: "edit") {}, .action("分享", glyph: "share") {}]))
        #expect(two == CGSize(width: 212, height: 104))
        let cut = height(card([.action("编辑", glyph: "edit") {}, .divider, .action("分享", glyph: "share") {}]))
        #expect(cut.height == 112)
        let long = height(card([.action("这一项的名字特别特别长一行一定放不下要折成两行", glyph: "edit") {}]))
        #expect(long.width == 280)
        #expect(long.height > 58)
        let big = height(card([.action("删除照片…", glyph: "trash", destructive: true) {}]), size: .accessibility3)
        #expect(big.height > 64, "大字号下票没有长高：\(big)")
        #expect(big.width <= 280)
    }

    /// 垫一块绿：孔是真的镂空，就透出绿来。
    private static let size = CGSize(width: 212, height: 52)
    private func isGreen(_ r: Int, _ g: Int, _ b: Int) -> Bool { g > r + 60 && g > b + 60 }
    private func isTone(_ r: Int, _ g: Int, _ b: Int) -> Bool { abs(r - 0x5C) < 10 && abs(g - 0x9C) < 10 && abs(b - 0xCB) < 10 }
    private func isPaper(_ r: Int, _ g: Int, _ b: Int) -> Bool { r > 250 && g > 250 && b > 248 }
    /// 票条左上角在 (20, 20)。
    private func shot(_ items: [PaperMenuItem], back: Bool = false) async throws -> Shot {
        try await Shot(card(items, back: back).padding(20).background(Color(red: 0, green: 0.8, blue: 0)).environment(\.colorScheme, .light), size: 300)
    }
    private func box(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat = 1) -> CGRect { CGRect(x: 20 + x - side / 2, y: 20 + y - side / 2, width: side, height: side) }

    /// 齿孔、票间的撕线、票根的竖撕线：孔心取样都是背后的颜色，孔与孔之间是票。
    @Test func perforationsAreCutThrough() async throws {
        let shot = try await shot([.action("编辑", glyph: "edit") {}, .action("分享", glyph: "share") {}])
        func holes(_ length: CGFloat, _ radius: CGFloat, _ pitch: CGFloat) -> [CGFloat] {
            let count = max(2, Int((length / (radius * pitch)).rounded()))
            return (0..<count).map { length * (CGFloat($0) + 0.5) / CGFloat(count) }
        }
        let tears = holes(212, TicketShape.hole, 4.2), teeth = holes(52, TicketShape.tooth, 3.2), stubs = holes(52, TicketShape.hole, 4.2)
        for x in tears.dropFirst().dropLast() { #expect(shot.pixels(in: box(x, 52), where: isGreen).count > 5, "撕线 \(x) 没有透") }
        for (a, b) in zip(tears, tears.dropFirst()) where abs((a + b) / 2 - 52) > 4 {
            #expect(shot.pixels(in: box((a + b) / 2, 52), where: isGreen).isEmpty, "两孔之间断开了")
        }
        for y in teeth {
            #expect(shot.pixels(in: box(0.8, y), where: isGreen).count > 5, "左边齿孔 \(y) 没有透")
            #expect(shot.pixels(in: box(211.2, y), where: isGreen).count > 5, "右边齿孔 \(y) 没有透")
        }
        for y in stubs { #expect(shot.pixels(in: box(52, y), where: isGreen).count > 5, "票根撕线 \(y) 没有透") }
    }

    /// 票根是一整块水色，票面是纸；两条之间断开，露出背后。
    @Test func stubIsToneAndStripsAreApart() async throws {
        let shot = try await shot([.action("编辑", glyph: "edit") {}, .divider, .action("分享", glyph: "share") {}])
        for y in [8.0, 44, 68, 104] as [CGFloat] {
            #expect(shot.pixels(in: box(10, y, 4), where: isTone).count > 100, "票根不是水色")
            #expect(shot.pixels(in: box(140, y, 4), where: isPaper).count > 100, "票面不是纸色")
        }
        #expect(shot.pixels(in: box(106, 56, 2)) { r, g, b in isGreen(r, g, b) }.count > 30, "两条票没有断开")
    }

    @Test func destructiveTicketIsPrintedInRed() async throws {
        let shot = try await shot([.action("拷贝文字", glyph: "trash", destructive: true) {}])
        #expect(shot.pixels(in: box(26, 26, 26), where: isRed).count > 60, "图标不是红的")
        #expect(shot.pixels(in: box(100, 26, 26), where: isRed).count > 60, "文字不是红的")
        // 框的上、下、右三边，离票边 4 点。
        for (x, y) in [(180, 4.4), (120, 47.6), (207.6, 20)] as [(CGFloat, CGFloat)] {
            #expect(shot.pixels(in: box(x, y, 2)) { r, g, b in r > 200 && g < 190 && b < 190 }.count > 4, "没有红框 \(x),\(y)")
        }
        #expect(shot.pixels(in: box(10, 8, 4), where: isTone).isEmpty, "危险项的票根不该是水色")
        let plain = try await self.shot([.action("拷贝文字", glyph: "doc") {}])
        #expect(plain.pixels(in: CGRect(x: 72, y: 20, width: 160, height: 52), where: isRed).isEmpty)
    }

    /// 选中的票右边剪了一个口，真的透；旁边一个主题色的点。
    @Test func selectedTicketIsPunched() async throws {
        let mouth = box(209, 26, 4)
        let on = try await shot([.action("拷贝文字", glyph: "doc", selected: true) {}])
        #expect(on.pixels(in: mouth, where: isGreen).count > 100, "检票口没有透")
        #expect(on.pixels(in: box(190, 26, 12), where: isBrand).count > 100, "没有主题色的点")
        let off = try await shot([.action("拷贝文字", glyph: "doc", selected: false) {}])
        #expect(off.pixels(in: box(207, 26, 3), where: isGreen).isEmpty)
        #expect(off.pixels(in: box(190, 26, 12), where: isBrand).isEmpty)
    }

    /// 禁用的票根不上色，整张淡下去。
    @Test func disabledTicketIsFaintAndUncoloured() async throws {
        let shot = try await shot([.action("拷贝文字", glyph: "doc", enabled: false) {}])
        #expect(shot.pixels(in: CGRect(x: 22, y: 22, width: 190, height: 48), where: isTone).isEmpty)
        #expect(shot.darkest(in: CGRect(x: 80, y: 30, width: 90, height: 32)).r > 100, "字没有变淡")
    }

    // MARK: 台面

    /// 每项是按钮，念的就是上面的字；勾选、禁用带上相应的特征。点子菜单换成子项，点“返回”换回来，都不收；点普通的一项只算一次。
    @Test func rowsReadAsButtonsAndSubmenuTurnsInPlace() async throws {
        var chosen: [LocalizedStringKey?] = []
        let items: [PaperMenuItem] = [
            .action("编辑", glyph: "edit", identifier: "menu.edit") {},
            .action("深色", selected: true) {},
            .action("分享", glyph: "share", enabled: false) {},
            .divider,
            .submenu("标签", glyph: "tag", items: [.action("改名", glyph: "pencil") {}]),
        ]
        let stage = PaperMenuStage(items: items, anchor: CGRect(x: 300, y: 100, width: 44, height: 44)) { chosen.append($0?.title) } onGone: {}
        let host = try await Host(stage.environment(\.locale, AppLanguage.current.locale))
        defer { host.close() }
        func row(_ name: String) -> EditorPageTests.Element? {
            let label = String(localized: String.LocalizationValue(name), bundle: .app, locale: .app)
            return EditorPageTests.Element.all(in: host.window).first { $0.label == label && $0.object.accessibilityTraits.contains(.button) }
        }
        let edit = try #require(row("编辑"))
        #expect(edit.id == "menu.edit")
        #expect(edit.frame.height >= 44)
        #expect(!edit.object.accessibilityTraits.contains(.selected))
        #expect(row("深色")?.object.accessibilityTraits.contains(.selected) == true)
        #expect(row("分享")?.object.accessibilityTraits.contains(.notEnabled) == true)
        #expect(row("返回") == nil)

        #expect(try #require(row("标签")).object.accessibilityActivate())
        try await Task.sleep(for: .milliseconds(600))
        #expect(row("改名") != nil)
        #expect(row("编辑") == nil, "子菜单没有换掉原来的几项")
        #expect(try #require(row("返回")).object.accessibilityActivate())
        try await Task.sleep(for: .milliseconds(600))
        #expect(chosen.isEmpty, "翻子菜单不该收起")

        let again = try #require(row("编辑"))
        _ = again.object.accessibilityActivate()
        _ = again.object.accessibilityActivate()
        try await Task.sleep(for: .milliseconds(300))
        #expect(chosen.count == 1 && chosen.first == .some("编辑"))
    }

    // MARK: 窗口

    private var scene: UIWindowScene? { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first }
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<50 where !condition() { try await Task.sleep(for: .milliseconds(60)) }
    }

    /// 开着时多一层窗口，盖在最上面；收了就撤掉。空菜单不开，开着时不会叠第二个。
    @Test func menuOpensInItsOwnWindowAndLeaves() async throws {
        let menus = PaperMenus.shared
        try await waitUntil { !menus.isOpen }
        let before = try #require(scene).windows.count
        menus.open([], from: .zero, brand: Self.brand)
        #expect(!menus.isOpen)
        menus.open([.action("编辑") {}], from: CGRect(x: 300, y: 80, width: 44, height: 44), brand: Self.brand)
        #expect(menus.isOpen)
        menus.open([.action("分享") {}], from: .zero, brand: Self.brand)
        #expect(scene?.windows.count == before + 1)
        try await Task.sleep(for: .milliseconds(500))
        menus.dismiss()
        try await waitUntil { !menus.isOpen }
        #expect(!menus.isOpen, "收不起来")
    }

    /// 刚出来还没摆好就被收：也要撤干净，不能留一层看不见的窗口挡着点按。
    @Test func dismissingRightAwayStillCleansUp() async throws {
        let menus = PaperMenus.shared
        try await waitUntil { !menus.isOpen }
        menus.open([.action("编辑") {}], from: .zero, brand: Self.brand, preview: AnyView(Color.red.frame(width: 100, height: 100)))
        try await Task.sleep(for: .milliseconds(30))
        menus.dismiss()
        try await waitUntil { !menus.isOpen }
        #expect(!menus.isOpen)
    }
}
