import Foundation

// MARK: 代码里取文字用的语言

// SwiftUI 的 Text 每次绘制都重新查表，App 内切换语言立即生效；String(localized:) 却按启动时的系统语言查表，
// 传 locale 也不管用，只认 bundle。所以代码里一律写 String(localized: …, bundle: .app, locale: .app)：
// bundle 是界面语言的 .lproj，locale 决定复数规则（英文的 1 entry / 2 entries）。
// iPhone 上由 AppLanguage.apply 改写；Apple Watch 没有 App 内切换，保持系统默认。

extension Bundle {
    nonisolated(unsafe) static var app: Bundle = .main

    /// 某种界面语言的文字包（主包里的 .lproj）；主包里没有这种语言时是 nil。按语言找文字包只在这里。
    nonisolated static func language(_ code: String) -> Bundle? {
        // 空名字会匹配到随便哪一个 .lproj。
        guard !code.isEmpty else { return nil }
        return Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:))
    }
}

extension Locale {
    nonisolated(unsafe) static var app: Locale = .autoupdatingCurrent

    /// 界面语言配系统的地区：文字和复数规则跟语言，日期格式、星期起始这些跟地区习惯。
    nonisolated static func interface(_ code: String, region: String? = Locale.current.region?.identifier) -> Locale {
        Locale(identifier: region.map { "\(code)_\($0)" } ?? code)
    }
}
