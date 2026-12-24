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

    /// 一个日子的日期印（`DateSeal`）长什么样：“这周”那一行写了的那天、锁屏小组件。
    struct Stamp: Hashable, Sendable {
        var seed: UInt32
        var pressure: CGFloat
        /// 转角（度），−6…6。
        var degrees: Double

        func style(tone: SealInk.Tone) -> SealInk.Style {
            SealInk.Style(seed: seed, pressure: pressure, tone: tone)
        }
    }

    /// 由日期派生，同一天永远是同一枚（不随刷新闪），相邻两天的种子、角度、轻重都不一样。
    static func stamp(for day: DayStamp) -> Stamp {
        // lowbias32 整数哈希：日期只差一天，结果也差得开。
        var x = UInt32(truncatingIfNeeded: day.year &* 372 &+ day.month &* 31 &+ day.day)
        x ^= x >> 16
        x &*= 0x7feb_352d
        x ^= x >> 15
        x &*= 0x846c_a68b
        x ^= x >> 16
        let degrees = Double(Int(x % 13) - 6)
        let pressure = 0.8 + CGFloat((x >> 8) % 16) / 100
        return Stamp(seed: x, pressure: pressure, degrees: degrees)
    }
}
