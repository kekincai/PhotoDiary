import Testing
import Foundation
@testable import PhotoDiary

/// 日期的几条口径：那年今日、往后数几天、一天的起止、一周七天。iPhone、Watch、小组件、搜索都从 `DayStamp` 取这一份。
struct DayStampTests {
    private func day(_ year: Int, _ month: Int, _ day: Int) -> DayStamp { DayStamp(year: year, month: month, day: day)! }

    // MARK: 那年今日

    @Test func onThisDayIsSameMonthAndDayOfAnEarlierYear() {
        let today = day(2026, 10, 31)
        #expect(day(2025, 10, 31).isOnThisDay(of: today))
        #expect(day(2019, 10, 31).isOnThisDay(of: today))
        #expect(!today.isOnThisDay(of: today)) // 今天写的不算
        #expect(!day(2027, 10, 31).isOnThisDay(of: today)) // 日期在以后的照片不算
        #expect(!day(2025, 10, 30).isOnThisDay(of: today))
        #expect(!day(2025, 11, 30).isOnThisDay(of: today))
    }

    /// 2 月 29 日拍的，只在闰年的 2 月 29 日出现；平年的 2 月 28 日、3 月 1 日都不带它。
    @Test func leapDayOnlyComesBackOnLeapDays() {
        let leap = day(2024, 2, 29)
        #expect(leap.isOnThisDay(of: day(2028, 2, 29)))
        #expect(!leap.isOnThisDay(of: day(2026, 2, 28)))
        #expect(!leap.isOnThisDay(of: day(2026, 3, 1)))
    }

    // MARK: 往后数几天

    @Test func addingDaysCrossesMonthsAndYears() {
        #expect(day(2026, 10, 31).adding(days: 1) == day(2026, 11, 1))
        #expect(day(2026, 12, 31).adding(days: 1) == day(2027, 1, 1))
        #expect(day(2026, 3, 1).adding(days: -1) == day(2026, 2, 28))
        #expect(day(2028, 3, 1).adding(days: -1) == day(2028, 2, 29))
        #expect(day(2026, 10, 31).adding(days: 0) == day(2026, 10, 31))
        #expect(day(2026, 10, 31).adding(days: 7).days(to: day(2026, 10, 31)) == -7)
    }

    /// 小组件排一周的那年今日：从今天起连着七天，不跳不重。
    @Test func widgetUpcomingDaysAreConsecutive() {
        let days = WidgetSnapshot.upcomingDays(from: day(2026, 12, 29))
        #expect(days.count == WidgetSnapshot.days)
        #expect(days.first == day(2026, 12, 29))
        #expect(zip(days, days.dropFirst()).allSatisfy { $0.days(to: $1) == 1 })
    }

    // MARK: 一天的起止

    @Test func startAndEndBracketTheWholeDay() {
        let d = day(2026, 10, 31), cal = Calendar.diary
        #expect(cal.dateComponents([.hour, .minute, .second], from: d.start) == DateComponents(hour: 0, minute: 0, second: 0))
        #expect(DayStamp(d.start) == d)
        #expect(DayStamp(d.end) == d)
        #expect(DayStamp(d.end.addingTimeInterval(1)) == d.adding(days: 1)) // 最后一刻再过一秒就是第二天
        #expect(d.start < d.date && d.date < d.end)
    }

    /// 半开的“这一天”（问照片库要某一天的照片）和闭区间的起止是同一条边界。
    @Test func dayPhotosRangeUsesTheSameBoundaries() {
        let d = day(2026, 10, 31), range = DayPhotos.range(of: d)
        #expect(range.lowerBound == d.start)
        #expect(range.upperBound == d.end.addingTimeInterval(1))
        #expect(range.upperBound == d.adding(days: 1).start)
    }

    /// 搜索的日期范围：起始日的零点到结束日的最后一刻，两头的照片都筛得到。
    @Test func searchFilterCoversBothEndDays() {
        let from = day(2026, 10, 1), to = day(2026, 10, 31)
        let range = SearchFilter(days: from...to).dateRange!
        #expect(range.lowerBound == from.start && range.upperBound == to.end)
        #expect(range.contains(from.start) && range.contains(to.end))
        #expect(!range.contains(from.start.addingTimeInterval(-1)))
        #expect(!range.contains(to.end.addingTimeInterval(1)))
        #expect(SearchFilter(keywords: ["海"]).dateRange == nil)
        // 只有一天也是一整天。
        let one = SearchFilter(days: to...to).dateRange!
        #expect(one.upperBound.timeIntervalSince(one.lowerBound) == 86_399)
    }

    // MARK: 一周七天

    /// 2026-10-31 是周六。一周从周一起是 10-26 … 11-01，从周日起是 10-25 … 10-31。
    @Test func weekStartsOnTheCalendarsFirstWeekday() {
        var monday = Calendar.diary
        monday.firstWeekday = 2
        let week = monday.week(containing: day(2026, 10, 31).date)
        #expect(week.first == day(2026, 10, 26) && week.last == day(2026, 11, 1))
        #expect(week.count == 7)
        #expect(zip(week, week.dropFirst()).allSatisfy { $0.days(to: $1) == 1 })

        var sunday = Calendar.diary
        sunday.firstWeekday = 1
        let other = sunday.week(containing: day(2026, 10, 31).date)
        #expect(other.first == day(2026, 10, 25) && other.last == day(2026, 10, 31))
    }

    /// 一周里的哪一刻问，得到的都是同一周。
    @Test func everyMomentOfAWeekGivesTheSameWeek() {
        var cal = Calendar.diary
        cal.firstWeekday = 2
        let monday = day(2026, 10, 26), sunday = day(2026, 11, 1)
        let expected = cal.week(containing: monday.date)
        #expect(cal.week(containing: monday.start) == expected)
        #expect(cal.week(containing: sunday.end) == expected)
        #expect(cal.week(containing: sunday.end.addingTimeInterval(1)).first == day(2026, 11, 2))
    }
}

/// 标签名的清洗和“算同一个词”的口径：搜索、标签建议、改名都走这一份。
struct TagInputTests {
    @Test func typedTagNameLosesHashesAndSpace() {
        #expect(CaptionFormat.tagName(typed: "#旅行#") == "旅行")
        #expect(CaptionFormat.tagName(typed: "＃旅行") == "旅行") // 全角井号
        #expect(CaptionFormat.tagName(typed: "  # 旅行 #\n") == "旅行")
        #expect(CaptionFormat.tagName(typed: "旅行") == "旅行")
        #expect(CaptionFormat.tagName(typed: "road trip") == "road trip") // 中间的空格是名字的一部分
        #expect(CaptionFormat.tagName(typed: "#") == "")
        #expect(CaptionFormat.tagName(typed: "   ") == "")
    }

    /// 清洗完的名字合不合规另算：中间带 # 的仍然不行。
    @Test func cleanedNameStillHasToBeValid() {
        #expect(CaptionFormat.isValidTagName(CaptionFormat.tagName(typed: " #海边# ")))
        #expect(!CaptionFormat.isValidTagName(CaptionFormat.tagName(typed: "#海#边#")))
        #expect(!CaptionFormat.isValidTagName(CaptionFormat.tagName(typed: "##")))
    }

    @Test func looseMatchingIgnoresCaseWidthAndAccents() {
        #expect("Kamakura".matchesLoosely("ＫＡＭＡＫＵＲＡ"))
        #expect("café".matchesLoosely("CAFE"))
        #expect(!"Kamakura".matchesLoosely("Kamakur"))
        #expect(!"镰仓".matchesLoosely("京都"))

        #expect("去了 Kamakura 的海边".containsLoosely("ｋａｍａｋｕｒａ"))
        #expect("一杯 Café au lait".containsLoosely("cafe"))
        #expect(!"海边".containsLoosely("山"))
        #expect(!"海边".containsLoosely("")) // 空的词什么都搜不到
    }
}
