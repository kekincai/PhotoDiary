import Photos
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 零散的纸件：主按钮、文字按钮、小纸条、进度条。取样的像素都是平涂的颜色，没有玻璃和模糊。
@Suite(.serialized)
@MainActor
struct PaperPiecesTests {
    private static let brand = Color(hex: "#2F6690")
    private static let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "build/ideas/leftovers")

    init() { AccessibilityTree.build() }

    private struct Picture {
        let bytes: [UInt8], width: Int, height: Int
        var size: CGSize { CGSize(width: CGFloat(width) / 3, height: CGFloat(height) / 3) }
        func rgb(_ x: CGFloat, _ y: CGFloat) -> [Int] {
            let i = (Int(y * 3) * width + Int(x * 3)) * 4
            return (0..<3).map { Int(bytes[i + $0]) }
        }
        /// 一块地方里有几种颜色。
        func colors(_ rect: CGRect) -> Set<[Int]> {
            var out: Set<[Int]> = []
            for y in stride(from: rect.minY, to: rect.maxY, by: 1 / 3.0) { for x in stride(from: rect.minX, to: rect.maxX, by: 1 / 3.0) { out.insert(rgb(x, y)) } }
            return out
        }
    }

    private func picture(_ view: some View, on ground: some View = Color(red: 0, green: 0.8, blue: 0), dark: Bool = false) throws -> Picture {
        let renderer = ImageRenderer(content: view.background { ground }
            .environment(\.brand, Self.brand).environment(\.colorScheme, dark ? .dark : .light).environment(\.displayScale, 3)
            .environment(\.locale, AppLanguage.current.locale))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width, height: image.height)
    }

    private func rgb(_ color: Color, dark: Bool = false) -> [Int] {
        var c = (CGFloat(0), CGFloat(0), CGFloat(0))
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light)).getRed(&c.0, green: &c.1, blue: &c.2, alpha: nil)
        return [c.0, c.1, c.2].map { Int(($0 * 255).rounded()) }
    }

    private func close(_ a: [Int], _ b: [Int], _ tolerance: Int = 4) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) <= tolerance } }

    private func inks(filled: Bool = false, dark: Bool = false) -> PaperInks { PaperInks(brand: Self.brand, dark: dark, high: false, filled: filled) }

    // MARK: 主按钮

    /// 平涂主题色，离边三点一圈白印框，右沿、下沿有厚度。
    @Test(arguments: [false, true]) func primaryButtonHasFrameAndThickness(dark: Bool) throws {
        let ink = inks(filled: true, dark: dark)
        let shot = try picture(Button {} label: { Color.clear.frame(width: 200, height: 54) }.buttonStyle(.paperPrimary), dark: dark)
        let ground = rgb(ink.paper, dark: dark)
        #expect(close(shot.rgb(100, 27), ground), "不是平涂主题色：\(shot.rgb(100, 27)) \(ground)")
        #expect(shot.colors(CGRect(x: 40, y: 15, width: 120, height: 24)).count == 1, "中间不是平涂的")
        #expect(close(shot.rgb(100, 53.5), rgb(ink.side, dark: dark)), "下沿没有厚度")
        #expect(close(shot.rgb(199.5, 27), rgb(ink.side, dark: dark)), "右沿没有厚度")
        // 白 30% 压在主题色上。
        let frame = ground.map { $0 + Int(Double(255 - $0) * 0.3) }
        let line = stride(from: 2.0, to: 5, by: 1 / 3).map { shot.rgb(100, $0) }
        #expect(line.contains { close($0, frame, 6) }, "没有印框：\(line)")
        #expect(shot.rgb(0.2, 0.2)[1] > 180, "角不是圆的")
    }

    /// 按下去：纸沉一点，盖住下沿的厚度；白纸的那种印的是主题色的框、墨色的字。
    @Test func primaryButtonSinksWhenPressed() {
        func box(_ name: String, pressed: Bool) -> CGRect {
            PlateDrawing(pressed: pressed, inks: inks(filled: true), pixel: 1 / 3).marks(in: CGSize(width: 200, height: 54)).first { $0.name == name }!.path.boundingRect
        }
        #expect(abs(box("paper", pressed: true).minY - box("paper", pressed: false).minY - 1) < 0.01)
        #expect(abs(box("paper", pressed: true).maxY - box("side", pressed: true).maxY) < 0.01, "按下还看得见厚度")
        #expect(box("side", pressed: false).maxY > box("paper", pressed: false).maxY + 0.9)
    }

    /// 压在深色封面上的白纸按钮：纸是亮的，字的对比度够。
    @Test func whitePlateReadsOnDarkCover() throws {
        let shot = try picture(Button {} label: { Color.clear.frame(width: 120, height: 52) }.buttonStyle(PaperPrimaryStyle(filled: false)).environment(\.colorScheme, .light),
                               on: Color.black, dark: true)
        #expect(shot.rgb(60, 26).allSatisfy { $0 > 225 }, "纸不是白的：\(shot.rgb(60, 26))")
        #expect(contrast(shot.rgb(60, 26), rgb(.ink)) > 7)
    }

    // MARK: 文字按钮

    /// 字下面一道主题色的细线，和字一样宽。
    @Test func textButtonIsUnderlined() throws {
        let shot = try picture(Button {} label: { Color.clear.frame(width: 60, height: 20) }.buttonStyle(.paperText), on: Color.white)
        #expect(shot.size.height == 23)
        for x in [1.0, 30, 59] { #expect(close(shot.rgb(x, 22.5), rgb(Self.brand)), "\(x)：\(shot.rgb(x, 22.5))") }
        #expect(close(shot.rgb(30, 21), [255, 255, 255]))
    }

    // MARK: 小纸条

    /// 垫在花的底上：纸条里面只有一种颜色，底下的花不透出来，也没有糊开的过渡。
    @Test(arguments: [false, true]) func paperChipIsFlat(dark: Bool) throws {
        let stripes = HStack(spacing: 0) { ForEach(0..<20, id: \.self) { i in i.isMultiple(of: 2) ? Color.red : Color.green } }
        let shot = try picture(Color.clear.frame(width: 100, height: 34).paperChip(radius: 6, framed: true).padding(10), on: stripes, dark: dark)
        let inside = shot.colors(CGRect(x: 20, y: 18, width: 80, height: 18))
        #expect(inside.count == 1 && close(inside.first!, rgb(inks(dark: dark).paper, dark: dark)), "纸条不是平涂的：\(inside)")
        #expect(close(shot.rgb(60, 43.8), rgb(inks(dark: dark).side, dark: dark), 6), "下沿没有厚度：\(shot.rgb(60, 43.8))")
    }

    /// 墨底是一层平的墨，照着底色混，不模糊；压在白照片上白字也读得出。
    @Test(arguments: [false, true]) func inkChipIsFlatAndReadable(dark: Bool) throws {
        let halves = HStack(spacing: 0) { Color.white; Color.black }
        let shot = try picture(Color.clear.frame(width: 60, height: 20).paperChip(.ink, radius: 4), on: halves, dark: dark)
        let bright = shot.rgb(29, 10), deep = shot.rgb(31, 10)
        // 两边的交界还是一刀切：糊过的话离交界一点的地方已经混了。
        #expect(shot.colors(CGRect(x: 6, y: 4, width: 23, height: 12)).count == 1 && shot.colors(CGRect(x: 31, y: 4, width: 23, height: 12)).count == 1, "底被糊开了")
        #expect(bright[0] > deep[0] + 60)
        #expect(contrast(bright, [255, 255, 255]) > 4.5, "白照片上看不清：\(contrast(bright, [255, 255, 255]))")
    }

    // MARK: 进度

    /// 没开始时圆在最左，读完在最右，都整个在槽里；走过的是主题色，没走到的不是。
    @Test(arguments: [false, true]) func progressEnds(dark: Bool) throws {
        let brand = rgb(Self.brand, dark: dark)
        func bar(_ value: Double) throws -> Picture { try picture(PaperProgress(value: value).frame(width: 200), dark: dark) }
        let none = try bar(0), half = try bar(0.5), full = try bar(1)
        #expect(none.size.height == ProgressDrawing.height)
        #expect(close(none.rgb(6, 7), brand) && !close(none.rgb(14, 7), brand), "没开始时圆不在最左")
        #expect(close(full.rgb(194, 7), brand) && close(full.rgb(100, 7), brand) && close(full.rgb(4, 7), brand), "读完了没有走到头")
        #expect(close(half.rgb(100, 7), brand) && close(half.rgb(50, 7), brand) && !close(half.rgb(120, 7), brand))
        // 圆比条高，条比槽窄。
        #expect(close(half.rgb(100, 3.4), brand) && !close(half.rgb(50, 3.4), brand))
        #expect(none.rgb(100, 1)[1] > 180, "槽比自己的高度还高")
        #expect(close(none.rgb(100, 3.3), rgb(inks(dark: dark).gap, dark: dark), 8), "槽的上沿没有凹下去的深线：\(none.rgb(100, 3.3))")
        // 超出范围的不画到外面去。
        #expect(try bar(3).rgb(194, 7) == full.rgb(194, 7))
    }

    /// 第一次读取的卡片：读屏连着进度一起读。
    @Test func firstScanSpeaksProgress() async throws {
        let store = makeStore(library: FakeLibrary())
        let host = try await Host(FirstScanView(placeholders: false).environment(store).environment(\.brand, Self.brand).environment(\.locale, AppLanguage.current.locale),
                                  settle: .milliseconds(300))
        defer { host.close() }
        let card = EditorPageTests.Element.all(in: host.window).first { $0.label.contains("正在读取照片说明") }
        let spoken = [card?.label, card?.object.accessibilityValue].compactMap { $0 }.joined(separator: " ")
        #expect(spoken.contains("0%"), "没有读进度：\(spoken)")
        try save(host.window, "first-scan")
    }

    private func contrast(_ a: [Int], _ b: [Int]) -> Double {
        func light(_ c: [Int]) -> Double {
            let v = c.map { Double($0) / 255 }.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]
        }
        return (max(light(a), light(b)) + 0.05) / (min(light(a), light(b)) + 0.05)
    }

    // MARK: 设置的顶栏

    /// 设置的“完成”是平涂主题色的纸钮；三个子页的返回键是纸钮，从左边沿、从内容上往右滑都回得去。
    @Test(arguments: [false, true]) func settingsBarsArePaper(dark: Bool) async throws {
        let store = await startedStore(FakeLibrary())
        let shade = dark ? "dark" : "light"
        func open(_ view: some View) async throws -> Host {
            let host = try await Host(view.environment(store).environment(Router()).environment(Intelligence())
                .environment(\.brand, Self.brand).environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(200))
            host.window.overrideUserInterfaceStyle = dark ? .dark : .light
            try await Task.sleep(for: .milliseconds(900))
            return host
        }
        func label(_ text: String, in host: Host) -> EditorPageTests.Element? { EditorPageTests.Element.all(in: host.window).first { $0.label == text } }
        let root = try await open(SettingsView())
        let done = try #require(label("完成", in: root), "找不到“完成”")
        // 不写死是哪种主题色：取偏蓝的那一片，纸片、玻璃都不是。
        let area = done.frame.insetBy(dx: -4, dy: -4)
        let blue = root.shot().pixels(in: area) { r, g, b in b > r + 50 && b < 200 }.count
        #expect(blue > 4000, "“完成”不是平涂主题色：\(blue)")
        try save(root.window, "settings-\(shade)")
        root.close()

        for (name, page) in [("seal", AnyView(SealSettingsView())), ("hidden", AnyView(HiddenCaptionsView())), ("format", AnyView(CaptionFormatView()))] {
            let host = try await open(Pushed(page: page))
            #expect(label("返回", in: host) != nil, "\(name)：找不到“返回”：\(EditorPageTests.Element.all(in: host.window).map(\.label))")
            let stack = try #require(host.navigation)
            #expect(stack.viewControllers.count == 2 && stack.interactivePopGestureRecognizer?.isEnabled == true
                    && stack.interactiveContentPopGestureRecognizer?.isEnabled == true, "\(name)：滑不回去")
            try save(host.window, "back-\(name)-\(shade)")
            host.close()
        }
    }

    /// 回顾和搜索的大标题都写在顶栏那一行，高低、左边一样。
    @Test func reviewAndSearchTitlesLineUp() async throws {
        let store = await startedStore(FakeLibrary())
        func title(_ page: some View, _ name: String) async throws -> CGRect {
            let host = try await Host(NavigationStack { page }.environment(store).environment(Router()).environment(Intelligence())
                .environment(\.brand, Self.brand).environment(\.locale, AppLanguage.current.locale))
            defer { host.close() }
            try save(host.window, name == "回顾" ? "title-review" : "title-search")
            return try #require(EditorPageTests.Element.all(in: host.window).first { $0.label == name && $0.frame.height > 0 }, "找不到标题“\(name)”").frame
        }
        let review = try await title(ReviewView().paperBar(), "回顾"), search = try await title(SearchView().paperBar(line: false), "搜索")
        #expect(abs(review.midY - search.midY) < 1 && abs(review.minX - search.minX) < 1, "\(review) \(search)")
    }

    private struct Pushed: View {
        let page: AnyView
        @State private var path = [1]
        var body: some View {
            NavigationStack(path: $path) { Text("设置").navigationDestination(for: Int.self) { _ in page.paperBackButton() } }
        }
    }

    // MARK: 样张

    private func save(_ window: UIWindow, _ name: String) throws {
        guard FileManager.default.fileExists(atPath: Self.folder.path) else { return }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try image.pngData()?.write(to: Self.folder.appending(path: "\(name).png"))
    }

    /// 权限页整页。
    @Test(arguments: [false, true]) func permissionPageSample(dark: Bool) async throws {
        let library = FakeLibrary()
        library.setAuthorization(.notDetermined)
        let store = makeStore(library: library)
        await store.start()
        let host = try await Host(PermissionView {}.environment(store).environment(\.brand, Self.brand).environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(200))
        defer { host.close() }
        host.window.overrideUserInterfaceStyle = dark ? .dark : .light
        try await Task.sleep(for: .milliseconds(900))
        #expect(EditorPageTests.Element.all(in: host.window).contains { $0.label == "允许访问照片" })
        try save(host.window, "permission-\(dark ? "dark" : "light")")
    }

    /// 几处纸件各一张，压在一张花的底上。
    @Test(arguments: [false, true]) func samples(dark: Bool) throws {
        guard FileManager.default.fileExists(atPath: Self.folder.path) else { return }
        for (name, view) in PaperSamples.all {
            let renderer = ImageRenderer(content: view.environment(\.brand, Color.brand(hex: "#2F6690")).environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.displayScale, 3).environment(\.locale, AppLanguage.current.locale))
            renderer.scale = 6
            try UIImage(cgImage: #require(renderer.cgImage)).pngData()?.write(to: Self.folder.appending(path: "\(name)-\(dark ? "dark" : "light").png"))
        }
    }
}

/// 出样张用的：每件压在它真正待的那种底上。
@MainActor enum PaperSamples {
    private static func onPhoto(_ view: some View, width: CGFloat = 260, height: CGFloat = 130, alignment: Alignment = .center) -> AnyView {
        AnyView(Image("CaptionSample").resizable().aspectRatio(contentMode: .fill).frame(width: width, height: height)
            .overlay(alignment: alignment) { view.padding(12) }.clipped())
    }

    static var all: [(String, AnyView)] {
        [("map", onPhoto(HStack(alignment: .firstTextBaseline, spacing: 8) { Image("glyph.place"); Text("写过说明的照片里，还没有带位置的") }
            .font(.footnote).padding(.horizontal, 16).padding(.vertical, 12).paperChip(radius: 6, framed: true), width: 330)),
         ("month", onPhoto(MonthChip(text: DiaryDates.monthAndYear(DayStamp(year: 2026, month: 12, day: 1)!.date)), alignment: .top)),
         ("live", onPhoto(Label("实况", image: "glyph.live").font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 4).paperChip(), alignment: .topLeading)),
         ("share", onPhoto(Button {} label: { Label("分享", image: "glyph.share").font(.headline).padding(.horizontal, 28).frame(minHeight: 52) }
            .buttonStyle(PaperPrimaryStyle(filled: false)).environment(\.colorScheme, .light))),
         ("plus", onPhoto(PaperDisc(primary: true, diameter: 32) { Image("glyph.plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white) }.padding(-10), width: 152, height: 152, alignment: .bottomTrailing)),
         ("working", onPhoto(WorkingChip(count: 12), width: 300)),
         ("badge", onPhoto(HStack { ParagraphBadge(count: 3); ParagraphBadge(count: 2, compact: true) }, alignment: .topTrailing)),
         ("progress", AnyView(VStack(spacing: 14) { ForEach([0, 0.03, 0.4, 0.8, 1], id: \.self) { PaperProgress(value: $0).frame(width: 220) } }.padding(16).background(Color.paperCard))),
         ("buttons", AnyView(VStack(spacing: 20) {
             Button {} label: { Text("允许访问照片").font(.headline).frame(maxWidth: .infinity).frame(minHeight: 54) }.buttonStyle(.paperPrimary).frame(width: 300)
             Button("选择更多") {}.buttonStyle(.paperText).font(.footnote.weight(.semibold))
         }.padding(20).background(Color.canvas)))]
    }
}
