import SwiftUI

// MARK: 主题色

/// 主题色：九个预设，在设置里排成一版 3×3 的小邮票。只用在标签、“+”按钮、追加感想、选中态和今天的日期圆上；颜色交给照片。
/// 存储的是十六进制字符串（`@AppStorage(BrandColor.storageKey)`），预设的 rawValue 就是它的颜色。
enum BrandColor: String, CaseIterable, Identifiable {
    case lake = "#2F6690"
    case dusk = "#4B4A7A"
    case rouge = "#A04A63"
    case ochre = "#8A4B3C"
    case amber = "#A8742A"
    case moss = "#687A35"
    case pine = "#3D6B4F"
    case celadon = "#3E7C78"
    case graphite = "#4F5660"

    static let storageKey = "brand"

    var id: String { rawValue }
    var color: Color { Color(hex: rawValue) }
    var name: String {
        switch self {
        case .lake: String(localized: "湖蓝", bundle: .app, locale: .app)
        case .dusk: String(localized: "暮紫", bundle: .app, locale: .app)
        case .rouge: String(localized: "胭脂", bundle: .app, locale: .app)
        case .ochre: String(localized: "赭石", bundle: .app, locale: .app)
        case .amber: String(localized: "琥珀", bundle: .app, locale: .app)
        case .moss: String(localized: "苔绿", bundle: .app, locale: .app)
        case .pine: String(localized: "松绿", bundle: .app, locale: .app)
        case .celadon: String(localized: "青瓷", bundle: .app, locale: .app)
        case .graphite: String(localized: "石墨", bundle: .app, locale: .app)
        }
    }

    /// 离这个颜色最近的预设：以前可以自定主题色，存着的颜色落到这上面。不是颜色就是湖蓝。
    static func nearest(to hex: String) -> BrandColor {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard digits.count == 6, let value = Int(digits, radix: 16) else { return .lake }
        func channels(_ v: Int) -> [Double] { [v >> 16 & 0xFF, v >> 8 & 0xFF, v & 0xFF].map(Double.init) }
        let target = channels(value)
        /// 加权的 RGB 距离（redmean）：比直接量更接近眼睛看到的。
        func distance(_ option: BrandColor) -> Double {
            let other = channels(Int(option.rawValue.dropFirst(), radix: 16) ?? 0)
            let red = (target[0] + other[0]) / 2, d = zip(target, other).map { ($0 - $1) * ($0 - $1) }
            return (2 + red / 256) * d[0] + 4 * d[1] + (2 + (255 - red) / 256) * d[2]
        }
        return allCases.min { distance($0) < distance($1) } ?? .lake
    }

    /// 以前的版本留在 UserDefaults 里的：自定的主题色换成最近的预设，一周从哪天开始改成跟系统走，不再存。
    static func retireOldSettings(in defaults: UserDefaults = .standard) {
        if let stored = defaults.string(forKey: storageKey), BrandColor(rawValue: stored) == nil {
            defaults.set(nearest(to: stored).rawValue, forKey: storageKey)
        }
        // seal.face：以前能换印面时存的那一枚，2026-12-26 起印只有原印。
        for key in ["brandCustom", "weekStart", "seal.face"] { defaults.removeObject(forKey: key) }
    }
}

extension EnvironmentValues {
    @Entry var brand: Color = BrandColor.lake.color
}

// MARK: 外观：跟随系统，或固定浅色 / 深色

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearance"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: String(localized: "自动", bundle: .app, locale: .app)
        case .light: String(localized: "浅色", bundle: .app, locale: .app)
        case .dark: String(localized: "深色", bundle: .app, locale: .app)
        }
    }

    var symbol: String {
        switch self {
        case .system: "glyph.auto"
        case .light: "glyph.sun"
        case .dark: "glyph.moon"
        }
    }

    /// 直接改窗口的 overrideUserInterfaceStyle：弹出的表单、提醒和 UIKit 视图都跟着变，切回“自动”也立即生效。
    func apply() {
        let style: UIUserInterfaceStyle = switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}
