import SwiftUI

// MARK: 无障碍：读给 VoiceOver 听的文字
//
// 屏幕上的写法是给眼睛看的（“#旅行#”、“周五 · 10月30日 · 杉并区”），直接读出来是“井号旅行井号”“点”。
// 这里把同样的信息按句子组织好，卡片、行、网格、地图都用同一份。

enum Spoken {
    /// 标签“旅行”
    static func tag(_ name: String) -> String {
        String(localized: "标签“\(name)”", bundle: .app, locale: .app)
    }

    /// 地点：杉并区
    static func place(_ name: String) -> String {
        String(localized: "地点：\(name)", bundle: .app, locale: .app)
    }

    /// 用句号连起来（按界面语言：。或 . ）；本来就以句末标点结尾的不再加（“发亮。”后面不读成“发亮。。”）。
    static func sentences(_ parts: [String]) -> String {
        var out = ""
        for part in parts where !part.isEmpty {
            if out.isEmpty {
                out = part
            } else if let last = out.last, "。！？!?….".contains(last) {
                out += (Locale.app.language.languageCode == .english ? " " : "") + part
            } else {
                out = String(localized: "\(out)。\(part)", bundle: .app, locale: .app)
            }
        }
        return out
    }

    /// 标签：旅行、登山
    static func tags(_ names: [String]) -> String? {
        guard !names.isEmpty else { return nil }
        let list = names.formatted(.list(type: .and).locale(.app))
        return String(localized: "标签：\(list)", bundle: .app, locale: .app)
    }
}

extension DiaryEntry {
    /// 一篇日记读出来的样子：拍摄日和地点、第一句、余文或后来写的那段（先说隔了多久）、标签、媒体类型，用句号隔开。
    /// 例如“10月30日 周五，杉并区。买到了熟透的无花果。切开的时候汁水流到桌布上。标签：美食”，
    /// 写过两次的“……等了一个小时才等到云散开。3 年后：现在才想起来……”。
    var spokenSummary: String {
        var when = DiaryDates.dayTitle(displayDate)
        if day.year != DayStamp.today.year { when = DiaryDates.fullWithWeekday(displayDate) }
        var parts = [placeName.map { String(localized: "\(when)，\($0)", bundle: .app, locale: .app) } ?? when]
        let excerpt = DiaryExcerpt(self)
        if !excerpt.title.isEmpty, !excerpt.isTagsOnly { parts.append(excerpt.title) }
        if !excerpt.rest.isEmpty { parts.append(excerpt.rest) }
        if let later = excerpt.later {
            parts.append(String(localized: "\(later.when)：\(later.text)", bundle: .app, locale: .app))
        }
        if let tags = Spoken.tags(tags) { parts.append(tags) }
        switch mediaKind {
        case .photo: break
        case .video: parts.append(String(localized: "视频", bundle: .app, locale: .app))
        case .livePhoto: parts.append(String(localized: "实况照片", bundle: .app, locale: .app))
        }
        return Spoken.sentences(parts)
    }
}

extension View {
    /// 浮动的玻璃按钮只有图标、字号固定：开了大字时长按显示大号的图标和名字（系统标签栏的做法）。
    func largeContent(_ title: String, image: String) -> some View {
        accessibilityShowsLargeContentViewer {
            Label { Text(title) } icon: { Image.bridged(image) }
        }
    }
}

/// 有些手势在 VoiceOver、切换控制下做不了（下拉清除、点照片放大），要换成看得见的按钮。
struct AssistiveTechnology {
    let voiceOver: Bool
    let switchControl: Bool
    var isRunning: Bool { voiceOver || switchControl }
}

extension EnvironmentValues {
    var assistiveTechnology: AssistiveTechnology {
        AssistiveTechnology(voiceOver: accessibilityVoiceOverEnabled, switchControl: accessibilitySwitchControlEnabled)
    }
}

extension Image {
    /// 自己画的那套图标（`Tools/Glyphs`），给系统菜单、工具栏、标签栏、分享面板用：这些地方由 UIKit 画，
    /// 只认按 UIImage 加载的符号；SwiftUI 自己画的地方直接写 `Image("glyph.xxx")`，跟着字号缩放。
    static func bridged(_ glyph: String, large: Bool = false) -> Image {
        let image = UIImage(named: glyph.hasPrefix("glyph.") ? glyph : "glyph.\(glyph)") ?? UIImage()
        return Image(uiImage: large ? image.withConfiguration(UIImage.SymbolConfiguration(textStyle: .body, scale: .large)) : image)
    }

    /// 导航栏里和字排在一起的：跟那个字号一样大。
    static func bridged(_ glyph: String, beside style: UIFont.TextStyle) -> Image {
        let image = UIImage(named: "glyph.\(glyph)") ?? UIImage()
        return Image(uiImage: image.withConfiguration(UIImage.SymbolConfiguration(textStyle: style, scale: .medium)))
    }
}

/// 只有图标的按钮面：工具栏里直接放图，名字交给旁白。
struct GlyphIcon: View {
    let title: LocalizedStringKey
    let glyph: String
    /// 导航栏上的图标用墨色；压在主题色实心按钮上要给白色。`.tint` 对自己画的符号不起作用，系统也不会反白：
    /// 不上色的话一直是纯黑，深色下看不见。
    let color: Color

    init(_ title: LocalizedStringKey, _ glyph: String, color: Color = .ink) {
        self.title = title
        self.glyph = glyph
        self.color = color
    }

    var body: some View {
        Image.bridged(glyph, large: true)
            .renderingMode(.template)
            .foregroundStyle(color)
            .accessibilityLabel(Text(title))
    }
}

extension Button where Label == GlyphIcon {
    /// 工具栏上只显示图标的按钮。
    init(_ title: LocalizedStringKey, glyph: String, color: Color = .ink, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { GlyphIcon(title, glyph, color: color) }
    }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    /// 菜单里的一项：名字加图标。
    init(_ title: LocalizedStringKey, menuGlyph: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label { Text(title) } icon: { Image.bridged(menuGlyph) } }
    }
}
