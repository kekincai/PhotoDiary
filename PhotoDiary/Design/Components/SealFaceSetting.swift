import SealKit
import SwiftUI

/// 设置里的印章（设置 → 印章）：读存着的印面注入环境，`SealMark` 从环境取。
/// 存的是 JSON（`SealPreference.storageKey`），用 `@AppStorage` 盯着这个键：设置页一改，所有注入了它的界面立刻换。
/// 根视图和设置表单各挂一次（设置表单是从 App 层弹出的，不在根视图的环境里）。
struct SealFaceFromSettings: ViewModifier {
    @AppStorage(SealPreference.storageKey) private var stored: Data?

    func body(content: Content) -> some View {
        content.environment(\.sealFace, SealSettings.face(from: stored))
    }
}

extension View {
    func sealFaceFromSettings() -> some View { modifier(SealFaceFromSettings()) }
}

/// 印章设置页的规则（纯函数，单元测试在 SealSettingsTests）。
enum SealSettings {
    /// 存的数据解出来的印面；没有或坏了是原印（和 `SealPreference.current` 同一条规则）。
    nonisolated static func face(from data: Data?) -> SealFace {
        data.flatMap { try? JSONDecoder().decode(SealFace.self, from: $0) } ?? .original
    }

    /// 输入框里的印文：去掉空白，最多 `SealFace.maxLength` 个字（按字素算）。
    nonisolated static func limited(_ text: String) -> String {
        String(text.filter { !$0.isWhitespace }.prefix(SealFace.maxLength))
    }

    /// 是不是预设里的一枚；不是就是“自己的字”。
    nonisolated static func presetIndex(of face: SealFace) -> Int? {
        SealFace.presets.firstIndex(of: face)
    }

    /// 圆印只排 1–2 字：字数超过 2 时“圆”不可选。
    nonisolated static func roundAllowed(for text: String) -> Bool {
        limited(text).count <= 2
    }

    /// 输入框和两个分段选择刻出来的印面；还没有字是 nil（印面不动，不退回原印）。
    nonisolated static func carved(_ draft: String, cut: SealFace.Cut, shape: SealFace.Shape) -> SealFace? {
        let text = limited(draft)
        return text.isEmpty ? nil : SealFace(text: text, cut: cut, shape: shape)
    }

    /// 印章页的版式。打字时（键盘弹着）要同时看得见：正在刻的印、输入框、白文/朱文、方/圆。
    struct EditingLayout: Equatable {
        var sealSide: CGFloat
        var paperPadding: CGFloat
        var showsPresets: Bool

        static let regular = EditingLayout(sealSide: 120, paperPadding: 28, showsPresets: true)
    }

    /// 打字时的版式，按键盘上方剩下的高度定：放得下就留着预设一排、印 84 pt；
    /// 放不下先收起预设一排，再把印缩小（最小 44 pt），保证印、输入框、两个分段选择都在。
    /// 高度是估的：输入框和两个分段选择约 156 pt，紧凑的分组间距约 20 pt，预设一排约 104 pt。
    nonisolated static func editingLayout(visibleHeight: CGFloat) -> EditingLayout {
        let controls: CGFloat = 156, gap: CGFloat = 20, presetsRow: CGFloat = 104, padding: CGFloat = 10
        func paper(_ side: CGFloat) -> CGFloat { side * 1.2 + padding * 2 }
        // 顶上一段、纸和控件之间一段、底下一段。
        let withPresets = gap * 4 + paper(84) + presetsRow + controls
        if visibleHeight <= 0 || visibleHeight >= withPresets {
            return EditingLayout(sealSide: 84, paperPadding: padding, showsPresets: true)
        }
        let room = visibleHeight - gap * 3 - controls - padding * 2
        return EditingLayout(sealSide: min(max(room / 1.2, 44), 84), paperPadding: padding, showsPresets: false)
    }

    /// 旁白和界面测试读的那一行的值：“原印”，或“印文, 白文/朱文, 方/圆”。
    static func spoken(_ face: SealFace) -> String {
        guard let text = face.text else { return String(localized: "原印", bundle: .app, locale: .app) }
        let cut = face.cut == .white
            ? String(localized: "白文", bundle: .app, locale: .app)
            : String(localized: "朱文", bundle: .app, locale: .app)
        let shape = face.layoutShape == .round
            ? String(localized: "圆", bundle: .app, locale: .app)
            : String(localized: "方", bundle: .app, locale: .app)
        return [text, cut, shape].joined(separator: ", ")
    }

    /// 设置里写在“印章”那一格的字：和旁白读的是同一句，中间用间隔号。
    static func written(_ face: SealFace) -> String { spoken(face).replacingOccurrences(of: ", ", with: " · ") }
}
