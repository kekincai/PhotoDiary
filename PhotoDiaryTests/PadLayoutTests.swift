import SealKit
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// iPad 上的版面：同一份画面按可用的宽度排——手机那么宽是一列，竖着的 iPad 两列，横着的 iPad 排版面、分左右。
/// 只算数，不画：每一屏“多宽起换排法、换了以后东西摆在哪”。
@MainActor
struct PadLayoutTests {
    private func entry(_ id: String = "e", width: Int = 4032, height: Int = 3024, caption: String = "银杏") -> DiaryEntry {
        DiaryEntry(id: id, caption: caption, keywords: [], creationDate: date(2026, 12, 24), latitude: 35, longitude: 135.7,
                   mediaKind: .photo, isCloudShared: false, pixelWidth: width, pixelHeight: height, placeName: "京都市")
    }
    private var tall: DiaryEntry { entry("t", width: 3024, height: 4032) }
    private let long = "风很舒服，第一次用新镜头拍日落。在河边坐到天黑，回去的路上买了关东煮，一路走一路吃，到家已经九点多了，洗完澡又把今天的照片看了一遍。"

    private let phone = SpreadLayout(width: 390, viewportHeight: 700)
    /// 竖着的 iPad、横着的 iPad（11 寸）。
    private let upright = SpreadLayout(width: 834, viewportHeight: 1100)
    private let sideways = SpreadLayout(width: 1194, viewportHeight: 760)

    // MARK: 日记列表

    /// 宽度定排法：700 起两列，1000 起一个月一个版面。大字号左右摆不下，多宽都是一列。
    @Test func widthDecidesTheSpread() {
        #expect(!phone.wide && !phone.spread && !phone.pairsLoneMonths && phone.rowWidth == phone.cardWidth)
        #expect(upright.wide && !upright.spread && upright.pairsLoneMonths)
        #expect(abs(upright.rowWidth * 2 + MonthSpread.gap - upright.cardWidth) < 0.01)
        #expect(sideways.wide && sideways.spread && !sideways.pairsLoneMonths)
        #expect(SpreadLayout(width: 999, viewportHeight: 700).spread == false && SpreadLayout(width: 1000, viewportHeight: 700).spread)
        #expect(SpreadLayout(width: 699, viewportHeight: 700).wide == false && SpreadLayout(width: 700, viewportHeight: 700).wide)
        let large = SpreadLayout(width: 1194, viewportHeight: 760, stacked: true)
        #expect(!large.spread && !large.pairsLoneMonths && large.rowWidth == large.cardWidth && large.sideCount(of: 9) == 0)
    }

    /// 版面上头条右边叠几篇：最多三篇，屏幕矮的两篇；不是版面一篇也不叠。
    @Test func sideColumnTakesUpToThree() {
        #expect((1...6).map(sideways.sideCount) == [0, 1, 2, 3, 3, 3])
        #expect(SpreadLayout(width: 1194, viewportHeight: 600).sideCount(of: 9) == 2)
        #expect(upright.sideCount(of: 9) == 0 && phone.sideCount(of: 9) == 0)
    }

    /// 一篇在它那个月里排在哪：头条、右边那一叠、余下的两栏。竖着的 iPad 上两篇的月份两张都按头条排，并排。
    @Test func everyEntryHasItsSlot() {
        #expect(sideways.slot(at: 0, of: 1) == .lead(alone: true) && sideways.slot(at: 0, of: 5) == .lead(alone: false))
        #expect((1...3).map { sideways.slot(at: $0, of: 5) } == Array(repeating: .side(of: 3), count: 3))
        #expect(sideways.slot(at: 4, of: 5) == .row && sideways.slot(at: 1, of: 2) == .side(of: 1))
        #expect(upright.pairs(2) && !upright.pairs(3) && !sideways.pairs(2) && !phone.pairs(2))
        #expect(upright.slot(at: 1, of: 2) == .lead(alone: true) && upright.slot(at: 1, of: 3) == .row)
        #expect(phone.slot(at: 0, of: 2) == .lead(alone: false) && phone.slot(at: 1, of: 2) == .row)
    }

    /// 只有一篇的月份占半边：连着两个这样的月并排，别的一个月一行；每个月都排上，一个不重。
    @Test func loneMonthsSitSideBySide() {
        #expect(SpreadLayout.monthRows(counts: [1, 1, 3, 1, 1, 1, 2, 1]) == [[0, 1], [2], [3, 4], [5], [6], [7]])
        #expect(SpreadLayout.monthRows(counts: []) == [] && SpreadLayout.monthRows(counts: [1]) == [[0]])
        #expect(SpreadLayout.monthRows(counts: [4, 1]) == [[0], [1]])
        for counts in [[1, 1, 1], [2, 1, 1, 5, 1], [1, 3, 1, 1, 1, 1]] {
            #expect(SpreadLayout.monthRows(counts: counts).flatMap { $0 } == Array(counts.indices))
        }
    }

    /// 横着的 iPad：头条和右边那一叠一样高，叠几篇都正好叠满；每张卡半张版面宽，照片不出纸边。
    @Test(arguments: [2, 3, 4]) func spreadIsFilledEdgeToEdge(count: Int) {
        let full = sideways.spreadHeight(type: 1), beside = sideways.sideCount(of: count)
        for lead in [entry(caption: long), tall] {
            let card = sideways.card(for: lead, slot: .lead(alone: false), type: 1)
            #expect(card.size.width == sideways.rowWidth && abs(card.size.height - full) < 0.01, "头条 \(card.size)")
            #expect(CGRect(origin: .zero, size: card.size).contains(card.photo), "头条的照片出了纸边：\(card.photo)")
        }
        let side = (0..<beside).map { sideways.card(for: $0 % 2 == 0 ? entry(caption: long) : tall, slot: .side(of: beside), type: 1) }
        #expect(abs(side.map(\.size.height).reduce(0, +) + MonthSpread.gap * CGFloat(beside - 1) - full) < 0.01, "右边没叠满：\(side.map(\.size))")
        for card in side {
            #expect(card.size.width == sideways.rowWidth)
            #expect(CGRect(origin: .zero, size: card.size).contains(card.photo), "照片出了纸边：\(card.photo)")
        }
    }

    /// 横着的 iPad 上只有一篇的月份：半张版面宽，不用和谁对齐，竖的照片矮一档。
    @Test func loneLeadOnTheSpreadIsHalfWide() {
        let wide = sideways.card(for: entry(caption: long), slot: .lead(alone: true), type: 1)
        let narrow = sideways.card(for: tall, slot: .lead(alone: true), type: 1)
        #expect(wide.size.width == sideways.rowWidth && narrow.size.width == sideways.rowWidth)
        #expect(narrow.size.height < sideways.spreadHeight(type: 1))
        #expect(wide.writing.y > wide.photo.maxY, "横的照片应该在上")
        #expect(narrow.writing.x > narrow.photo.maxX, "竖的照片应该在左")
    }

    /// 竖着的 iPad：头条横贯一整行、照片在左；只有一篇的月份是半张宽、照片在上；余篇两列一样高。
    @Test func uprightLeadSpansTheRow() {
        let lead = upright.card(for: entry(caption: long), slot: .lead(alone: false), type: 1)
        #expect(lead.size.width == upright.cardWidth && lead.writing.x > lead.photo.maxX)
        #expect(lead.photo.size == upright.photoSize(for: entry(caption: long), slot: .lead(alone: false)), "取图的尺寸和贴上去的不一样大")
        let alone = upright.card(for: entry(caption: long), slot: .lead(alone: true), type: 1)
        #expect(alone.size.width == upright.rowWidth && alone.writing.y > alone.photo.maxY)
        let rows = [entry(caption: long), tall, entry(caption: "短")].map { upright.card(for: $0, slot: .row, type: 1) }
        #expect(Set(rows.map(\.size.height)).count == 1 && rows.allSatisfy { $0.size.width == upright.rowWidth })
        #expect(rows[0].size.height == upright.rowHeight(type: 1))
    }

    /// 竖着的 iPad 上并排的两张（两篇的月份、连着两个单篇月）一样高：高的那张说了算，矮的补到一样高。
    @Test func pairedCardsAreEvenlyTall() {
        let pair = [entry(caption: long), tall], least = upright.pairHeight(pair, type: 1)
        let natural = pair.map { upright.card(for: $0, slot: .lead(alone: true), type: 1).size.height }
        #expect(least == natural.max() && natural[0] != natural[1], "一横一竖本来不一样高：\(natural)")
        for entry in pair {
            let card = upright.card(for: entry, slot: .lead(alone: true), type: 1, least: least)
            #expect(abs(card.size.height - least) < 0.01, "\(card.size)")
            #expect(CGRect(origin: .zero, size: card.size).contains(card.photo))
        }
    }

    // MARK: 日历

    /// 日历从本月排到最早写过的那个月，中间没写的月也排上，新的在前：横着一行两个月时并排的总是挨着的两个月。
    @Test func calendarMonthsRunWithoutGaps() {
        func month(_ year: Int, _ month: Int) -> Date { Calendar.diary.dateInterval(of: .month, for: date(year, month, 10))!.start }
        let run = CalendarRun.months(through: [month(2026, 10), month(2026, 7)], today: date(2026, 12, 26))
        #expect(run == [12, 11, 10, 9, 8, 7].map { month(2026, $0) })
        // 跨年。
        #expect(CalendarRun.months(through: [month(2025, 11)], today: date(2026, 2, 3)) == [month(2026, 2), month(2026, 1), month(2025, 12), month(2025, 11)])
        // 一篇都没写：只有本月。
        #expect(CalendarRun.months(through: [], today: date(2026, 12, 26)) == [month(2026, 12)])
        // 照片的日期在以后（相机的钟错了）：从那个月排起，本月也在里面。
        #expect(CalendarRun.months(through: [month(2027, 2)], today: date(2026, 12, 26)) == [month(2027, 2), month(2027, 1), month(2026, 12)])
    }

    /// 一版里没写过的日子的数字合在一张画布上画：哪几天画、各落在第几格正中。
    /// 写过的日子和今天自己有格子（照片、主题色的圆），不在这里画；月初空着的格子也占位置。
    @Test func calendarDayNumbersSitInTheirSlots() {
        let days = (1...31).map { DayStamp(date(2026, 12, $0)) }, today = DayStamp(date(2026, 12, 27)), written = DayStamp(date(2026, 12, 12))
        // 2026 年 12 月 1 日是周二：周一起头时前面空一格。
        let marks = DayNumbers.marks(days: days, leading: 1) { $0 == today || $0 == written ? nil : $0 > today ? .future : .past }
        #expect(marks.count == 29 && !marks.contains { $0.day == 12 || $0.day == 27 })
        #expect(marks.first == DayNumbers.Mark(slot: 1, day: 1, ink: .past))
        #expect(marks.first { $0.day == 26 } == DayNumbers.Mark(slot: 26, day: 26, ink: .past))
        #expect(marks.last == DayNumbers.Mark(slot: 31, day: 31, ink: .future))
        // 七列、正方形的格子、不留缝：第 0 格在左上角，第 7 格换到第二行，第 31 格在第五行第四列。
        #expect(DayNumbers.centre(slot: 0, side: 40) == CGPoint(x: 20, y: 20))
        #expect(DayNumbers.centre(slot: 7, side: 40) == CGPoint(x: 20, y: 60))
        #expect(DayNumbers.centre(slot: 31, side: 40) == CGPoint(x: 140, y: 180))
    }

    // MARK: 地图

    /// 地图上点开一处递上来的那张票：手机上横贯一屏；iPad 上是定宽的一张，竖着时居中，横着时在左下一角。
    @Test func mapTicketFollowsTheRoom() {
        let phone = MapTicketLayout(room: 390), upright = MapTicketLayout(room: 834), sideways = MapTicketLayout(room: 1194)
        #expect(!phone.wide && !phone.corner && phone.width == 390 - MapTicketLayout.margin * 2)
        #expect(upright.wide && !upright.corner && upright.width == 300)
        #expect(sideways.wide && sideways.corner && sideways.width == 300)
        // 字号大了票跟着大，到 1.45 倍为止。
        let large = MapTicketLayout(type: 2, room: 834)
        #expect(large.type == MapTicketLayout.largest && large.width == 300 * MapTicketLayout.largest && large.height == 74 * MapTicketLayout.largest)
        #expect(MapTicketLayout(type: 0.8, room: 390).type == 1)
    }

    // MARK: 搜索和选日期

    /// 时间那一组票：手机上两张现成的一行、那年今日和自己填的各一行；字大了一行一张；iPad 那么宽全排在一行。
    @Test func timePassesShareARowWhenThereIsRoom() {
        typealias Range = SearchView.Range
        #expect(SearchView.timeRows(roomy: false, large: false, recalled: true) == [[.month, .year], [.onThisDay], [.custom]])
        #expect(SearchView.timeRows(roomy: false, large: false, recalled: false) == [[.month, .year], [.custom]])
        #expect(SearchView.timeRows(roomy: false, large: true, recalled: true) == [[.month], [.year], [.onThisDay], [.custom]])
        #expect(SearchView.timeRows(roomy: true, large: false, recalled: true) == [[.month, .year, .onThisDay, .custom]])
        #expect(SearchView.timeRows(roomy: true, large: false, recalled: false) == [[.month, .year, .custom]])
        // 字大了，再宽也是一行一张。
        #expect(SearchView.timeRows(roomy: true, large: true, recalled: false) == [[.month], [.year], [.custom]])
    }

    /// 一行票按份数分宽：自己填的那张要放两个格子和检索键，占 1.6 份；加上间隔正好一行。
    @Test func timePassRowSharesTheWidthByWeight() {
        let widths = TimePassRow.widths(871, weights: [1, 1, 1, 1.6], spacing: 12)
        let total: CGFloat = widths.reduce(0, +) + 36
        #expect(abs(total - 871) < 0.01)
        #expect(widths[0] == widths[1] && widths[1] == widths[2] && abs(widths[3] - widths[0] * 1.6) < 0.01)
        #expect(TimePassRow.widths(358, weights: [1], spacing: 12) == [358])
        #expect(TimePassRow.widths(10, weights: [1, 1, 1], spacing: 12).allSatisfy { $0 == 0 }, "放不下时不出负的宽")
    }

    /// 选日期按“完成”：浏览页上只是写在票上先放着，按票根才检索；已经在看结果了（没有票可放），填好就是筛。
    @Test func doneAppliesTheDatesOnlyWhenAlreadyFiltering() {
        #expect(SearchView.appliesPickedDates(search: true, filtering: false))
        #expect(SearchView.appliesPickedDates(search: false, filtering: true))
        #expect(!SearchView.appliesPickedDates(search: false, filtering: false))
    }

    /// 选日期：点一天填进正在填的那一格，开头填好接着填结尾；两头填反了自己换过来。
    @Test func tappingFillsStartThenEnd() {
        let d7 = DayStamp(date(2026, 10, 7)), d20 = DayStamp(date(2026, 10, 20)), d3 = DayStamp(date(2026, 10, 3))
        var span = DateSpan(from: nil, to: nil, active: .start)
        span.tap(d7)
        #expect(span == DateSpan(from: d7, to: nil, active: .end))
        span.tap(d20)
        #expect(span == DateSpan(from: d7, to: d20, active: .end))
        // 结尾点到开头前面：两头换过来，正在填的跟着刚点的那天走。
        span.tap(d3)
        #expect(span == DateSpan(from: d3, to: d7, active: .start))
    }

    /// 再点一下正在填的那一格里的那天，这一格就空出来：选好一段以后还能改回只选一天。
    @Test func tappingTheFilledDayAgainClearsIt() {
        let d7 = DayStamp(date(2026, 10, 7)), d20 = DayStamp(date(2026, 10, 20)), d12 = DayStamp(date(2026, 10, 12))
        var span = DateSpan(from: d7, to: d20, active: .end)
        span.tap(d20)
        #expect(span == DateSpan(from: d7, to: nil, active: .end), "结尾没空出来")
        // 空出来的那一格接着填。
        span.tap(d12)
        #expect(span == DateSpan(from: d7, to: d12, active: .end))
        // 开头那一格也一样；结尾还在，接着填的还是开头。
        span.active = .start
        span.tap(d7)
        #expect(span == DateSpan(from: nil, to: d12, active: .start))
        // 两格都空了，从开头填起。
        span.clear(.end)
        #expect(span == DateSpan(from: nil, to: nil, active: .start))
    }

    // MARK: 详情页

    /// 横着的 iPad 上打开竖幅照片的一篇，两面并排；横幅的、竖着的 iPad、手机都还是上下排。
    @Test func detailSplitsOnlyForPortraitPhotosOnAWideScreen() throws {
        let wide = CGSize(width: 1194, height: 760)
        #expect(DetailSpread(viewport: wide, ratio: 4.0 / 3) == nil && DetailSpread(viewport: wide, ratio: 1) == nil)
        #expect(DetailSpread(viewport: CGSize(width: 834, height: 1100), ratio: 0.75) == nil)
        #expect(DetailSpread(viewport: CGSize(width: 390, height: 700), ratio: 0.75) == nil)
        // 宽够了但比高还窄（很大的竖屏）不并排；矮得放不下一张卡也不并排。
        #expect(DetailSpread(viewport: CGSize(width: 1024, height: 1366), ratio: 0.75) == nil)
        #expect(DetailSpread(viewport: CGSize(width: 1194, height: 260), ratio: 0.75) == nil)
        let spread = try #require(DetailSpread(viewport: wide, ratio: 0.75))
        // 两面加中间的缝放得下一屏，正面占满一屏的高，背面不超过 560。
        #expect(spread.layout.card.width + DetailSpread.gap + spread.article <= wide.width - SpreadLayout.cardInset * 2 + 0.01)
        #expect(spread.article >= 440 && spread.article <= 560)
        #expect(spread.top >= EntryDetailView.cardTop && spread.top + spread.layout.card.height <= wide.height)
        #expect(abs(spread.layout.photo.width / spread.layout.photo.height - 0.75) < 0.01, "照片没按原比例")
    }

    // MARK: 编辑器

    /// 横着的 iPad 上写字的那一页：照片整张摆在左边、纸在右边，合在一起放得下；窄了就没有左边那一枚。
    @Test func editorPutsThePhotoBesideThePaper() throws {
        #expect(EditorSpread(room: CGSize(width: 834, height: 1000), ratio: 0.75) == nil)
        #expect(EditorSpread(room: CGSize(width: 390, height: 600), ratio: 0.75) == nil)
        let room = CGSize(width: 1194, height: 700)
        for ratio in [0.56, 0.75, 4.0 / 3, 2.4] as [CGFloat] {
            let spread = try #require(EditorSpread(room: room, ratio: ratio))
            #expect(spread.photo <= 480 && spread.photo + EditorSpread.gap + spread.paper <= room.width, "\(ratio)：\(spread.photo)")
            #expect(spread.shift == (spread.photo + EditorSpread.gap) / 2)
        }
        // 键盘升起来纸矮了，照片跟着小；再矮也留得下一枚。
        let open = try #require(EditorSpread(room: room, ratio: 0.75)), typing = try #require(EditorSpread(room: CGSize(width: 1194, height: 330), ratio: 0.75))
        #expect(typing.photo < open.photo)
        let squeezed = try #require(EditorSpread(room: CGSize(width: 1194, height: 40), ratio: 0.75))
        #expect(squeezed.photo == 60 + LiftedStamp.border * 2)
    }

    // MARK: 回顾

    /// 竖着的 iPad 上那年今日排在那幅画右边：两边一样高，明信片那一栏不窄于 300、不超过一半。
    @Test func memoryColumnMatchesTheSceneHeight() {
        let scene = 1 - StampScene.liveTop, room: CGFloat = 834 - Metrics.page * 3
        // 还没量到：先按四成三。
        #expect(MemoryCardLayout.column(besideScene: room, sceneAspect: scene, extra: nil) == (room * 0.43).rounded())
        for extra in [80, 118, 160] as [CGFloat] {
            let card = MemoryCardLayout.column(besideScene: room, sceneAspect: scene, extra: extra)
            #expect(card >= 300 && card <= room / 2)
            // 画的高和明信片那一栏的高差不到一点（宽取了整）。
            #expect(abs((room - card) * scene - (card * MemoryCardLayout.pictureAspect + extra)) < 1.6, "\(extra)：\(card)")
        }
        // 这一栏别的东西太高时不再往窄里收；太矮时不超过一半。
        #expect(MemoryCardLayout.column(besideScene: room, sceneAspect: scene, extra: 500) == 300)
        #expect(MemoryCardLayout.column(besideScene: room, sceneAspect: scene, extra: -400) == room / 2)
        // 同一个 extra 算出来的宽不变：宽不看自己上一次是多少，量一次就定，不会来回跳。
        #expect(MemoryCardLayout.column(besideScene: room, sceneAspect: scene, extra: 118) == MemoryCardLayout.column(besideScene: room, sceneAspect: scene, extra: 118))
    }

    /// 横着的 iPad 上那年今日排在“还没写的照片”左边：明信片的高跟右边那两行一样，宽在 320 到 620 之间；
    /// 右边没有照片（只有一句话）或者还没量到时用手机上的大小。
    @Test func memoryColumnMatchesTheBlanksHeight() {
        #expect(MemoryCardLayout.column(besideBlanks: 0, extra: nil) == 390 && MemoryCardLayout.column(besideBlanks: 480, extra: nil) == 390)
        #expect(MemoryCardLayout.column(besideBlanks: 120, extra: 118) == 390, "右边只有一句话")
        let card = MemoryCardLayout.column(besideBlanks: 480, extra: 118)
        #expect(abs(card * MemoryCardLayout.pictureAspect + 118 - 480) < 1)
        #expect(MemoryCardLayout.column(besideBlanks: 320, extra: 200) == 320 && MemoryCardLayout.column(besideBlanks: 900, extra: 100) == 620)
    }

    // MARK: 长按菜单

    private let pad = CGRect(x: 8, y: 32, width: 1178, height: 786)
    private let menu = CGSize(width: 220, height: 280)

    /// 横着的 iPad 上长按一张大卡：抬起来的就是这张卡，还在原地；票条别在它的侧边靠上，右边放得下在右边，不行在左边。
    @Test func liftedCardKeepsItsPlace() {
        let left = CGRect(x: 12, y: 120, width: 578, height: 420)
        let onLeft = PaperMenuPlacement.lifted(left, menu: menu, in: pad)
        #expect(onLeft.preview == left && onLeft.pinned == .leading)
        #expect(onLeft.menu.minX == left.maxX - PaperMenuPlacement.overlap && onLeft.menu.minY == left.minY + PaperMenuPlacement.inset)
        let right = CGRect(x: 604, y: 120, width: 578, height: 202)
        let onRight = PaperMenuPlacement.lifted(right, menu: menu, in: pad)
        #expect(onRight.preview == right && onRight.pinned == .trailing)
        #expect(onRight.menu.maxX == right.minX + PaperMenuPlacement.overlap)
        // 卡差不多一屏宽：两边都放不下，压在卡的右上角里面。
        let whole = CGRect(x: 12, y: 200, width: 1170, height: 300)
        let inside = PaperMenuPlacement.lifted(whole, menu: menu, in: pad)
        #expect(inside.menu.maxX == whole.maxX - PaperMenuPlacement.inset && whole.contains(inside.menu.origin))
    }

    /// 卡露在屏幕外面一截（滚到一半）：挪进来再抬；票条怎么都在屏幕里。
    @Test func liftedCardAndMenuStayOnScreen() {
        for y in stride(from: -300, through: 900, by: 150) as StrideThrough<CGFloat> {
            for x in [12, 604] as [CGFloat] {
                for height in [202, 420, 640] as [CGFloat] {
                    let place = PaperMenuPlacement.lifted(CGRect(x: x, y: y, width: 578, height: height), menu: menu, in: pad)
                    let card = place.preview ?? .null
                    #expect(pad.contains(card) && card.size == CGSize(width: 578, height: height), "\(x),\(y) \(height)：\(card)")
                    #expect(pad.insetBy(dx: -0.01, dy: -0.01).contains(place.menu), "\(x),\(y) \(height)：\(place.menu)")
                }
            }
        }
    }

    /// 横着的 iPad 上长按一格小的（日历、照片视图）：预览不缩小，票条并排别在它旁边；那一格在右半边，票条就别在预览左边。
    @Test func wideContextMenuSitsBesideThePreview() throws {
        let natural = CGSize(width: 358, height: 420)
        let left = PaperMenuPlacement.context(CGRect(x: 200, y: 300, width: 120, height: 120), preview: natural, menu: menu, in: pad, wide: true)
        let leftPreview = try #require(left.preview)
        #expect(leftPreview.size == natural && left.pinned == .leading)
        #expect(left.menu.minX == leftPreview.maxX - PaperMenuPlacement.overlap && left.menu.minY == leftPreview.minY)
        let right = PaperMenuPlacement.context(CGRect(x: 900, y: 300, width: 120, height: 120), preview: natural, menu: menu, in: pad, wide: true)
        let rightPreview = try #require(right.preview)
        #expect(rightPreview.size == natural && right.pinned == .trailing)
        #expect(right.menu.maxX == rightPreview.minX + PaperMenuPlacement.overlap)
        // 预览盖在被按的那一格上，不为了让出票条的地方跑开。
        #expect(rightPreview.contains(CGPoint(x: 960, y: 360)) && leftPreview.contains(CGPoint(x: 260, y: 360)))
        for place in [left, right] {
            #expect(pad.contains(place.menu) && pad.contains(place.preview ?? .null))
        }
        // 同一格在手机上：上下叠着，票条别在预览的下沿。
        let phone = CGRect(x: 8, y: 67, width: 374, height: 735)
        let stacked = PaperMenuPlacement.context(CGRect(x: 130, y: 200, width: 120, height: 120), preview: natural, menu: menu, in: phone)
        #expect(stacked.menu.minY >= (stacked.preview?.maxY ?? 0) - PaperMenuPlacement.overlap - 0.01)
    }
}
