import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 分段的连票、顶栏的纸钮、查询单：形状、选中、按下、票根都画得对；换了自画的返回按钮，系统的返回手势还在。
@Suite(.serialized)
@MainActor
struct PaperChromeTests {
    private static let brand = Color(hex: "#2F6690")
    private static let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "build/ideas/chrome")

    private struct Picture {
        let bytes: [UInt8], width: Int, height: Int
        func rgb(_ x: CGFloat, _ y: CGFloat) -> (r: Int, g: Int, b: Int) {
            let i = (Int(y * 3) * width + Int(x * 3)) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
        /// 垫在底下的绿：没有纸的地方。
        func empty(_ x: CGFloat, _ y: CGFloat) -> Bool { let c = rgb(x, y); return c.g > c.r + 60 && c.g > c.b + 60 }
    }

    private func picture(_ view: some View, dark: Bool = false) throws -> Picture {
        let renderer = ImageRenderer(content: view.background(Color(red: 0, green: 0.8, blue: 0))
            .environment(\.brand, Self.brand).environment(\.colorScheme, dark ? .dark : .light))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width, height: image.height)
    }

    // MARK: 形状

    /// 挨着别的格的一边上下各咬掉一口，头尾是圆角，中间是实的。
    @Test func tornSidesAreNotched() {
        let cut = TicketPiece.cell(CGSize(width: 100, height: 58), first: true, last: false).outline()
        for y in [1.0, 57.0] {
            #expect(!cut.contains(CGPoint(x: 99, y: y)), "撕线那一边没有缺口")
            #expect(!cut.contains(CGPoint(x: 1, y: y)), "头上那一边没有圆角")
            #expect(cut.contains(CGPoint(x: 100 - TicketTear.notch - 1, y: y)), "缺口咬得太大")
        }
        #expect(cut.contains(CGPoint(x: 99, y: 29)))
        // 圆弧是算出来的，差一点零头不算。
        let box = cut.boundingRect
        #expect(abs(box.minX) < 0.01 && abs(box.minY) < 0.01 && abs(box.maxX - 100) < 0.01 && abs(box.maxY - 58) < 0.01, "\(box)")
    }

    /// 只描纸边的那道线不能从票面中间穿过去（四种头尾都看）。
    @Test(arguments: [true, false], [true, false]) func edgeLineStaysOnTheEdge(first: Bool, last: Bool) {
        let size = CGSize(width: 100, height: 58)
        let line = TicketPiece.cell(size, first: first, last: last).outline(inset: 0.17, open: true).strokedPath(StrokeStyle(lineWidth: 0.6))
        for x in stride(from: 12.0, to: 90, by: 1) {
            for y in stride(from: 6.0, to: 53, by: 0.25) where line.contains(CGPoint(x: x, y: y)) {
                Issue.record("(\(x), \(y)) 有一道线"); return
            }
        }
        // 撕线那一边不描。
        #expect(line.contains(CGPoint(x: 0.17, y: 29)) == first)
        #expect(line.contains(CGPoint(x: 99.83, y: 29)) == last)
        #expect(line.contains(CGPoint(x: 50, y: 0.17)) && line.contains(CGPoint(x: 50, y: 57.83)))
    }

    /// 选中的一格是水色，抬高两点，底下露出深一点的纸边；没选中的贴着台面。
    @Test(arguments: [false, true]) func selectedCellIsLiftedAndTinted(dark: Bool) throws {
        func cell(_ selected: Bool, _ pressed: Bool) throws -> Picture {
            try picture(TicketCell(selected: selected, pressed: pressed) { Color.clear.frame(width: 80, height: 40) }.padding(10), dark: dark)
        }
        let on = try cell(true, false), off = try cell(false, false), down = try cell(false, true)
        #expect(!on.empty(50, 8.6), "选中的格没有抬起来")
        #expect(off.empty(50, 8.6))
        #expect(down.empty(50, 10.3) && !down.empty(50, 50.5), "按下没有沉下去")
        let tint = on.rgb(50, 30), paper = off.rgb(50, 30)
        #expect(tint.b - tint.r > paper.b - paper.r + 15, "选中的格没有水色：\(tint) \(paper)")
        let under = on.rgb(50, 49.2)
        #expect(abs(under.r - tint.r) > 25, "抬起来以后底下没有露出纸边：\(under) \(tint)")
    }

    /// 纸钮下沿有一道厚度，按下就没有了；主动作平涂主题色，图标用白的。
    @Test func discLosesThicknessWhenPressed() throws {
        func disc(primary: Bool = false, pressed: Bool = false) throws -> Picture {
            try picture(PaperDisc(primary: primary, pressed: pressed) { Color.clear })
        }
        let up = try disc(), down = try disc(pressed: true), stamp = try disc(primary: true)
        #expect(up.rgb(22, 42.5).r < 160, "下沿没有厚度：\(up.rgb(22, 42.5))")
        #expect(down.rgb(22, 40).r > 220)
        #expect(up.empty(1, 1), "圆外面不该有纸")
        let filled = stamp.rgb(22, 22)
        #expect(abs(filled.r - 0x2F) < 6 && abs(filled.b - 0x90) < 6, "主动作不是主题色：\(filled)")
    }

    /// 查询单：有几截票根就有几道撕线；正在填时框和填写线换成主题色。
    @Test func slipDrawsStubsAndFocus() {
        func marks(_ leading: CGFloat?, _ trailing: CGFloat?, focused: Bool = false) -> [TagDrawing.Mark] {
            SlipDrawing(leading: leading, trailing: trailing, ruled: true, focused: focused, inks: PaperInks(brand: Self.brand, dark: false, high: false), pixel: 1 / 3)
                .marks(in: CGSize(width: 300, height: 50))
        }
        #expect(marks(nil, nil).filter { $0.name == "tear" }.isEmpty)
        #expect(marks(50, nil).filter { $0.name == "tear" }.count == 1)
        #expect(marks(50, 44).filter { $0.name == "tear" }.count == 2)
        let calm = marks(50, nil), busy = marks(50, nil, focused: true)
        for name in ["frame", "rule"] {
            #expect(calm.first { $0.name == name }?.color != busy.first { $0.name == name }?.color, "\(name) 正在填时没有变色")
        }
        // 填写线不穿过票根。
        let rule = busy.first { $0.name == "rule" }?.path.boundingRect
        #expect(rule.map { $0.minX > 50 && $0.maxX < 300 } == true)
    }

    // MARK: 返回手势

    /// 藏了系统的返回按钮，UIKit 会把返回手势关掉；用纸钮返回的页面要重新打开。没标的页面（编辑器）不动。
    @Test(arguments: [true, false]) func swipeBackSurvivesPaperButton(paper: Bool) async throws {
        struct Page: View {
            let paper: Bool
            @State private var path = [1]
            var body: some View {
                NavigationStack(path: $path) {
                    Text("首页").navigationDestination(for: Int.self) { _ in
                        if paper { Text("里面").paperBackButton() } else { Text("里面").navigationBarBackButtonHidden() }
                    }
                }
            }
        }
        let host = try await Host(Page(paper: paper).environment(\.brand, Self.brand), settle: .milliseconds(800))
        defer { host.close() }
        let stack = try #require(host.navigation)
        #expect(stack.viewControllers.count == 2)
        #expect(stack.interactivePopGestureRecognizer?.delegate is SwipeBackDelegate == paper)
        if paper {
            #expect(stack.interactivePopGestureRecognizer?.isEnabled == true, "左边沿滑不回去")
            #expect(stack.interactiveContentPopGestureRecognizer?.isEnabled == true, "内容上滑不回去")
        }
    }

    // MARK: 样张

    /// 三件东西的样张写到 build/ideas/chrome（目录在才写）：原大和四倍各一张。
    @Test(arguments: [false, true]) func samples(dark: Bool) throws {
        guard FileManager.default.fileExists(atPath: Self.folder.path) else { return }
        let shade = dark ? "dark" : "light"
        func save(_ view: some View, _ name: String) throws {
            for scale in [3.0, 12.0] {
                let renderer = ImageRenderer(content: view.padding(16).background(Color.canvas)
                    .environment(Router()).environment(\.brand, Self.brand).environment(\.colorScheme, dark ? .dark : .light)
                    .environment(\.displayScale, 3).environment(\.locale, AppLanguage.current.locale))
                renderer.scale = scale
                let image = try #require(renderer.uiImage?.pngData())
                try image.write(to: Self.folder.appending(path: "\(name)-\(shade)\(scale > 3 ? "@4x" : "").png"))
            }
        }
        try save(HStack(spacing: 24) {
            ForEach([false, true], id: \.self) { pressed in
                TicketCell(selected: true, pressed: pressed, first: true, last: false) { Text("选中").font(.caption2).frame(width: 90, height: 58) }
                TicketCell(selected: false, pressed: pressed, first: false, last: true) { Text("平常").font(.caption2).frame(width: 90, height: 58) }
            }
        }, "segments")
        try save(VStack(spacing: 10) {
            ForEach([false, true], id: \.self) { pressed in
                HStack(spacing: 10) {
                    ForEach(["back", "xmark", "more", "edit"], id: \.self) { name in
                        PaperDisc(pressed: pressed) { GlyphIcon("返回", name) }
                    }
                    PaperDisc(primary: true, pressed: pressed) { GlyphIcon("完成", "checkmark", color: .white) }
                }
            }
        }, "buttons")
        func slip(_ text: String, focused: Bool) -> some View {
            HStack(spacing: 0) {
                Image("glyph.search").symbolRenderingMode(.palette).foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
                    .font(.system(size: 20, weight: .medium)).frame(width: 50, height: 50)
                Text(text.isEmpty ? "日记内容、地点、#标签#" : text).foregroundStyle(text.isEmpty ? Color.meta : .ink).padding(.leading, 12)
                Spacer(minLength: 0)
                if !text.isEmpty { PaperClearButton {} }
            }
            .frame(width: 358, height: 50)
            .background {
                PaperCanvas(drawing: SlipDrawing(leading: 50, trailing: text.isEmpty ? nil : 44, ruled: true, focused: focused,
                                                 inks: PaperInks(brand: Self.brand, dark: dark, high: false), pixel: 1 / 3))
            }
        }
        try save(VStack(spacing: 14) { slip("", focused: false); slip("", focused: true); slip("京都", focused: true) }, "slip")
    }
}
