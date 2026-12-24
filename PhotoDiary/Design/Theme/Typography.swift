import SwiftUI

// MARK: 字体：日记正文用系统字体，字形可以在设置里换

/// 日记正文的字形。都是系统字体，只换设计：默认、圆体、衬线。
enum DiaryTypeface: String, CaseIterable, Identifiable {
    case system, rounded, serif

    static let storageKey = "diaryTypeface"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: String(localized: "默认", bundle: .app, locale: .app)
        case .rounded: String(localized: "圆体", bundle: .app, locale: .app)
        case .serif: String(localized: "衬线", bundle: .app, locale: .app)
        }
    }

    var design: UIFontDescriptor.SystemDesign {
        switch self {
        case .system: .default
        case .rounded: .rounded
        case .serif: .serif
        }
    }
}

@Observable
final class DiaryFonts {
    static let shared = DiaryFonts()

    /// 当前的字形。正文的视图在 body 里取字体时读到它，换了就跟着重画。
    var typeface: DiaryTypeface = DiaryTypeface(rawValue: UserDefaults.standard.string(forKey: DiaryTypeface.storageKey) ?? "") ?? .system {
        didSet {
            guard typeface != oldValue else { return }
            cache = [:]
            UserDefaults.standard.set(typeface.rawValue, forKey: DiaryTypeface.storageKey)
        }
    }

    /// 每段正文每次刷新都要用，按字号缓存。
    @ObservationIgnored private var cache: [String: Font] = [:]

    func font(size: CGFloat, bold: Bool, style: Font.TextStyle) -> Font {
        let key = "\(typeface.rawValue)|\(size)|\(bold)|\(style)"
        if let font = cache[key] { return font }
        let font = Font(uiFont(size: size, bold: bold, textStyle: style.uiKit))
        cache[key] = font
        return font
    }

    /// 随动态字体缩放；“粗体文本”由系统字体自己加粗。
    func uiFont(size: CGFloat, bold: Bool = false, textStyle: UIFont.TextStyle = .body) -> UIFont {
        let system = UIFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
        let base = UIFont(descriptor: system.fontDescriptor.withDesign(typeface.design) ?? system.fontDescriptor, size: size)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: base)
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
