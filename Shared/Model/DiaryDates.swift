import Foundation

// MARK: 日期文案（iPhone 和 Apple Watch 共用）

extension DateFormatter {
    private static var localizedCache: [String: DateFormatter] = [:]

    /// 按界面语言排列的格式（模板，如 "MMMd"）。
    /// `timeZone` 不传就跟系统走。
    static func localized(_ template: String, timeZone: TimeZone? = nil) -> DateFormatter {
        let key = timeZone.map { "\(template)|\($0.identifier)" } ?? template
        if let f = localizedCache[key] { return f }
        let f = DateFormatter()
        f.locale = DiaryDates.locale
        f.calendar = .diary
        f.timeZone = timeZone ?? .autoupdatingCurrent
        f.setLocalizedDateFormatFromTemplate(template)
        localizedCache[key] = f
        return f
    }

    static func resetLocalized() { localizedCache.removeAll() }
}

enum DiaryDates {
    /// 界面语言对应的地区。设置里切换语言时由 AppLanguage 改写；Watch 用系统当前的。
    static var locale: Locale = .autoupdatingCurrent {
        didSet { DateFormatter.resetLocalized() }
    }

    private static func format(_ template: String, _ date: Date) -> String {
        DateFormatter.localized(template).string(from: date)
    }

    /// 10月20日 周二 / 10月20日(火) / Tue, Oct 20
    static func dayTitle(_ date: Date) -> String { format("MMMdEEE", date) }
    /// 2023年10月31日 周二
    static func fullWithWeekday(_ date: Date) -> String { format("yMMMdEEE", date) }
    static func weekday(_ date: Date) -> String { format("EEE", date) }
    /// 月份标题下面每篇只写日和星期：31日 周二 / 31日(火) / Tue 31
    static func dayOfMonth(_ date: Date) -> String { format("dEEE", date) }
    static func short(_ day: DayStamp) -> String { format("MMMd", day.date) }
    static func full(_ day: DayStamp) -> String { format("yMMMd", day.date) }
    /// 日期范围，重复的部分只写一次：10月3日至12日 / Oct 3 – 12；不在今年才写年份。
    static func range(_ from: DayStamp, _ to: DayStamp) -> String {
        let thisYear = from.year == DayStamp.today.year && to.year == DayStamp.today.year
        if from == to { return thisYear ? short(from) : full(from) }
        let f = DateIntervalFormatter()
        f.locale = locale
        f.calendar = .diary
        f.timeZone = .autoupdatingCurrent
        f.dateTemplate = thisYear ? "MMMd" : "yMMMd"
        return f.string(from: from.date, to: to.date)
    }
    /// 月份标题：10月 / October
    static func monthName(_ date: Date) -> String {
        locale.language.languageCode == .english ? format("LLLL", date) : format("MMM", date)
    }
    static func yearMonth(_ date: Date) -> String { format("yMMMM", date) }
    /// 照片视图滚动时的月份：12月 2026 / December 2026（月在前，和月份标题一样）
    static func monthAndYear(_ date: Date) -> String { "\(monthName(date)) \(year(date))" }
    /// 只写数字：2026
    static func year(_ date: Date) -> String { String(Calendar.diary.component(.year, from: date)) }
    /// 邮戳上的日期，只写数字，月日的先后跟界面语言的地区走：12.24
    static func postmark(_ date: Date) -> String {
        format("Md", date).split { !$0.isNumber }.joined(separator: ".")
    }
    /// 拍摄时间，读给 VoiceOver：10月30日 19:20
    static func dayAndTime(_ date: Date) -> String { format("MMMdjmm", date) }
    /// 14:24 / 2:24 PM
    static func time(_ date: Date) -> String { format("jmm", date) }
    /// 一篇日记的时间：照片是几点拍的，按拍摄地当地时间（和照片日期一样）。没有拍摄时间就没有。
    static func time(of entry: DiaryEntry) -> String? {
        entry.creationDate.map {
            DateFormatter.localized("jmm", timeZone: entry.timeZoneID.flatMap(TimeZone.init(identifier:))).string(from: $0)
        }
    }
    /// 多久以前：3 分钟前 / 3 minutes ago（按界面语言，不跟系统语言）。
    static func relative(_ date: Date, to now: Date = .now) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = locale
        f.calendar = .diary
        f.unitsStyle = .full
        f.dateTimeStyle = .named
        return f.localizedString(for: date, relativeTo: now)
    }
    /// 一年十二个月的简写：J F M… / 1月 2月…
    static var veryShortMonthSymbols: [String] {
        DateFormatter.localized("MMMMM").veryShortStandaloneMonthSymbols ?? []
    }

    /// 日历、本周写作的星期行，从一周的第一天开始：一 二 … 日 / 月 火 … / M T …
    static var weekdaySymbols: [String] {
        let symbols = DateFormatter.localized("EEEEE").veryShortStandaloneWeekdaySymbols ?? []
        let first = Calendar.diary.firstWeekday - 1
        guard symbols.count == 7 else { return symbols }
        return Array(symbols[first...] + symbols[..<first])
    }

    /// 星期行里第 column 列是不是周末（周六、周日）。
    static func isWeekend(column: Int) -> Bool {
        let weekday = (column + Calendar.diary.firstWeekday - 1) % 7 + 1
        return weekday == 1 || weekday == 7
    }

    /// 段落之间的分隔：（“两天后”，“10月22日”）。
    /// 不知道前一段哪天写的，或者日期倒过来了（别处改过说明），说不出隔了多久：只写这一段的日期，第二项为空。
    static func gap(from previous: DayStamp?, to day: DayStamp) -> (relative: String, date: String) {
        guard let previous, previous <= day else { return (dated(day, relativeTo: nil), "") }
        let n = previous.days(to: day)
        let relative: String
        switch n {
        case ..<1: relative = String(localized: "同一天", bundle: .app, locale: .app)
        case 1: relative = String(localized: "第二天", bundle: .app, locale: .app)
        case 2: relative = String(localized: "两天后", bundle: .app, locale: .app)
        case 3..<30: relative = String(localized: "\(n) 天后", bundle: .app, locale: .app)
        case 30..<365: relative = String(localized: "\(n / 30) 个月后", bundle: .app, locale: .app)
        default: relative = String(localized: "\(n / 365) 年后", bundle: .app, locale: .app)
        }
        return (relative, dated(day, relativeTo: previous))
    }

    /// 同一年只写月日，跨年才带年份。不给参照的那天就和今年比。
    static func dated(_ day: DayStamp, relativeTo other: DayStamp? = nil) -> String {
        day.year == (other?.year ?? DayStamp.today.year) ? short(day) : full(day)
    }

    /// “3 年前的今天”
    static func onThisDay(_ day: DayStamp) -> String {
        String(localized: "\(DayStamp.today.year - day.year) 年前的今天", bundle: .app, locale: .app)
    }
}
