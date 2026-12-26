import Testing
import Foundation
import CoreGraphics
import SwiftUI
@testable import PhotoDiary

/// 首页每篇露出来的字：第一句，后面是同一段的余文，或者隔了多久、最近一次写的那段。
struct DiaryExcerptTests {
    private func entry(_ caption: String, on day: Date = date(2023, 10, 31)) -> DiaryEntry {
        DiaryEntry(id: "x", caption: caption, keywords: [], creationDate: day, latitude: nil, longitude: nil,
                   mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3)
    }

    private func day(_ y: Int, _ m: Int, _ d: Int) -> DayStamp { DayStamp(year: y, month: m, day: d)! }

    @Test func singleSentenceHasNothingElse() {
        let e = DiaryExcerpt(entry("买到了熟透的无花果。\n— 2023.10.31"))
        #expect(e == DiaryExcerpt(title: "买到了熟透的无花果。"))
    }

    @Test func oneLongParagraphKeepsTheRestWithoutRepeatingTheTitle() {
        let e = DiaryExcerpt(entry("第一次在冰岛拍日落。等了一个小时才等到云散开。\n— 2023.10.31"))
        #expect(e.title == "第一次在冰岛拍日落。")
        #expect(e.rest == "等了一个小时才等到云散开。")
        #expect(e.later == nil)
    }

    /// 写了三次：首页比较第一次和最近一次（隔三年），中间那次不露出来。
    @Test func laterWritingShowsGapFromFirstToLast() {
        let e = DiaryExcerpt(entry("""
        第一次在冰岛拍日落，等了一个小时才等到云散开。
        — 2023.10.31

        中间想起一次。
        — 2024.05.01

        现在才想起来，那天在车里等我的人也等了一个小时。
        — 2026.10.31
        """))
        #expect(e.title == "第一次在冰岛拍日落，等了一个小时才等到云散开。")
        #expect(e.rest.isEmpty)
        #expect(e.later == .init(when: "3 年后", text: "现在才想起来，那天在车里等我的人也等了一个小时。"))
    }

    @Test func sameDayWritingSaysSameDay() {
        let e = DiaryExcerpt(entry("早上。\n— 2023.10.31\n\n晚上又写。\n— 2023.10.31"))
        #expect(e.later?.when == "同一天")
    }

    /// 不知道第一次哪天写的、或者日期倒过来了：只写后一段的日期，绝不拿拍摄日去算间隔。
    @Test func unknownOrReversedStartShowsOnlyTheLaterDate() {
        // 说明里日期行是一段的结尾，没日期的开头会并进后面那段，解析不出“第一段没日期”；直接测间隔。
        #expect(DiaryExcerpt.when(from: nil, to: day(2024, 5, 1)) == DiaryDates.full(day(2024, 5, 1)))
        let merged = DiaryExcerpt(entry("别处写的，没有日期行\n\n后来补的。\n— 2024.05.01"))
        #expect(merged.later == nil)
        let reversed = DiaryExcerpt(entry("先写的。\n— 2026.10.31\n\n日期更早。\n— 2024.05.01"))
        #expect(reversed.later?.when == DiaryDates.full(day(2024, 5, 1)))
        #expect(reversed.later?.when.contains("后") == false)
    }

    @Test func laterWithoutDateSaysUndated() {
        let e = DiaryExcerpt(entry("先写的。\n— 2023.10.31\n\n后来没注明日期"))
        #expect(e.later == .init(when: "未注明日期", text: "后来没注明日期"))
    }

    @Test func tagsOnlyShowsTheTagLine() {
        let e = DiaryExcerpt(entry("#旅行# #京都#\n— 2023.10.31"))
        #expect(e.isTagsOnly)
        #expect(e.title == "#旅行#  #京都#")
        #expect(e.later == nil)
    }

    /// 第一段只有标签：从第一段有字的开始摘，不让空段占位。
    @Test func skipsSegmentsThatAreOnlyTags() {
        let e = DiaryExcerpt(entry("#旅行#\n— 2023.10.30\n\n第二次写才有字。后面还有。\n— 2023.10.31"))
        #expect(e.title == "第二次写才有字。")
        #expect(e.rest == "后面还有。")
        #expect(e.later == nil)
        #expect(!e.isTagsOnly)
    }

    @Test func gapIsOnlyRelativeWhenDatesAreInOrder() {
        let forward = DiaryDates.gap(from: day(2023, 10, 31), to: day(2026, 10, 31))
        #expect(forward.relative == "3 年后")
        let backward = DiaryDates.gap(from: day(2026, 10, 31), to: day(2024, 5, 1))
        #expect(backward.relative == DiaryDates.full(day(2024, 5, 1)))
        #expect(backward.date.isEmpty)
    }

    /// 标签页、地点页的卡片：今年的只写月日，往年的带年份，不然同一天的两篇分不出是哪年。
    @Test func cardDateCarriesTheYearUnlessItIsThisYear() {
        let today = DayStamp.today
        let thisYear = day(today.year, 3, 5), earlier = day(today.year - 1, 3, 5)
        #expect(DiaryDates.dated(thisYear) == DiaryDates.short(thisYear))
        #expect(DiaryDates.dated(earlier) == DiaryDates.full(earlier))
        #expect(DiaryDates.dated(earlier) != DiaryDates.dated(thisYear))
    }

    /// 读给 VoiceOver：分得出第一次写的和后来写的。
    @Test func spokenSummaryTellsWhenTheLaterWritingCame() {
        let spoken = entry("第一段。\n— 2023.10.31\n\n第二段\n— 2023.11.05").spokenSummary
        #expect(spoken.contains("第一段。"))
        #expect(spoken.contains("5 天后：第二段"))
    }
}

/// 追加保存回来，新的那段要不要滚出来。
struct AppendScrollTests {
    @Test func staysPutWhenTheNewParagraphIsAlreadyVisible() {
        #expect(AppendScroll.anchor(segmentTop: 400, segmentHeight: 80, visibleTop: 100, visibleBottom: 700) == nil)
    }

    @Test func scrollsWhenTheFirstLineIsBelowTheButtons() {
        let anchor = AppendScroll.anchor(segmentTop: 680, segmentHeight: 80, visibleTop: 100, visibleBottom: 700)
        #expect(anchor != nil)
        // 短段放在中间偏上，带上前一段的末尾。
        #expect((anchor?.y ?? 0) > 0.3)
    }

    @Test func longParagraphAlignsItsStart() {
        let anchor = AppendScroll.anchor(segmentTop: 1600, segmentHeight: 900, visibleTop: 100, visibleBottom: 700)
        #expect((anchor?.y ?? 1) < 0.2)
    }

    @Test func scrollsBackWhenAboveTheView() {
        #expect(AppendScroll.anchor(segmentTop: 20, segmentHeight: 80, visibleTop: 100, visibleBottom: 700) != nil)
    }
}

/// 首页按照片拍摄月份分组：今天给旧照片追加，照片还在原来那个月；删掉一个月的第一篇，下一篇接替开篇。
struct MonthSpreadDataTests {
    @Test func appendingTodayKeepsThePhotoInItsMonth() async throws {
        let library = FakeLibrary()
        library.seed("old", caption: "三年前\n— 2023.10.31\n\n今天再写\n— 2026.10.31", date: date(2023, 10, 31))
        library.seed("new", caption: "这个月\n— 2026.10.30", date: date(2026, 10, 30))
        let store = await startedStore(library)
        #expect(store.months.map(\.id) == ["2026-10", "2023-10"])
        #expect(store.months.last?.entries.map(\.id) == ["old"])
    }

    @Test func nextEntryBecomesTheOpeningWhenTheFirstIsDeleted() async throws {
        let library = FakeLibrary()
        library.seed("first", caption: "第一篇", date: date(2026, 10, 30))
        library.seed("second", caption: "第二篇", date: date(2026, 10, 20))
        library.seed("third", caption: "第三篇", date: date(2026, 10, 10))
        let store = await startedStore(library)
        #expect(store.months.first?.entries.first?.id == "first")
        #expect(store.months.first?.entries.count == 3)
        try await store.delete(id: "first")
        #expect(await eventually { store.months.first?.entries.first?.id == "second" })
        #expect(store.months.first?.entries.count == 2)
    }

    /// 开篇照片按原比例完整显示：竖图不会被拉宽，宽图不会超出高度上限，没有尺寸时按 4:3 占位。
    @Test func openingPhotoKeepsItsProportions() {
        let layout = SpreadLayout(width: 390, viewportHeight: 700)
        func photo(_ w: Int, _ h: Int) -> DiaryEntry {
            DiaryEntry(id: "p", caption: "字", keywords: [], creationDate: date(2026, 10, 1), latitude: nil, longitude: nil,
                       mediaKind: .photo, isCloudShared: false, pixelWidth: w, pixelHeight: h)
        }
        let landscape = layout.photoSize(for: photo(4032, 3024), isLead: true)
        // 明信片：左右各留 12，照片四周再留一圈 12 的纸边。
        #expect(landscape.width == 390 - 24 - ReplyCardLayout.leadMargin * 2)
        // 取图的尺寸取整到点。
        #expect(abs(landscape.height - landscape.width * 3 / 4) <= 0.5)
        let portrait = layout.photoSize(for: photo(3024, 4032), isLead: true)
        #expect(portrait.height == (700 * 0.48).rounded())
        #expect(abs(portrait.width / portrait.height - 0.75) < 0.01)
        let unknown = layout.photoSize(for: photo(0, 0), isLead: true)
        #expect(abs(unknown.width / unknown.height - 4 / 3) < 0.01)
    }
}
