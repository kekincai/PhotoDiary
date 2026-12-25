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

    /// 列表里数字旁边的周几、照片视图的月份跟着语言走。
    @Test func weekdayAndMonthInEveryLanguage() {
        defer { AppLanguage.apply(AppLanguage.stored) }
        let entry = DiaryEntry(id: "e", caption: "晚霞", keywords: [], creationDate: date(2026, 12, 25), latitude: nil, longitude: nil,
                               mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: "Höfn")
        for (language, weekday, map, month) in [(AppLanguage.chinese, "周五", "在地图上看", "12月 2026"),
                                                (.japanese, "金", "地図で見る", "12月 2026"),
                                                (.english, "Fri", "Show on Map", "December 2026")] {
            AppLanguage.apply(language)
            #expect(DiaryDates.weekday(entry.displayDate) == weekday)
            #expect(DiaryDates.monthAndYear(entry.displayDate) == month)
            #expect(String(localized: "在地图上看", bundle: .app, locale: .app) == map)
        }
    }

    /// 按语言找文字包：有翻译的语言各有一包，包里查得到那种语言的字；没有的语言是 nil，调用方自己退回主包。
    @Test func languageBundleHoldsThatLanguage() {
        #expect(Bundle.language("en")?.localizedString(forKey: "设置", value: nil, table: nil) == "Settings")
        #expect(Bundle.language("ja")?.localizedString(forKey: "设置", value: nil, table: nil) == "設定")
        #expect(Bundle.language("fr") == nil)
        #expect(Bundle.language("") == nil)
    }

    /// 界面的 locale：语言是选的那种，地区跟系统；系统没有地区时只有语言。
    @Test func interfaceLocaleKeepsTheSystemRegion() {
        #expect(Locale.interface("en", region: "JP").identifier == "en_JP")
        #expect(Locale.interface("zh-Hans", region: "CN").language.languageCode == .chinese)
        #expect(Locale.interface("zh-Hans", region: "CN").region?.identifier == "CN")
        #expect(Locale.interface("ja", region: nil).identifier == "ja")
        for language in [AppLanguage.chinese, .japanese, .english] {
            #expect(language.locale == Locale.interface(language.rawValue))
            #expect(language.locale.region == Locale.current.region)
        }
    }
}
