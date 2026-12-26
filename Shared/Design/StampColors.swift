import SwiftUI

// 邮票的配色和主题色的换算。iPhone、小组件、Apple Watch 共用这一份。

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
        return adaptive(light: toward(0, 0), dark: toward(1, 0.3), lightHigh: toward(0, 0.2), darkHigh: toward(1, 0.5))
    }

    // 邮票的颜色：纸色的底、藏青的字，深色模式是图标的夜色。闭包都是 @Sendable、不捕获主线程状态，SwiftUI 可能在渲染线程上解析。

    /// 四种情形各一个颜色。手表只有深色，也没有按界面切换的动态颜色，直接取深色那个。
    private static func adaptive(light: UIColor, dark: UIColor, lightHigh: UIColor, darkHigh: UIColor) -> Color {
        #if os(watchOS)
        return Color(dark)
        #else
        // SwiftUI 可能在渲染线程上解析动态颜色：闭包不能带主线程隔离。
        return Color(UIColor { @Sendable trait in
            let high = trait.accessibilityContrast == .high
            return trait.userInterfaceStyle == .dark ? (high ? darkHigh : dark) : (high ? lightHigh : light)
        })
        #endif
    }

    private static func dynamic(light: UInt32, dark: UInt32, lightHigh: UInt32? = nil, darkHigh: UInt32? = nil) -> Color {
        func rgb(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return adaptive(light: rgb(light), dark: rgb(dark), lightHigh: rgb(lightHigh ?? light), darkHigh: rgb(darkHigh ?? dark))
    }

    /// 压在纸上的一层：浅色是墨、深色是白，各带多少透明度。
    private static func veil(light: UIColor = UIColor(navy), _ alpha: CGFloat, _ high: CGFloat,
                             dark: CGFloat, _ darkHigh: CGFloat) -> Color {
        adaptive(light: light.withAlphaComponent(alpha), dark: UIColor(white: 1, alpha: dark),
                 lightHigh: light.withAlphaComponent(high), darkHigh: UIColor(white: 1, alpha: darkHigh))
    }

    /// 页面底色：浅色是白，深色是夜空。不用纸色（原来的 #FBF9F4 铺满一屏显黄，用户 2026-12-26 否掉的）；纸色只留给票、荷札这些纸做的东西。
    static let canvas = dynamic(light: 0xFFFFFF, dark: 0x0B121C, darkHigh: 0x000000)
    /// 卡片纸面：比画布亮一层（深色模式下浮起一层）。
    static let paperCard = dynamic(light: 0xFFFFFE, dark: 0x131C29, darkHigh: 0x1A2330)
    /// 色块：那年今日横幅、本周写作、胶囊、照片加载前的底。
    static let tile = dynamic(light: 0xF1EEE6, dark: 0x1A2433, lightHigh: 0xE8E4DA, darkHigh: 0x26313F)
    /// 卡片、胶囊的 0.5pt 描边。
    static let rim = veil(0.085, 0.24, dark: 0.09, 0.24)
    /// 照片内侧的 0.5pt 描边：浅色照片贴着浅底时也有边。
    static let photoRim = veil(light: .black, 0.065, 0.16, dark: 0.10, 0.22)
    /// 藏青的定值，不随深浅变：印在照片、水色带子、票根这些自己有底色的东西上的字和线。跟着页面变的用 `ink`。
    static let navy = Color(red: 0x14 / 255.0, green: 0x24 / 255.0, blue: 0x3A / 255.0)
    /// 正文：藏青（邮票上最深的那一层山）；“增强对比度”时纯黑（纯白）。
    static let ink = dynamic(light: 0x14243A, dark: 0xEEF2F6, lightHigh: 0x000000, darkHigh: 0xFFFFFF)
    /// 正文的次要层：预览、追加的段落；“增强对比度”时再深（浅）一层。
    static let inkSecondary = dynamic(light: 0x3E4C60, dark: 0xC3CCD6, lightHigh: 0x24303F, darkHigh: 0xE3E8EE)
    /// 元信息：日期、地点、篇数。
    static let meta = dynamic(light: 0x727E8D, dark: 0x8794A3, lightHigh: 0x4E5967, darkHigh: 0xB4BEC9)
    /// 分隔细线；“增强对比度”时加深。
    static let hairline = veil(0.10, 0.28, dark: 0.11, 0.28)
    /// 整版邮票上票与票之间的齿孔：透过去看到的底。
    static let perforation = dynamic(light: 0xE4DFD4, dark: 0x060B12)
    /// 图标里那一块平涂：远山的蓝。
    static let glyphTone = dynamic(light: 0x5C9CCB, dark: 0x74A3C8)
    /// 红日：只表示“这一天写了”和图标里的太阳，不是主题色。
    static let sun = dynamic(light: 0xE2452F, dark: 0xE65540)
    /// 深色下浮在内容上的纸：比页面、比卡片都亮一层。手表只有深色，纸就是这个颜色。
    static let nightSheet = Color(red: 0.118, green: 0.165, blue: 0.231)
}

extension View {
    /// 自己画的图标（`glyph.*`）的三层：线是墨色，一块平涂的水色，红点。
    func glyphTones() -> some View {
        symbolRenderingMode(.palette).foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
    }
}
