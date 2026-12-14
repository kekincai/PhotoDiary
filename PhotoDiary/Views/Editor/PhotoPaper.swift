import SwiftUI

/// 写日记的纸面：铺满整个编辑器的纸色，上面一层很轻的纤维颗粒（Metal 着色器，Paper.metal）。
///
/// 不再是放在桌面上的一张卡纸：没有桌面边距、厂标、描边和投影，正文和照片对齐同一条边，
/// 不被桌面边距和纸内边距挤两次。
struct PhotoPaper: View {
    @Environment(\.colorScheme) private var scheme

    /// 纸内的文字边距。
    static let inset: CGFloat = 22

    /// 纸色：浅色是暖白，深色是深灰。SwiftUI 可能在渲染线程上解析动态颜色：闭包不能带主线程隔离。
    static let color = Color(UIColor { @Sendable trait in trait.userInterfaceStyle == .dark
        ? UIColor(red: 0.086, green: 0.086, blue: 0.098, alpha: 1)
        : UIColor(red: 0.992, green: 0.986, blue: 0.974, alpha: 1) })

    var body: some View {
        Self.color
            .colorEffect(ShaderLibrary.paperGrain(.float(scheme == .dark ? 0.03 : 0.035)))
            .accessibilityHidden(true)
    }
}
