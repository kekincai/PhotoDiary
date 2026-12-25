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
        for key in ["brandCustom", "weekStart"] { defaults.removeObject(forKey: key) }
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

// MARK: 语义色

extension Color {
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    /// 界面用的主题色：深色模式下往白色混三成，深色底上的文字和图标才看得清。设置里的色块仍用原色。
    /// 打开“增强对比度”时再拉开一截：浅色模式压暗两成，深色模式往白色混一半。
    static func brand(hex: String) -> Color {
        let base = Color(hex: hex)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(base).getRed(&r, green: &g, blue: &b, alpha: &a)
        func toward(_ target: CGFloat, _ amount: CGFloat) -> UIColor {
            UIColor(red: r + (target - r) * amount, green: g + (target - g) * amount, blue: b + (target - b) * amount, alpha: 1)
        }
        let light = toward(0, 0), lightHigh = toward(0, 0.2)
        let dark = toward(1, 0.3), darkHigh = toward(1, 0.5)
        // SwiftUI 可能在渲染线程上解析动态颜色：闭包不能带主线程隔离。
        return Color(UIColor { @Sendable trait in
            let high = trait.accessibilityContrast == .high
            return trait.userInterfaceStyle == .dark ? (high ? darkHigh : dark) : (high ? lightHigh : light)
        })
    }

    /// "#RRGGBB"，存主题色用。
    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    /// 标签胶囊等浅色底：主题色 10%；“增强对比度”时 18%，胶囊的边界才看得出。
    func soft() -> Color {
        let base = UIColor(self)
        return Color(UIColor { @Sendable trait in
            base.resolvedColor(with: trait).withAlphaComponent(trait.accessibilityContrast == .high ? 0.18 : 0.1)
        })
    }

    // 邮票的颜色：纸色的底、藏青的字，深色模式是图标的夜色。闭包都是 @Sendable、不捕获主线程状态，SwiftUI 可能在渲染线程上解析。

    private static func dynamic(light: UInt32, dark: UInt32, lightHigh: UInt32? = nil, darkHigh: UInt32? = nil) -> Color {
        func rgb(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let l = rgb(light), d = rgb(dark), lh = rgb(lightHigh ?? light), dh = rgb(darkHigh ?? dark)
        return Color(UIColor { @Sendable trait in
            let high = trait.accessibilityContrast == .high
            return trait.userInterfaceStyle == .dark ? (high ? dh : d) : (high ? lh : l)
        })
    }

    /// 页面底色：浅色是邮票的纸色，深色是夜空。
    static let canvas = dynamic(light: 0xFBF9F4, dark: 0x0B121C, darkHigh: 0x000000)
    /// 卡片纸面：比画布亮一层（深色模式下浮起一层）。
    static let paperCard = dynamic(light: 0xFFFFFE, dark: 0x131C29, darkHigh: 0x1A2330)
    /// 色块：那年今日横幅、本周写作、胶囊、照片加载前的底。
    static let tile = dynamic(light: 0xF1EEE6, dark: 0x1A2433, lightHigh: 0xE8E4DA, darkHigh: 0x26313F)
    /// 卡片、胶囊的 0.5pt 描边。
    static let rim = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: high ? 0.24 : 0.09)
            : UIColor(red: 0.078, green: 0.141, blue: 0.227, alpha: high ? 0.24 : 0.085)
    })
    /// 照片内侧的 0.5pt 描边：浅色照片贴着浅底时也有边。
    static let photoRim = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: high ? 0.22 : 0.10)
            : UIColor(white: 0.0, alpha: high ? 0.16 : 0.065)
    })
    /// 正文：藏青（邮票上最深的那一层山）；“增强对比度”时纯黑（纯白）。
    static let ink = dynamic(light: 0x14243A, dark: 0xEEF2F6, lightHigh: 0x000000, darkHigh: 0xFFFFFF)
    /// 正文的次要层：预览、追加的段落；“增强对比度”时再深（浅）一层。
    static let inkSecondary = dynamic(light: 0x3E4C60, dark: 0xC3CCD6, lightHigh: 0x24303F, darkHigh: 0xE3E8EE)
    /// 元信息：日期、地点、篇数。
    static let meta = dynamic(light: 0x727E8D, dark: 0x8794A3, lightHigh: 0x4E5967, darkHigh: 0xB4BEC9)
    /// 分隔细线；“增强对比度”时加深。
    static let hairline = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: high ? 0.28 : 0.11)
            : UIColor(red: 0.078, green: 0.141, blue: 0.227, alpha: high ? 0.28 : 0.10)
    })
    /// 图标里那一块平涂：远山的蓝。
    /// 整版邮票上票与票之间的齿孔：透过去看到的底。
    static let perforation = dynamic(light: 0xE4DFD4, dark: 0x060B12)
    static let glyphTone = dynamic(light: 0x5C9CCB, dark: 0x74A3C8)
    /// 红日：只表示“这一天写了”和图标里的太阳，不是主题色。
    static let sun = dynamic(light: 0xE2452F, dark: 0xE65540)
}
