import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 搜索、选择日期、标签页、标签详情里能单独算、单独画的部分。
@Suite(.serialized)
@MainActor
struct SearchAndTagsTests {
    private static let brandHex = "#2F6690"
    private var brand: Color { Color(hex: Self.brandHex) }

    private func day(_ month: Int, _ day: Int) -> DayStamp { DayStamp(date(2026, month, day)) }

    private func filledStore() async -> DiaryStore {
        let library = FakeLibrary()
        library.seed("a", caption: "风很舒服 #旅行#\n— 2026.10.31", date: date(2026, 10, 31))
        library.seed("b", caption: "苔藓 #京都#\n— 2026.10.14", date: date(2026, 10, 14))
        return await startedStore(library)
    }

    private func page(_ view: some View, store: DiaryStore) -> some View {
        view.environment(store).environment(Router()).environment(Intelligence())
            .environment(\.brand, brand).environment(\.locale, AppLanguage.current.locale)
    }

    // MARK: 时间块

    @Test func timeTilesEachHaveTheirOwnGlyph() {
        let ranges: [SearchView.Range] = [.onThisDay, .month, .year, .custom]
        #expect(ranges.map(\.glyph) == ["onthisday", "calendar", "review", "calendar.plus"])
        for range in ranges { #expect(UIImage(named: "glyph.\(range.glyph)") != nil) }
    }

    // MARK: 下拉清除的镜子

    /// 富士随下拉沉下去，拉到底时镜里是空的；没到位镜面不变色，到位镜面是主题色。
    @Test func mirrorFujiSinksThenTheGlassTurnsBrand() async throws {
        let frame = CGRect(x: 0, y: 0, width: 240, height: 240)
        func shot(_ sink: Double, _ flush: Double) async throws -> Shot {
            try await Shot(Mirror(sink: sink, flush: flush, brand: brand).frame(width: 240, height: 240).environment(\.colorScheme, .light), size: 240)
        }
        // glyphTone #5C9CCB。
        func fuji(_ shot: Shot) -> Int { shot.pixels(in: frame) { r, g, b in r < 130 && g > 130 && b > 180 }.count }
        func glass(_ shot: Shot) -> Int { shot.pixels(in: frame) { r, g, b in abs(r - 47) < 12 && abs(g - 102) < 12 && abs(b - 144) < 12 }.count }
        var areas: [Int] = []
        for sink in [0, 0.35, 0.7, 1] {
            let shot = try await shot(sink, 0)
            areas.append(fuji(shot))
            #expect(glass(shot) < 200, "还没到位镜面就变色了")
        }
        #expect(areas[0] > 5000, "镜里没有富士（\(areas)）")
        #expect(zip(areas, areas.dropFirst()).allSatisfy { $0 > $1 }, "富士没有一路沉下去：\(areas)")
        #expect(areas[3] == 0, "拉到底时富士还露着（\(areas)）")
        #expect(glass(try await shot(1, 1)) > 80_000, "到位时镜面不是主题色")
    }

    /// 减少动态效果：富士不沉，镜子不缩放，只剩颜色。
    @Test func mirrorOnlyChangesColorWithReducedMotion() {
        for progress in [0, 0.4, 1.0] {
            #expect(PullToClear.sink(progress, reduceMotion: true) == 0)
            #expect(PullToClear.scale(progress, armed: progress == 1, reduceMotion: true) == 1)
        }
        #expect(PullToClear.sink(1, reduceMotion: false) == 1)
        #expect(PullToClear.scale(1, armed: true, reduceMotion: false) > 1)
    }

    // MARK: 日期范围的带子

    /// 2026 年 10 月 1 日是周四。一周从周一开始时，5–11、12–18 是整周。
    @Test func rangeBandJoinsWithinAWeekAndRoundsAtTheEdges() throws {
        var monday = Calendar.diary
        monday.firstWeekday = 2
        func band(_ m: Int, _ d: Int, _ start: DayStamp, _ end: DayStamp?) -> RangeBand? {
            RangeBand(day: day(m, d), start: start, end: end, calendar: monday)
        }
        let start = day(10, 7), end = day(10, 20)
        let first = try #require(band(10, 7, start, end))
        #expect(first.leading == .none && first.trailing == .join)
        let middle = try #require(band(10, 9, start, end))
        #expect(middle.leading == .join && middle.trailing == .join)
        // 周日收成圆头，周一从圆头起。
        let sunday = try #require(band(10, 11, start, end))
        #expect(sunday.leading == .join && sunday.trailing == .cap)
        let nextMonday = try #require(band(10, 12, start, end))
        #expect(nextMonday.leading == .cap && nextMonday.trailing == .join)
        let last = try #require(band(10, 20, start, end))
        #expect(last.leading == .join && last.trailing == .none)
        #expect(band(10, 6, start, end) == nil && band(10, 21, start, end) == nil)
    }

    @Test func rangeBandStopsAtMonthsAndNeedsTwoDays() throws {
        var monday = Calendar.diary
        monday.firstWeekday = 2
        // 9 月 30 日是周三、10 月 1 日是周四：同一周，但不在同一张月历上。
        let start = day(9, 28), end = day(10, 4)
        let lastOfMonth = try #require(RangeBand(day: day(9, 30), start: start, end: end, calendar: monday))
        #expect(lastOfMonth.trailing == .cap)
        let firstOfMonth = try #require(RangeBand(day: day(10, 1), start: start, end: end, calendar: monday))
        #expect(firstOfMonth.leading == .cap)
        // 起点落在周日：带子不从圆里往外冒一截。
        let sunday = try #require(RangeBand(day: day(10, 11), start: day(10, 11), end: day(10, 13), calendar: monday))
        #expect(sunday.leading == .none && sunday.trailing == .none)
        // 只选了一天没有带子。
        #expect(RangeBand(day: start, start: start, end: nil, calendar: monday) == nil)
        #expect(RangeBand(day: start, start: start, end: start, calendar: monday) == nil)
        #expect(RangeBand(day: start, start: nil, end: nil, calendar: monday) == nil)
    }

    /// 画出来是一条不断的带：整周那一行从左到右都是主题色 0.15，中间隔着有照片的 14 日也不断；起止是主题色实心圆。
    @Test func rangeBandIsUnbrokenAcrossPhotoDays() async throws {
        let store = await filledStore()
        let host = try await Host(page(DateRangeCalendar(initial: (day(10, 7), day(10, 20))) { _, _ in }, store: store))
        defer { host.close() }
        let shot = host.shot()
        // 纸色 #FBF9F4 上盖 15% 的 #2F6690。
        func ribbon(_ r: Int, _ g: Int, _ b: Int) -> Bool { abs(r - 220) < 9 && abs(g - 227) < 9 && abs(b - 229) < 9 }
        // 只看月历这一块：Duo 的侧栏按钮、导航栏标题的边缘也有相近的灰。
        let safe = host.window.safeAreaLayoutGuide.layoutFrame
        let area = try #require(shot.bounds(in: safe, where: ribbon), "没有带子")
        #expect(area.width > safe.width * 0.9)
        // 圆头以里，逐行找一行整条都没露出纸色的（数字上面那一截）。照片格里透着一点照片，颜色不会正好一样，所以数纸色。
        let inner = area.insetBy(dx: RangeBand.height / 2, dy: 0)
        let gaps = stride(from: area.minY, to: area.maxY, by: 1).map { y in
            let line = CGRect(x: inner.minX.rounded(), y: y.rounded(), width: inner.width.rounded(.down), height: 1)
            return shot.pixels(in: line) { r, g, b in r > 240 && g > 240 && b > 236 }.count
        }
        #expect(gaps.contains(0), "带子断开了（\(area)，最少还露着 \(gaps.min() ?? -1) 个像素）")
        let ends = shot.pixels(in: area.insetBy(dx: 0, dy: -20)) { r, g, b in abs(r - 47) < 14 && abs(g - 102) < 14 && abs(b - 144) < 14 }
        #expect(ends.count > 2 * 5000, "起止不是主题色的实心圆（\(ends.count)）")
    }

    /// 星期行和下面的日期是同一套七列：每个星期正对着它那一列的数字。
    @Test func weekdaysLineUpWithTheDays() async throws {
        let store = await filledStore()
        let host = try await Host(page(DateRangeCalendar(initial: nil) { _, _ in }, store: store))
        defer { host.close() }
        let rows = host.shot().textRows(in: host.window.safeAreaLayoutGuide.layoutFrame).filter { $0.count == 7 }
        let weekdays = try #require(rows.first, "没有找到星期行")
        #expect(rows.count >= 4, "没有找到整周的日期")
        for row in rows.dropFirst() {
            for (weekday, day) in zip(weekdays, row) { #expect(abs(weekday - day) < 3, "星期 \(weekdays) 和日期 \(row) 没对齐") }
        }
    }

    // MARK: 标签

    /// 标签详情的大标题：名字前一枚主题色的荷札，名字是藏青。
    @Test func tagTitleSlipIsBrand() async throws {
        let store = await filledStore()
        // 没有日记的标签：页面上半截只有标题。
        let host = try await Host(page(NavigationStack { TagEntriesView(tag: "没有") }, store: store))
        defer { host.close() }
        let top = CGRect(x: 0, y: 0, width: host.window.bounds.width * 0.6, height: 180)
        let shot = host.shot()
        let brand = shot.pixels(in: top) { r, g, b in abs(r - 47) < 14 && abs(g - 102) < 14 && abs(b - 144) < 14 }.count
        // iPhone Duo 右边让出一条时，大标题和按钮同一行：自己画的标题会把返回钮挤进“…”，那里用系统的标题，没有荷札（见 TagsView 的 LargeHeading）。
        if host.window.safeAreaInsets.right > 20 {
            #expect(brand < 60, "侧栏机型上标题前不该有荷札")
        } else {
            #expect(brand > 300, "名字前没有主题色的荷札")
        }
        // 系统的标题在侧栏机型上排在按钮那一行，不一定落在左上这块里：整个顶部都算。
        let titleArea = host.window.safeAreaInsets.right > 20 ? CGRect(x: 0, y: 0, width: host.window.bounds.width, height: 180) : top
        let ink = shot.pixels(in: titleArea) { r, g, b in abs(r - 20) < 14 && abs(g - 36) < 14 && abs(b - 58) < 14 }
        #expect(ink.count > 300, "名字不是藏青")
    }

    /// 改完名的那张封面描一圈主题色，别的没有。
    @Test func renamedCoverIsOutlined() async throws {
        let store = await filledStore()
        for flashing in [true, false] {
            let cover = page(TagCover(name: "旅行", detail: "1 篇", flashing: flashing).frame(width: 180).background(Color.canvas), store: store)
            let shot = try await Shot(cover, size: 260)
            // 照片从衬纸下面 5pt 开始，左边缘中段这一条只有描边。
            let edge = CGRect(x: 0, y: 60, width: 4, height: 80)
            let blue = shot.pixels(in: edge) { r, g, b in abs(r - 47) < 14 && abs(g - 102) < 14 && abs(b - 144) < 14 }.count
            if flashing { #expect(blue > 1500, "没有描边（\(blue)）") } else { #expect(blue == 0, "没改名也有描边（\(blue)）") }
        }
        #expect(TagCover.flash == .milliseconds(600))
    }

    /// 选择模式里没选的封面：照片退后一层，荷札照样是实的，字的颜色不变淡。
    @Test func dimmedCoverKeepsItsSlipOpaque() async throws {
        let store = await filledStore()
        var counts: [Int] = []
        for dimmed in [false, true] {
            let cover = page(TagCover(name: "旅行", detail: "1 篇", dimmed: dimmed).frame(width: 180).background(Color.canvas), store: store)
            let shot = try await Shot(cover, size: 260)
            // 荷札压在照片下沿，名字在这一块里。
            counts.append(shot.pixels(in: CGRect(x: 36, y: 158, width: 44, height: 36)) { r, g, b in abs(r - 47) < 14 && abs(g - 102) < 14 && abs(b - 144) < 14 }.count)
        }
        #expect(counts[0] > 200, "没找到名字：\(counts)")
        #expect(abs(counts[0] - counts[1]) < 20, "荷札跟着照片变淡了：\(counts)")
    }

    /// 只有从标签页点封面进来才放大；详情页的标签、回顾的封面照常推入。
    @Test func onlyTheTagsPageZooms() {
        #expect(Route.tag("旅行") == .tag("旅行", zooms: false))
        #expect(Route.tag("旅行") != .tag("旅行", zooms: true))
        #expect(TagCover.zoomID("旅行") != TagCover.zoomID("京都"))
    }

    /// 从标签页推进详情：带 `zooms` 的过渡是放大，不带的是普通推入。
    @Test func tagDetailZoomsFromItsCover() async throws {
        let store = await filledStore()
        for zooms in [true, false] {
            let path = PathBox()
            let host = try await Host(page(ZoomHarness(path: path), store: store))
            defer { host.close() }
            path.routes = [.tag("旅行", zooms: zooms)]
            try await Task.sleep(for: .milliseconds(1200))
            let stack = try #require(host.navigation, "没有导航栈")
            #expect(stack.viewControllers.count == 2)
            #expect((stack.topViewController?.preferredTransition != nil) == zooms)
        }
    }

    /// 返回标签页的过程中，详情自己画的大标题不留在标签页的标题上叠字。
    @Test func tagTitleLeavesWithItsPage() async throws {
        let store = await filledStore()
        let path = PathBox()
        let host = try await Host(page(ZoomHarness(path: path), store: store))
        defer { host.close() }
        path.routes = [.tag("旅行")]
        try await Task.sleep(for: .milliseconds(1200))
        // 侧栏机型（iPhone Duo）上详情用系统的标题，没有自己画的荷札，也就没有会留下来的东西。
        if host.window.safeAreaInsets.right > 20 { return }
        // 标题那一条：标签页的标题里没有主题色，出现了就是详情的荷札。
        func slips(_ shot: Shot) -> CGRect? {
            shot.bounds(in: CGRect(x: 0, y: 0, width: host.window.safeAreaLayoutGuide.layoutFrame.maxX - 60, height: titleBottom)) { r, g, b in
                abs(r - 47) < 14 && abs(g - 102) < 14 && abs(b - 144) < 14
            }
        }
        var titleBottom: CGFloat = 160
        let title = try #require(slips(host.shot()), "详情的标题没有主题色的荷札")
        titleBottom = title.maxY + 4
        path.routes = []
        try await Task.sleep(for: .milliseconds(300))
        for _ in 0..<5 {
            #expect(slips(host.shot(settled: false)) == nil, "返回途中荷札还留在标题上")
            try await Task.sleep(for: .milliseconds(40))
        }
        // 再进去还在。
        path.routes = [.tag("旅行")]
        try await Task.sleep(for: .milliseconds(1200))
        #expect(slips(host.shot()) != nil, "再进去标题没有回来")
    }
}

@MainActor @Observable private final class PathBox { var routes: [Route] = [] }

/// 标签页和它推入的详情，和 RootView 里一样共用一个命名空间。
private struct ZoomHarness: View {
    @Bindable var path: PathBox
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $path.routes) {
            TagsView().navigationDestination(for: Route.self) { route in
                if case .tag(let name, let zooms) = route { TagEntriesView(tag: name, zooms: zooms) }
            }
        }
        .environment(\.zoomNamespace, zoom)
    }
}
