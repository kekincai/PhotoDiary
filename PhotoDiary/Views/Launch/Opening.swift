import SwiftUI

/// 开场片子（3.2 秒）放不放、放哪条。全片只在首次安装后第一次启动、和版本号变了之后第一次启动放
/// （小版本也算，1.1 到 1.2 放一次）；其余启动是原来的开屏（`LaunchSplash`）。画面在 `OpeningFilm`。
enum Opening {
    /// 上次真实启动时的版本号（CFBundleShortVersionString 原样）。没有这个键就是第一次启动。
    nonisolated static let storageKey = "openingVersion"
    /// 只记主版本号的旧键（大版本变了才放的那一版）。不再读：从那一版升上来的没有新键，照“版本号变了”放一次；记新键时清掉它。
    nonisolated static let legacyKey = "openingMajorVersion"

    /// `Resources/Opening` 里的三条片子。没有宽屏深色版。
    nonisolated enum Film: String, CaseIterable {
        case phone = "opening-phone"
        case phoneDark = "opening-phone-dark"
        case pad = "opening-pad"

        var url: URL? { Bundle.main.url(forResource: rawValue, withExtension: "mp4") }
    }

    // MARK: 判定（纯函数）

    /// - Parameters:
    ///   - lastVersion: 上次启动时的版本号，没有就是首次安装。
    ///   - version: 现在的 CFBundleShortVersionString。读不出来（空的）不放。
    ///   - forced: `-playOpening`，盖过其余条件。
    /// 版本号按原样比：哪一段变了都算，往回装旧版本也算。构建号（CFBundleVersion）不看，同一个版本重装不放。
    nonisolated static func isDue(lastVersion: String?, version: String, reduceMotion: Bool, isUITesting: Bool, forced: Bool) -> Bool {
        if forced { return true }
        guard !reduceMotion, !isUITesting, let version = readable(version) else { return false }
        return lastVersion.flatMap(readable) != version
    }

    /// 去掉两头空白的版本号；空的算读不出来。
    nonisolated static func readable(_ version: String) -> String? {
        let trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: 记录

    /// 上次真实启动时记下的版本号。只有旧键的（从只记主版本号的那一版升上来）当作没有。
    nonisolated static func lastVersion(in defaults: UserDefaults) -> String? {
        defaults.string(forKey: storageKey)
    }

    /// 记下这次启动的版本号，旧键清掉。读不出来的版本号不记。
    nonisolated static func record(_ version: String, in defaults: UserDefaults) {
        guard let version = readable(version) else { return }
        defaults.set(version, forKey: storageKey)
        defaults.removeObject(forKey: legacyKey)
    }

    /// 这块屏放哪条；nil 是没有合适的，回到原来的开屏。
    /// 展开的折叠屏手机接近方形，竖长的那条裁完只剩中间一截，跟 iPad 用同一条。
    nonisolated static func film(isPad: Bool, isDark: Bool, size: CGSize) -> Film? {
        let wide = isPad || (size.height > 0 && size.width / size.height > 0.62)
        return switch (wide, isDark) {
        case (false, false): .phone
        case (false, true): .phoneDark
        case (true, false): .pad
        case (true, true): nil
        }
    }

    // MARK: 这次启动

    /// 放过了（或放不了，换成了原来的开屏）；切换语言重建界面时不再出现。
    static var finished = false

    /// `-playOpening`：强制放全片，测试和截图用。
    private static let forced = LaunchOptions.current.playsOpening
    /// 不算真实启动，不读也不写记录：界面测试、强制放、单元测试的宿主，还有截原来那个开屏用的 `-holdSplash`。
    private static let isRealLaunch = !LaunchOptions.current.isUITesting && !forced && !LaunchOptions.isHostingUnitTests
        && !LaunchOptions.current.holdsSplash

    /// 只在第一次用到时算一次：算完才记下这次启动。
    static let isDueNow: Bool = {
        #if targetEnvironment(macCatalyst)
        return false
        #else
        guard forced || isRealLaunch else { return false }
        // 界面测试用启动参数 `-openingVersion 0` 造一条“上次是别的版本”的记录。
        return isDue(lastVersion: lastVersion(in: .standard),
                     version: currentVersion,
                     reduceMotion: UIAccessibility.isReduceMotionEnabled,
                     isUITesting: LaunchOptions.current.isUITesting,
                     forced: forced)
        #endif
    }()

    private static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// App 到了前台就记下，放没放都算：“第一次启动”只有一次。在后台被唤醒的不算。
    static func recordLaunch() {
        _ = isDueNow
        guard isRealLaunch else { return }
        record(currentVersion, in: .standard)
    }
}
