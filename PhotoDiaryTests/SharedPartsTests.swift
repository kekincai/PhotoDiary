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
        // 按钮自己的位置：iPhone 在导航栏右边，Duo 在侧栏里。圆按钮取内接的一块，不把按钮外面的白底算进来。
        let button = try #require(host.barButtons.first, "没有找到工具栏按钮")
        let inside = CGRect(x: button.midX - 11, y: button.midY - 11, width: 22, height: 22)
        var frames: [Set<Int>] = []
        for _ in 0..<4 {
            frames.append(host.shot().pixels(in: inside) { r, g, b in r > 200 && g > 200 && b > 200 })
            try await Task.sleep(for: .milliseconds(170))
        }
        #expect(Set(frames).count > 1, "导航栏里的转圈没有动")
        #expect(frames.allSatisfy { $0.count > 200 }, "按钮里没有白色的转圈：\(frames.map(\.count))")
        #expect(host.shot().pixels(in: inside) { r, _, b in b > r + 60 }.count > 1000, "按钮不是主题色的")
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

    /// 行内标题是藏青的墨色，不是纯黑。日记、选日期这些页面顶上没有条，标题在内容里（PageTitle），不在这里看。
    @Test func inlineTitlesAreInk() async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "风很舒服 #旅行#\n— 2026.10.31", date: date(2026, 10, 31))
        let store = await startedStore(library)
        let system = NavigationStack { HiddenCaptionsView() }
        let day = NavigationStack { DayEntriesView(day: DayStamp(date(2026, 10, 31))) }
        for (name, page) in [("隐藏的说明", AnyView(system)), ("某一天", AnyView(day))] {
            let host = try await Host(page.environment(store).environment(Router()).environment(Intelligence())
                .environment(\.locale, AppLanguage.current.locale))
            let title = try #require(host.title, "\(name)：没有导航栏标题")
            let darkest = host.shot().darkest(in: title)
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
        await #expect(throws: (any Error).self) { try await SharedDiary(entry: entry, brand: .blue, store: makeStore(library: FakeLibrary())).jpegData() }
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
        let keys = ["正在加载", "清除条件", "没有这个标签", "没有隐藏的说明", "写下第一篇，这里就有东西可看了"]
        for language in ["en", "ja"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                #expect(bundle.localizedString(forKey: key, value: "缺", table: nil) != "缺", "\(language)：\(key)")
            }
        }
    }
}

/// 一排孔怎么匀开：票边、票和票之间、附票和票根的孔都按这一条算。
@MainActor
struct PerforationTests {
    /// 孔距约是半径的 3.2 倍，凑成整数个；两头各留半个孔距，所以头尾对称、中间等距。
    @Test func holesAreEvenAndKeepHalfAPitchAtBothEnds() {
        let holes = Perforation.centres(along: 100, radius: 4)
        #expect(holes.count == 8)
        #expect(abs(holes[0] - 6.25) < 0.001 && abs(holes[7] - 93.75) < 0.001)
        for (a, b) in zip(holes, holes.dropFirst()) { #expect(abs(b - a - 12.5) < 0.001) }
        for length in [37.0, 64, 211.5, 390] {
            let row = Perforation.centres(along: length, radius: 2.4)
            let pitch = length / CGFloat(row.count)
            #expect(abs(row[0] - pitch / 2) < 0.001 && abs(length - row[row.count - 1] - pitch / 2) < 0.001, "\(length)")
            #expect(abs(pitch - 2.4 * Perforation.edge) < 2.4 * Perforation.edge / 2, "孔距离 3.2 倍半径太远：\(length)")
        }
    }

    /// 再短的边也有两个孔；纸中间的小孔排得稀一点。
    @Test func shortEdgesStillHaveTwoHolesAndInnerHolesAreSparser() {
        #expect(Perforation.centres(along: 5, radius: 4) == [1.25, 3.75])
        #expect(Perforation.centres(along: 0, radius: 4).count == 2)
        #expect(Perforation.centres(along: 100, radius: 1.3, spacing: Perforation.inner).count == 18)
        #expect(Perforation.centres(along: 100, radius: 1.3, spacing: Perforation.edge).count == 24)
    }

    /// 票边照着它咬：孔心那里没有纸，两孔之间和四个角上有纸。
    @Test func stampEdgeBitesAtTheCentres() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 60), path = StampEdge(radius: 4).path(in: rect)
        for at in Perforation.centres(along: 100, radius: 4) {
            #expect(!path.contains(CGPoint(x: at, y: 1)) && !path.contains(CGPoint(x: at, y: 59)), "上下边 \(at) 处没咬掉")
        }
        for at in Perforation.centres(along: 60, radius: 4) {
            #expect(!path.contains(CGPoint(x: 1, y: at)) && !path.contains(CGPoint(x: 99, y: at)), "左右边 \(at) 处没咬掉")
        }
        #expect(path.contains(CGPoint(x: 12.5, y: 1)), "两孔之间该有纸")
        for corner in [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 99.5, y: 0.5), CGPoint(x: 0.5, y: 59.5), CGPoint(x: 99.5, y: 59.5)] {
            #expect(path.contains(corner), "角上该有纸")
        }
    }

    /// 票边是顺着四条边一笔画出来的（不做“方纸减圆”的布尔运算）：孔是朝纸里凹的半圆，不朝外鼓，纸不超出原来那张方纸。
    @Test func stampEdgeIsOneOutlineInsideTheSheet() {
        let rect = CGRect(x: 10, y: 20, width: 240, height: 180), path = StampEdge(radius: 3.5).path(in: rect)
        let bounds = path.boundingRect
        #expect(abs(bounds.minX - rect.minX) < 0.01 && abs(bounds.maxX - rect.maxX) < 0.01 && abs(bounds.minY - rect.minY) < 0.01 && abs(bounds.maxY - rect.maxY) < 0.01)
        let across = Perforation.centres(along: 240, radius: 3.5)
        // 孔底（离边一个半径再进去一点）有纸，孔里（离边不到一个半径）没有，孔外面（纸边之外）也没有。
        #expect(path.contains(CGPoint(x: 10 + across[2], y: 20 + 3.5 + 0.3)))
        #expect(!path.contains(CGPoint(x: 10 + across[2], y: 20 + 3.5 - 0.3)))
        #expect(!path.contains(CGPoint(x: 10 + across[2], y: 20 - 1)))
        #expect(path.contains(CGPoint(x: 130, y: 110)), "纸中间有纸")
    }

    /// 纸小到一条边放不下两个整孔时不出怪形状：四个角以外的纸心还在，不超出方纸。
    @Test func stampEdgeOnATinySheetStaysInside() {
        let rect = CGRect(x: 0, y: 0, width: 10, height: 40), path = StampEdge(radius: 4).path(in: rect)
        #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect))
        #expect(path.contains(CGPoint(x: 5, y: 20)))
    }

    /// 附票那排孔和票边的孔数一样、位置对齐（小组件的那年今日）。
    @Test func tabRowLinesUpWithTheEdge() {
        let rect = CGRect(x: 0, y: 0, width: 158, height: 158), stamp = TabbedStamp(gutter: 77)
        let path = stamp.path(in: rect)
        for at in Perforation.centres(along: 158, radius: stamp.radius) {
            #expect(!path.contains(CGPoint(x: 77, y: at)), "附票的孔不在 \(at)")
            #expect(!path.contains(CGPoint(x: 0.5, y: at)), "票边的孔不在 \(at)")
        }
        #expect(path.contains(CGPoint(x: 77, y: 158.0 / 21)), "两孔之间该有纸")
    }
}
