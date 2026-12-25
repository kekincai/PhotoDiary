import SwiftUI

// MARK: 字体

/// 日记正文的字体：系统字体。正文都从这里取（`Font.diary`），不在各处写死。
final class DiaryFonts {
    static let shared = DiaryFonts()

    /// 每段正文每次刷新都要用，按字号缓存。算好的字体不会自己变大：系统字号也算在里面，改了就重算。
    private var cache: [String: Font] = [:]

    func font(size: CGFloat, bold: Bool, style: Font.TextStyle) -> Font {
        let key = "\(size)|\(bold)|\(style)|\(UIApplication.shared.preferredContentSizeCategory.rawValue)"
        if let font = cache[key] { return font }
        let font = Font(uiFont(size: size, bold: bold, textStyle: style.uiKit))
        cache[key] = font
        return font
    }

    /// 随动态字体缩放；“粗体文本”由系统字体自己加粗。
    func uiFont(size: CGFloat, bold: Bool = false, textStyle: UIFont.TextStyle = .body) -> UIFont {
        UIFontMetrics(forTextStyle: textStyle).scaledFont(for: .systemFont(ofSize: size, weight: bold ? .semibold : .regular))
    }
}

extension Font {
    /// 日记正文字体，随动态字体缩放。
    static func diary(_ size: CGFloat, bold: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        DiaryFonts.shared.font(size: size, bold: bold, style: style)
    }

    /// 数字和日期：系统圆体，和邮票上的“365”是同一种字。
    static func numeral(_ size: CGFloat, weight: Font.Weight = .bold, relativeTo style: Font.TextStyle = .body) -> Font {
        Font(UIFontMetrics(forTextStyle: style.uiKit).scaledFont(for: {
            let system = UIFont.systemFont(ofSize: size, weight: UIFont.Weight(weight))
            return UIFont(descriptor: system.fontDescriptor.withDesign(.rounded) ?? system.fontDescriptor, size: size)
        }()))
    }
}

extension UIFont.Weight {
    init(_ weight: Font.Weight) {
        switch weight {
        case .regular: self = .regular
        case .medium: self = .medium
        case .semibold: self = .semibold
        case .heavy: self = .heavy
        case .black: self = .black
        default: self = .bold
        }
    }
}

extension Font.TextStyle {
    var uiKit: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}
