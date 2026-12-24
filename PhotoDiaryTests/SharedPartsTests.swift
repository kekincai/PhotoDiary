import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 公共件：转圈（InkSpinner）、空状态的小票（EmptyStamp）、导航栏标题的墨色、分享图的进行中、做完不可撤销的事的触感。
/// 画面用真的窗口排出来再数像素：导航栏里的图标、标题由 UIKit 接手画，写错了编译不报错，界面上是一块空白或者纯黑。
@Suite(.serialized)
@MainActor
struct SharedPartsTests {
    // MARK: InkSpinner

    @Test func spinnerTurnsEvenlyOncePerPeriod() {
        let start = Date(timeIntervalSinceReferenceDate: InkSpinner.period * 1000)
        func angle(_ fraction: Double) -> Double { InkSpinner.angle(at: start + InkSpinner.period * fraction) }
        #expect(abs(angle(0.25) - 90) < 0.01)
        #expect(abs(angle(0.5) - 180) < 0.01)
        #expect(abs(angle(1.25) - 90) < 0.01)
        // 2001 年以前的时刻也在 0…360 里。
        #expect((0..<360).contains(InkSpinner.angle(at: Date(timeIntervalSinceReferenceDate: -12.3))))
        #expect(InkSpinner.Size.allCases.map(\.rawValue) == [16, 22, 34])
    }

    @Test func spinnerBreathesBetweenFortyPercentAndFull() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        #expect(abs(InkSpinner.breath(at: start) - 1) < 0.001)
        #expect(abs(InkSpinner.breath(at: start + InkSpinner.period) - 0.4) < 0.001)
        #expect(abs(InkSpinner.breath(at: start + InkSpinner.period * 2) - 1) < 0.001)
    }

    /// 巴的重心在正中：偏一点，转起来就会画圈晃。
    @Test func spinnerIsCentered() async throws {
        for size in InkSpinner.Size.allCases {
            let shot = try await Shot(InkSpinner(size, color: .black).frame(width: 100, height: 100).background(.white), size: 100)
            let center = try #require(shot.centroid(in: CGRect(x: 0, y: 0, width: 100, height: 100)) { r, _, _ in r < 128 }, "\(size) 什么都没画")
            #expect(abs(center.x - 50) < 0.6 && abs(center.y - 50) < 0.6, "\(size) 的重心在 \(center)")
        }
    }

    /// 编辑器“完成”按钮里的转圈：在导航栏的主题色按钮里真的画得出来，而且在转。
    @Test func spinnerShowsAndTurnsInsideToolbarButton() async throws {
        let page = NavigationStack {
            Color.white.toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {} label: { InkSpinner(.small, color: .white) }
                        .buttonStyle(.glassProminent)
                        .tint(Color(hex: "#2F6690"))
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        let host = try await Host(page)
        let bar = try #require(host.navigationBar)
        let corner = CGRect(x: bar.maxX - 64, y: bar.minY, width: 64, height: bar.height)
        var frames: [Set<Int>] = []
        for _ in 0..<4 {
            frames.append(host.shot().pixels(in: corner) { r, g, b in r > 200 && g > 200 && b > 200 })
            try await Task.sleep(for: .milliseconds(170))
        }
        #expect(Set(frames).count > 1, "导航栏里的转圈没有动")
        #expect(frames.allSatisfy { $0.count > 200 }, "按钮里没有白色的转圈：\(frames.map(\.count))")
        #expect(host.shot().pixels(in: corner) { r, _, b in b > r + 60 }.count > 2000, "按钮不是主题色的")
        host.close()
    }

    // MARK: EmptyStamp

    /// 小票落到位后：票面有墨线，盖了戳的那种角上有一枚红日，标题在票下面。
    @Test func emptyStampDrawsTicketGlyphAndSeal() async throws {
        for (stamped, glyph) in [(true, "checkmark"), (false, "tag")] {
            let view = EmptyStamp(glyph: glyph, title: "还没有标签", stamped: stamped)
                .frame(width: 300, height: 240).background(Color.canvas).environment(\.colorScheme, .light)
            let shot = try await Shot(view, size: 300)
            let ticket = CGRect(x: 112, y: 62, width: 76, height: 92)
            let ink = shot.pixels(in: ticket) { r, g, b in r < 70 && g < 80 && b < 110 }
            #expect(ink.count > 60, "\(glyph)：票面上没有图标（\(ink.count)）")
            let sun = shot.pixels(in: ticket) { r, g, b in r > 200 && g < 110 && b < 90 }
            if stamped { #expect(sun.count > 600, "票角没有盖小日（\(sun.count)）") }
        }
    }

    /// 各处空状态用到的图标都在资源里。
    @Test func emptyStateGlyphsExist() {
        for name in ["journal", "calendar", "empty.photo", "checkmark", "search", "empty.search", "tag", "place", "review", "refresh"] {
            #expect(UIImage(named: "glyph.\(name)") != nil, "glyph.\(name)")
        }
    }

    // MARK: 导航栏标题的墨色

    /// 行内标题是藏青的墨色，不是纯黑：系统画的（设置各页）和自己画的（日记、选日期）都是。
    @Test func inlineTitlesAreInk() async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "风很舒服 #旅行#\n— 2026.10.31", date: date(2026, 10, 31))
        let store = await startedStore(library)
        let system = NavigationStack { HiddenCaptionsView() }
        let journal = NavigationStack { JournalView(mode: .constant(.list)) }
        let day = NavigationStack { DayEntriesView(day: DayStamp(date(2026, 10, 31))) }
        let range = DateRangeCalendar(initial: nil) { _, _ in }
        for (name, page) in [("隐藏的说明", AnyView(system)), ("日记", AnyView(journal)), ("某一天", AnyView(day)), ("选日期", AnyView(range))] {
            let host = try await Host(page.environment(store).environment(Router()).environment(Intelligence())
                .environment(\.locale, AppLanguage.current.locale))
            let bar = try #require(host.navigationBar, "\(name)：没有导航栏")
            let darkest = host.shot().darkest(in: CGRect(x: bar.midX - 60, y: bar.minY, width: 120, height: bar.height))
            #expect(darkest.r < 90, "\(name)：标题没画出来 \(darkest)")
            #expect(darkest.b - darkest.r > 20, "\(name)：标题不是藏青 \(darkest)")
            host.close()
        }
    }

    /// 大标题的页面收成行内标题、展开时的大标题，都走这两份属性。
    @Test func navigationBarAttributesAreInk() {
        let ink = UIColor(Color.ink).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        for attributes in [UINavigationBar.appearance().titleTextAttributes, UINavigationBar.appearance().largeTitleTextAttributes] {
            let color = (attributes?[.foregroundColor] as? UIColor)?.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            #expect(color == ink)
        }
    }

    // MARK: 分享图的进行中

    @Test func shareProgressCountsOverlappingRenders() {
        let progress = ShareProgress()
        #expect(!progress.isRendering("a"))
        progress.begin("a")
        progress.begin("a")
        progress.end("a")
        #expect(progress.isRendering("a"))
        #expect(!progress.isRendering("b"))
        progress.end("a")
        #expect(!progress.isRendering("a"))
        progress.end("a")
        #expect(!progress.isRendering("a"))
    }

    /// 照片取不到、排版失败：按钮不能一直转下去。
    @Test func failedShareStopsSpinning() async {
        let entry = DiaryEntry(id: "share-missing", caption: "风很舒服", keywords: [], creationDate: fixedNow, latitude: nil, longitude: nil,
                               mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3)
        await #expect(throws: (any Error).self) { try await SharedDiary(entry: entry, brand: .blue).jpegData() }
        #expect(!ShareProgress.shared.isRendering(entry.id))
    }

    /// 只是打开详情页不排分享图，分享按钮不转；空的回顾、标签、搜索、设置各页都排得出来。
    @Test func pagesWithSharedPartsRender() async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "风很舒服 #旅行#\n— 2026.10.31", date: date(2026, 10, 31))
        let filled = await startedStore(library), empty = await startedStore(FakeLibrary())
        let pages: [(DiaryStore, AnyView)] = [
            (filled, AnyView(NavigationStack { EntryDetailView(id: "a") })),
            (filled, AnyView(NavigationStack { EntryDetailView(id: "没有这张") })),
            (empty, AnyView(NavigationStack { ReviewView() })),
            (empty, AnyView(NavigationStack { TagsView() })),
            (empty, AnyView(NavigationStack { SearchView() })),
            (empty, AnyView(SettingsView())),
        ]
        for (store, page) in pages {
            let host = try await Host(page.environment(store).environment(Router()).environment(Intelligence())
                .environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(500))
            #expect(!ShareProgress.shared.isRendering("a"))
            #expect(host.shot().darkest(in: host.window.bounds).r < 90)
            host.close()
        }
    }

    // MARK: 触感

    /// 删除、重建索引做完各记一次，切标签、开面板不算。
    @Test func warningsCountOnlyIrreversibleActions() {
        let router = Router()
        #expect(router.warnings == 0)
        router.select(.review)
        router.showSettings = true
        #expect(router.warnings == 0)
        router.warn()
        router.warn()
        #expect(router.warnings == 2)
    }

    // MARK: 文字

    @Test func newStringsAreTranslated() throws {
        let keys = ["正在加载", "清除条件", "没有这个标签", "没有隐藏的说明", "写下第一篇，这里就有东西可看了", "正在改 %lld 张照片的说明"]
        for language in ["en", "ja"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                #expect(bundle.localizedString(forKey: key, value: "缺", table: nil) != "缺", "\(language)：\(key)")
            }
        }
    }
}

// MARK: - 把画面排进真的窗口，数像素

/// 一个铺满屏幕的窗口，固定浅色。
@MainActor
private final class Host {
    let window: UIWindow

    init(_ view: some View, settle: Duration = .milliseconds(900)) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        try await Task.sleep(for: settle)
    }

    func close() { window.isHidden = true }

    /// 导航栏在窗口里的位置。
    var navigationBar: CGRect? {
        func find(_ view: UIView) -> UIView? {
            if view is UINavigationBar { return view }
            for sub in view.subviews { if let found = find(sub) { return found } }
            return nil
        }
        return find(window).map { $0.convert($0.bounds, to: window) }
    }

    func shot() -> Shot { Shot(window: window) }
}

@MainActor
private struct Shot {
    private let bytes: [UInt8]
    private let width: Int
    private let scale: CGFloat

    /// `size` 见方，画在窗口左上角。
    init(_ view: some View, size: CGFloat) async throws {
        let host = try await Host(ZStack(alignment: .topLeading) { Color.white; view }.ignoresSafeArea())
        self = host.shot()
        host.close()
    }

    init(window: UIWindow) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }.cgImage!
        bytes = (try? SealInkTests.pixels(image)) ?? []
        width = image.width
        scale = 3
    }

    private func each(in rect: CGRect, _ body: (_ x: Int, _ y: Int, _ r: Int, _ g: Int, _ b: Int) -> Void) {
        for y in Int(rect.minY * scale)..<Int(rect.maxY * scale) {
            for x in Int(rect.minX * scale)..<Int(rect.maxX * scale) {
                let i = (y * width + x) * 4
                guard i >= 0, i + 2 < bytes.count else { continue }
                body(x, y, Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
            }
        }
    }

    func pixels(in rect: CGRect, where match: (Int, Int, Int) -> Bool) -> Set<Int> {
        var found: Set<Int> = []
        each(in: rect) { x, y, r, g, b in if match(r, g, b) { found.insert(y * width + x) } }
        return found
    }

    func centroid(in rect: CGRect, where match: (Int, Int, Int) -> Bool) -> CGPoint? {
        let found = pixels(in: rect, where: match)
        guard !found.isEmpty else { return nil }
        let x = found.reduce(0) { $0 + $1 % width }, y = found.reduce(0) { $0 + $1 / width }
        return CGPoint(x: (CGFloat(x) / CGFloat(found.count) + 0.5) / scale, y: (CGFloat(y) / CGFloat(found.count) + 0.5) / scale)
    }

    func darkest(in rect: CGRect) -> (r: Int, g: Int, b: Int) {
        var out = (r: 255, g: 255, b: 255)
        each(in: rect) { _, _, r, g, b in if r + g + b < out.r + out.g + out.b { out = (r, g, b) } }
        return out
    }
}
