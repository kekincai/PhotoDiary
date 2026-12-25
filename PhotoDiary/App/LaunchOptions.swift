import Foundation

/// 启动参数：界面测试和截图脚本用来把 App 摆成某个样子。读启动参数只在这里。
/// 参数名是和 `PhotoDiaryUITests`、`Tools` 里的脚本的约定，改名要两边一起改。
nonisolated struct LaunchOptions: Equatable, Sendable {
    /// `-uiTesting`：界面测试。关掉动画（系统菜单打开后一直等不到“动画结束”，每一步都要白等 60 秒）、跳过开屏、从默认设置开始。
    let isUITesting: Bool
    /// `-showRebuildIndex`：设置里的“重建索引”平时不出现，界面测试把它叫出来。
    let showsRebuildIndex: Bool
    /// `-fakeIntelligence`：用固定规则的假模型，结果不受这台 Mac 开没开 Apple Intelligence 影响。
    let fakesIntelligence: Bool
    /// `-failCaptionWrites`：写说明一律失败，看编辑器能不能恢复原样并提示。
    let failsCaptionWrites: Bool
    /// `-holdSplash`：开屏多停 6 秒，截图用。
    let holdsSplash: Bool
    /// `-playOpening`：强制放开场片，测试和截图用。
    let playsOpening: Bool
    /// `-failFirstFullPhoto`：第一次打开大图读不出来，点一下重试就好。
    let failsFirstFullPhoto: Bool

    init(arguments: [String]) {
        let given = Set(arguments)
        isUITesting = given.contains("-uiTesting")
        showsRebuildIndex = isUITesting && given.contains("-showRebuildIndex")
        fakesIntelligence = given.contains("-fakeIntelligence")
        failsCaptionWrites = given.contains("-failCaptionWrites")
        holdsSplash = given.contains("-holdSplash")
        playsOpening = given.contains("-playOpening")
        failsFirstFullPhoto = given.contains("-failFirstFullPhoto")
    }

    /// 这次启动的。
    static let current = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)

    /// 这个进程是单元测试的宿主：不排提醒、不放开场片、不看模拟器的系统语言。
    static let isHostingUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    // MARK: 带值的参数（`-名字 值`，系统把它们放进 UserDefaults 的参数域）。只在界面测试时认。

    /// `-openURL photodiary://…`：当作系统送来的链接（XCUITest 点不了小组件）。
    static var testingLink: DeepLink? { value("openURL").flatMap { URL(string: $0) }.flatMap { DeepLink(url: $0) } }

    /// `-homeScreenShortcut search`：当作从桌面长按图标点了这一项（SpringBoard 上找不到图标时的退路）。
    static var testingShortcut: String? { value("homeScreenShortcut") }

    private static func value(_ name: String) -> String? {
        current.isUITesting ? UserDefaults.standard.string(forKey: name) : nil
    }
}
