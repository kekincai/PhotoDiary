import Foundation
import Testing
@testable import PhotoDiary

/// 启动参数：界面测试和截图脚本靠这些名字把 App 摆成某个样子，名字是两边的约定。
struct LaunchOptionsTests {
    /// 平常启动什么都不开。
    @Test func nothingIsOnByDefault() {
        let plain = LaunchOptions(arguments: ["/path/to/PhotoDiary"])
        #expect(!plain.isUITesting && !plain.showsRebuildIndex && !plain.fakesIntelligence && !plain.failsCaptionWrites)
        #expect(!plain.holdsSplash && !plain.playsOpening && !plain.failsFirstFullPhoto)
        #expect(plain == LaunchOptions(arguments: []))
    }

    /// 每个名字只开它自己那一项；系统的参数、带值的参数、不认识的参数不影响。
    @Test func eachNameTurnsOnItsOwnSwitch() {
        let names: [(String, KeyPath<LaunchOptions, Bool>)] = [
            ("-uiTesting", \.isUITesting), ("-fakeIntelligence", \.fakesIntelligence), ("-failCaptionWrites", \.failsCaptionWrites),
            ("-holdSplash", \.holdsSplash), ("-playOpening", \.playsOpening), ("-failFirstFullPhoto", \.failsFirstFullPhoto),
        ]
        for (name, key) in names {
            let options = LaunchOptions(arguments: ["app", "-AppleLanguages", "(zh-Hans)", name, "-openURL", "photodiary://today", "-whatever"])
            for (other, otherKey) in names {
                #expect(options[keyPath: otherKey] == (other == name), "\(name) 之下 \(other)")
            }
            #expect(!options.showsRebuildIndex)
        }
        // 名字要一字不差：大小写不同、少了横线的都不认。
        let near = LaunchOptions(arguments: ["-UITesting", "uiTesting", "-holdsplash"])
        #expect(near == LaunchOptions(arguments: []))
    }

    /// “重建索引”只在界面测试里叫得出来：平常的启动带了这个参数也不显示。
    @Test func rebuildIndexNeedsUITesting() {
        #expect(!LaunchOptions(arguments: ["-showRebuildIndex"]).showsRebuildIndex)
        #expect(LaunchOptions(arguments: ["-uiTesting", "-showRebuildIndex"]).showsRebuildIndex)
    }

    /// 单元测试的宿主：认得出自己，不算界面测试；带值的参数（链接、桌面快捷操作）只在界面测试时认。
    @Test func unitTestHostIsNotUITesting() {
        #expect(LaunchOptions.isHostingUnitTests)
        #expect(!LaunchOptions.current.isUITesting && !LaunchOptions.current.showsRebuildIndex)
        let defaults = UserDefaults.standard
        defaults.set("photodiary://today", forKey: "openURL")
        defaults.set("search", forKey: "homeScreenShortcut")
        defer { defaults.removeObject(forKey: "openURL"); defaults.removeObject(forKey: "homeScreenShortcut") }
        #expect(LaunchOptions.testingLink == nil && LaunchOptions.testingShortcut == nil)
    }
}
