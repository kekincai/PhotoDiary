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
        #expect(String(localized: "周一", bundle: .app, locale: .app) == "周一")
        #expect(String(localized: "这周写了 \(3) 篇", bundle: .app, locale: .app) == "这周写了 3 篇")
    }

    @Test func launchMonthsFollowTheCalendarAndAppLanguage() throws {
        defer { AppLanguage.apply(AppLanguage.stored) }
        AppLanguage.apply(.chinese)
        let december = try #require(DayStamp(year: 2026, month: 12, day: 31)).date
        let january = try #require(DayStamp(year: 2027, month: 1, day: 1)).date
        let standard = LaunchMonths(start: 0, now: december)
        #expect(standard.first == "1996年9月")
        #expect(standard.current == "2026年12月")
        let next = LaunchMonths(start: 200102, now: january)
        #expect(next.first == "2001年2月")
        #expect(next.current == "2027年1月")
        #expect(LaunchMonths(start: 199613, now: december).first == standard.first)
        AppLanguage.apply(.english)
        #expect(LaunchMonths(start: 199609, now: december).first == "September 1996")
        AppLanguage.apply(.japanese)
        #expect(LaunchMonths(start: 199609, now: january).current == "2027年1月")
    }
}
