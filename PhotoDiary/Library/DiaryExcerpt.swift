import Foundation

/// 首页、回顾里一篇日记露出来的字：第一句，后面要么是同一段的余文，要么是隔了多久、最近一次写的那段。
///
/// 只在已有的解析结果（displaySegments）上挑，不重新解析说明。
///
///     第一次在冰岛拍日落，等了一个小时才等到云散开。     ← title
///     3 年后                                             ← later.when
///     现在才想起来，那天在车里等我的人也等了一个小时。   ← later.text
struct DiaryExcerpt: Equatable {
    /// 第一句；只有标签时是那一行标签。
    var title: String
    /// 只写过一次：第一句之后的余文（可能为空）。
    var rest: String
    /// 写过不止一次：最近一次写的那段，和它离第一次隔了多久。
    var later: Later?
    /// 正文全是标签，title 是标签行。
    var isTagsOnly = false

    struct Later: Equatable {
        /// “3 年后”“同一天”；说不出间隔时是那段的日期，再没有就是“未注明日期”。
        var when: String
        var text: String
    }

    init(title: String, rest: String = "", later: Later? = nil, isTagsOnly: Bool = false) {
        self.title = title
        self.rest = rest
        self.later = later
        self.isTagsOnly = isTagsOnly
    }

    init(_ entry: DiaryEntry) {
        // 行尾标签剥掉后只剩空的段落（只有标签、只有日期行）不算有字。
        let readable = entry.displaySegments.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard let first = readable.first else {
            self.init(title: entry.tagLine, isTagsOnly: !entry.tags.isEmpty)
            return
        }
        let split = CaptionFormat.splitTitle(first.text)
        guard readable.count > 1, let last = readable.last else {
            self.init(title: split.title, rest: split.rest)
            return
        }
        self.init(title: split.title, later: Later(when: Self.when(from: first.date, to: last.date), text: last.text))
    }

    /// 两次书写隔了多久。两个日期都知道、顺序也对才算间隔；绝不拿拍摄日代替不知道的写作日。
    static func when(from first: DayStamp?, to last: DayStamp?) -> String {
        guard let last else { return String(localized: "未注明日期", bundle: .app, locale: .app) }
        return DiaryDates.gap(from: first, to: last).relative
    }
}
