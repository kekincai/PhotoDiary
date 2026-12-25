import Foundation

/// 一个不带时区的日历日，用于说明里的写作时间行（— YYYY.MM.DD）。
nonisolated struct DayStamp: Hashable, Comparable, Codable, Sendable {
    var year: Int
    var month: Int
    var day: Int

    init?(year: Int, month: Int, day: Int) {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard (1...12).contains(month), (1...31).contains(day),
              components.isValidDate(in: Calendar.diary) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date, calendar: Calendar = .diary) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        year = c.year ?? 1970
        month = c.month ?? 1
        day = c.day ?? 1
    }

    static var today: DayStamp { DayStamp(.now) }

    var date: Date {
        Calendar.diary.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    /// 写入说明时使用的格式，定死不改：2026.10.31
    var captionString: String {
        String(format: "%04d.%02d.%02d", year, month, day)
    }

    func days(to other: DayStamp) -> Int {
        Calendar.diary.dateComponents([.day], from: date, to: other.date).day ?? 0
    }

    /// 往后几天（负数往前）。
    func adding(days: Int) -> DayStamp {
        DayStamp(Calendar.diary.date(byAdding: .day, value: days, to: date) ?? date)
    }

    /// 那年今日的口径：这一天是 `today` 往年的同月同日。iPhone、Watch、小组件都按这一条挑。
    func isOnThisDay(of today: DayStamp) -> Bool {
        month == today.month && day == today.day && year < today.year
    }

    /// 这一天的零点。
    var start: Date { Calendar.diary.startOfDay(for: date) }

    /// 这一天的最后一刻：第二天零点前一秒。按整天筛选的闭区间（搜索的日期范围）用它收尾。
    var end: Date {
        Calendar.diary.date(byAdding: .day, value: 1, to: start)?.addingTimeInterval(-1) ?? date
    }

    static func < (lhs: DayStamp, rhs: DayStamp) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

nonisolated extension Calendar {
    /// 日记用的公历；一周从哪天开始由 `diaryFirstWeekday` 决定（启动时和系统的地区设置改动时写入）。
    static var diary: Calendar {
        var c = base
        c.firstWeekday = diaryFirstWeekday
        return c
    }

    /// 系统设置里的一周从哪天开始：地区的习惯，或用户在“语言与地区”里自己选的。
    static var systemFirstWeekday: Int { Calendar.autoupdatingCurrent.firstWeekday }

    /// 1 = 周日，2 = 周一，7 = 周六。App 跟系统走，Watch 跟 iPhone 的快照。只在主线程改，各处读；写入后要重算按周归并的数据（DiaryStore.weekStartChanged）。
    nonisolated(unsafe) static var diaryFirstWeekday = 2

    /// 时区跟着系统走（autoupdating）：App 留在后台时坐飞机换了时区，“今天”和写进说明的日期也跟着换。
    private static let base: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "zh_CN")
        c.timeZone = .autoupdatingCurrent
        return c
    }()

    /// 这一刻所在那一周的七天，从本日历的一周起始日排起。
    func week(containing date: Date) -> [DayStamp] {
        let start = dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return (0..<7).map { DayStamp(self.date(byAdding: .day, value: $0, to: start) ?? start) }
    }

    /// 月份第一天前面要空出的格子数（按本日历的一周起始日）。
    func leadingBlanks(before firstDay: Date) -> Int {
        (component(.weekday, from: firstDay) - firstWeekday + 7) % 7
    }
}
