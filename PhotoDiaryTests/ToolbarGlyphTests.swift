import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 导航栏上的图标浅色、深色都看得见：自己画的符号系统不会上色，没写颜色就是纯黑，深色下和按钮糊成一片。
@Suite(.serialized)
@MainActor
struct ToolbarGlyphTests {
    private struct Page {
        let name: String
        /// 每个按钮是不是主题色实心的（上面的图标是白的）。
        let solid: [Bool]
        let view: AnyView
    }

    private let pages = [
        Page(name: "日记", solid: [false], view: AnyView(NavigationStack { JournalView(mode: .constant(.list)) })),
        Page(name: "照片详情", solid: [false, false], view: AnyView(NavigationStack { EntryDetailView(id: "a") })),
        Page(name: "编辑器", solid: [false, true], view: AnyView(NavigationStack {
            EditorView(assetID: "a", mode: .append, existingCaption: "风很舒服", seed: "写了字") { _ in }
        })),
        Page(name: "设置", solid: [false], view: AnyView(SettingsView())),
        Page(name: "选日期", solid: [false, false], view: AnyView(DateRangeCalendar(initial: (DayStamp(date(2026, 10, 7)), DayStamp(date(2026, 10, 20)))) { _, _ in })),
        Page(name: "标签页", solid: [false], view: AnyView(NavigationStack { TagsView() })),
        // iPad 导航栏上的“+”。
        Page(name: "宽屏的加号", solid: [true], view: AnyView(NavigationStack { Color.canvas.toolbar { WideAddButton() } }.environment(\.isWide, true))),
    ]

    @Test(arguments: [UIUserInterfaceStyle.light, .dark]) func toolbarGlyphsStandOut(style: UIUserInterfaceStyle) async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "风很舒服 #旅行#\n— 2026.10.31", date: date(2026, 10, 31))
        let store = await startedStore(library)
        for page in pages {
            let host = try await Host(page.view.environment(store).environment(Router()).environment(Intelligence())
                .environment(\.brand, Color(hex: "#2F6690")).environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(300))
            defer { host.close() }
            host.window.overrideUserInterfaceStyle = style
            try await Task.sleep(for: .milliseconds(800))
            // 自己排的副标题也算工具栏里的一项，铺满整行；按钮只有一个图标那么宽。
            let buttons = host.barButtons.filter { $0.width < 80 }
            #expect(buttons.count == page.solid.count, "\(page.name)：\(host.barButtons)")
            let shot = host.shot()
            for (i, (button, solid)) in zip(buttons, page.solid).enumerated() {
                // 按钮正中图标那么大的一块，不碰玻璃的边。
                let inside = CGRect(x: button.midX - 11, y: button.midY - 11, width: 22, height: 22)
                if solid {
                    let white = shot.pixels(in: inside) { r, g, b in r > 220 && g > 220 && b > 220 }.count
                    #expect(white > 200, "\(page.name) 第 \(i + 1) 个：主题色按钮上的图标不是白的（\(white)）")
                } else {
                    let contrast = shot.contrast(in: inside)
                    #expect(contrast > 7, "\(page.name) 第 \(i + 1) 个：图标和按钮分不开（\(contrast)）")
                }
            }
        }
    }
}
