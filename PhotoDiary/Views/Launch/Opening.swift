import SwiftUI

/// 开场片子（3.2 秒）放不放、放哪条。全片只在首次安装后第一次启动、和大版本变了之后第一次启动放；
/// 其余启动是原来的开屏（`LaunchSplash`）。画面在 `OpeningFilm`。
enum Opening {
    /// 上次真实启动时的主版本号。没有这个键就是第一次启动。
    nonisolated static let storageKey = "openingMajorVersion"

    /// `Resources/Opening` 里的三条片子。没有宽屏深色版。
    nonisolated enum Film: String, CaseIterable {
        case phone = "opening-phone"
        case phoneDark = "opening-phone-dark"
        case pad = "opening-pad"

        var isDark: Bool { self == .phoneDark }
        var url: URL? { Bundle.main.url(forResource: rawValue, withExtension: "mp4") }
    }

    // MARK: 判定（纯函数）

    /// - Parameters:
    ///   - lastMajor: 上次启动时的主版本号，没有就是首次安装。
    ///   - version: 现在的 CFBundleShortVersionString。
    ///   - forced: `-playOpening`，盖过其余条件。
    nonisolated static func isDue(lastMajor: Int?, version: String, reduceMotion: Bool, isUITesting: Bool, forced: Bool) -> Bool {
        if forced { return true }
        guard !reduceMotion, !isUITesting, let major = majorVersion(version) else { return false }
        return lastMajor != major
    }

    nonisolated static func majorVersion(_ version: String) -> Int? {
        version.split(separator: ".").first.flatMap { Int($0) }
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
    private static let forced = ProcessInfo.processInfo.arguments.contains("-playOpening")
    /// 不算真实启动，不读也不写记录：界面测试、强制放、单元测试的宿主，还有截原来那个开屏用的 `-holdSplash`。
    private static let isRealLaunch = !PhotoDiaryApp.isUITesting && !forced && !PhotoDiaryApp.isHostingUnitTests
        && !ProcessInfo.processInfo.arguments.contains("-holdSplash")

    /// 只在第一次用到时算一次：算完才记下这次启动。
    static let isDueNow: Bool = {
        #if targetEnvironment(macCatalyst)
        return false
        #else
        guard forced || isRealLaunch else { return false }
        let defaults = UserDefaults.standard
        // 界面测试用启动参数 `-openingMajorVersion 0` 造记录：参数里的数字是字符串，用 integer(forKey:) 读。
        return isDue(lastMajor: defaults.object(forKey: storageKey) == nil ? nil : defaults.integer(forKey: storageKey),
                     version: currentVersion,
                     reduceMotion: UIAccessibility.isReduceMotionEnabled,
                     isUITesting: PhotoDiaryApp.isUITesting,
                     forced: forced)
        #endif
    }()

    private static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// App 到了前台就记下，放没放都算：“第一次启动”只有一次。在后台被唤醒的不算。
    static func recordLaunch() {
        _ = isDueNow
        guard isRealLaunch, let major = majorVersion(currentVersion) else { return }
        UserDefaults.standard.set(major, forKey: storageKey)
    }
}
