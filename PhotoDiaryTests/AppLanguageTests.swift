import Testing
import Foundation
@testable import PhotoDiary

/// App 内切换界面语言：代码里取的文字（String(localized:bundle:.app)）跟着变，和系统语言无关。
@MainActor @Suite(.serialized)
struct AppLanguageTests {
    @Test func switchingLanguageChangesCodeStrings() {
        defer { AppLanguage.apply(AppLanguage.stored) }
        AppLanguage.apply(.english)
        #expect(String(localized: "设置", bundle: .app, locale: .app) == "Settings")
        AppLanguage.apply(.japanese)
        #expect(String(localized: "设置", bundle: .app, locale: .app) == "設定")
        AppLanguage.apply(.chinese)
        #expect(String(localized: "设置", bundle: .app, locale: .app) == "设置")
        #expect(String(localized: "主题色", bundle: .app, locale: .app) == "主题色")
        #expect(String(localized: "这周写了 \(3) 篇", bundle: .app, locale: .app) == "这周写了 3 篇")
    }

    /// 列表里“日”的数字在三种语言里都拆得出来（日期印换掉它），照片视图的月份跟着语言走。
    @Test func dayNumberAndMonthInEveryLanguage() throws {
        defer { AppLanguage.apply(AppLanguage.stored) }
        let entry = DiaryEntry(id: "e", caption: "晚霞", keywords: [], creationDate: date(2026, 12, 25), latitude: nil, longitude: nil,
                               mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: "Höfn")
        // 数字和星期谁在前由系统的语言数据决定，不同系统版本不一样：只认数字拆出来了，别的字一个不少。
        for (language, weekday, map, month) in [(AppLanguage.chinese, "周五", "在地图上看", "12月 2026"),
                                                (.japanese, "金", "地図で見る", "12月 2026"),
                                                (.english, "Fri", "Show on Map", "December 2026")] {
            AppLanguage.apply(language)
            let parts = try #require(EntryMeta.sealed(entry, today: entry.day))
            #expect(parts.day == "25")
            #expect((parts.before + parts.after).contains(weekday) && parts.after.hasSuffix("· Höfn"), "\(language)：\(parts)")
            #expect((parts.before + parts.day + parts.after).filter { !$0.isWhitespace } == EntryMeta.line(entry).filter { !$0.isWhitespace })
            #expect(DiaryDates.monthAndYear(entry.displayDate) == month)
            #expect(String(localized: "在地图上看", bundle: .app, locale: .app) == map)
        }
    }
}
