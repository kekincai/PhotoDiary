import SwiftUI

// MARK: 主题色

/// 设置里的预设主题色，按色相排成两行；另有一个调色板可以自选。只用在标签、“+”按钮、追加感想、选中态和今天的日期圆上；颜色交给照片。
/// 存储的是十六进制字符串（`@AppStorage(BrandColor.storageKey)`），预设的 rawValue 就是它的颜色，自选的颜色也存成同样的格式。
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
    /// 最近一次在调色板里选的颜色，自选格子显示它。
    static let customKey = "brandCustom"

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
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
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

// MARK: 一周起始日

extension WeekStart {
    var name: String {
        switch self {
        case .monday: String(localized: "周一", bundle: .app, locale: .app)
        case .sunday: String(localized: "周日", bundle: .app, locale: .app)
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

    // 画廊色：暖白画布、纸面卡片、亚麻色块。闭包都是 @Sendable、不捕获主线程状态，SwiftUI 可能在渲染线程上解析。

    /// 页面底色：浅色是暖白，深色是近黑。
    static let canvas = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? (high ? UIColor(white: 0.0, alpha: 1) : UIColor(red: 0.047, green: 0.047, blue: 0.055, alpha: 1))
            : UIColor(red: 0.980, green: 0.973, blue: 0.957, alpha: 1)
    })
    /// 卡片纸面：比画布亮一层（深色模式下浮起一层）。
    static let paperCard = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? (high ? UIColor(white: 0.11, alpha: 1) : UIColor(red: 0.086, green: 0.086, blue: 0.098, alpha: 1))
            : UIColor(red: 1.0, green: 0.999, blue: 0.996, alpha: 1)
    })
    /// 暖亚麻色块：那年今日横幅、本周写作、胶囊、照片加载前的底。
    static let tile = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? (high ? UIColor(white: 0.165, alpha: 1) : UIColor(red: 0.122, green: 0.122, blue: 0.137, alpha: 1))
            : (high ? UIColor(red: 0.918, green: 0.902, blue: 0.875, alpha: 1) : UIColor(red: 0.949, green: 0.937, blue: 0.914, alpha: 1))
    })
    /// 卡片、胶囊的 0.5pt 描边。
    static let rim = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: high ? 0.24 : 0.09)
            : UIColor(red: 0.11, green: 0.09, blue: 0.08, alpha: high ? 0.22 : 0.075)
    })
    /// 照片内侧的 0.5pt 描边：浅色照片贴着浅底时也有边。
    static let photoRim = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: high ? 0.22 : 0.10)
            : UIColor(white: 0.0, alpha: high ? 0.16 : 0.065)
    })
    /// 正文：暖炭黑；“增强对比度”时纯黑（纯白）。
    static let ink = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? (high ? UIColor(white: 1.0, alpha: 1) : UIColor(red: 0.961, green: 0.953, blue: 0.937, alpha: 1))
            : (high ? UIColor(white: 0.0, alpha: 1) : UIColor(red: 0.102, green: 0.098, blue: 0.090, alpha: 1))
    })
    /// 正文的次要层：预览、追加的段落。宋体小字要够清楚；“增强对比度”时再深（浅）一层。
    static let inkSecondary = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? (high ? UIColor(white: 0.90, alpha: 1) : UIColor(red: 0.784, green: 0.769, blue: 0.737, alpha: 1))
            : (high ? UIColor(white: 0.18, alpha: 1) : UIColor(red: 0.290, green: 0.278, blue: 0.259, alpha: 1))
    })
    /// 元信息：日期、地点、篇数。暖石灰。
    static let meta = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? (high ? UIColor(white: 0.72, alpha: 1) : UIColor(red: 0.565, green: 0.549, blue: 0.518, alpha: 1))
            : (high ? UIColor(white: 0.36, alpha: 1) : UIColor(red: 0.522, green: 0.502, blue: 0.471, alpha: 1))
    })
    /// 分隔细线；“增强对比度”时加深。
    static let hairline = Color(UIColor { @Sendable trait in
        let high = trait.accessibilityContrast == .high
        return trait.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: high ? 0.28 : 0.11)
            : UIColor(red: 0.12, green: 0.10, blue: 0.08, alpha: high ? 0.26 : 0.09)
    })
}
