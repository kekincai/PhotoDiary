import CoreGraphics
import SealKit

/// App 里的印章落在哪、长什么样，见 docs/seal-design.md“App 里的印章”。
/// 只放判定规则（纯函数，可单测）；画法在 SealInk、SealViews。
nonisolated enum SealPlaces {
    /// 详情页段尾那枚“今天写的”小印落在哪一段（`displaySegments` 的序号），没有就是 nil。
    ///
    /// 只认说明里记下的写作日期（每段末尾的“— 2026.12.18”）：App 里新写、追加都会写上，第一段也一样；
    /// 拍摄日和写作日相同时详情页不注明“写于”，但日期行照样在。没有日期行的段（在别处写的）判定不了，不盖。
    /// 不拿拍摄日顶替。几段都是今天写的，只盖最后一段：一屏最多一枚。
    static func todaySegment(in segments: [DiarySegment], today: DayStamp) -> Int? {
        segments.lastIndex { $0.date == today }
    }

    /// 列表里这一篇的日期、日历里这一格要不要盖上今天的印：今天拍的照片，写过了。
    ///
    /// 印代替的是日期里的数字，所以只看拍摄日是今天的：今天给三年前的照片追加，那一行还是三年前的日期，不能换成今天。
    /// 今天拍的照片有说明，只能是今天写的，不用再看写作日期行。
    static func sealsDate(of entry: DiaryEntry, today: DayStamp) -> Bool {
        entry.day == today
    }
}
