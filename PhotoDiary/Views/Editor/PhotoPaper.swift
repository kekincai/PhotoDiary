import SwiftUI

/// 写日记的那张纸：明信片的背面，纸色的卡，上面一层很轻的纤维颗粒（Metal 着色器，Paper.metal）。
struct PhotoPaper: View {
    @Environment(\.colorScheme) private var scheme

    /// 卡离屏幕两侧，和详情页的明信片一样宽。
    static let margin = Metrics.page - 4
    /// 宽屏上卡最宽到这里，居中。
    static let maxWidth: CGFloat = 640
    static let shape = RoundedRectangle(cornerRadius: 4)

    var body: some View {
        Self.shape
            .fill(Color.paperCard)
            .colorEffect(ShaderLibrary.paperGrain(.float(scheme == .dark ? 0.03 : 0.025)))
            .overlay { Self.shape.strokeBorder(Color.rim, lineWidth: 0.5) }
            .background { Self.shape.fill(Color.paperCard).shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.10), radius: 6, y: 3) }
            .accessibilityHidden(true)
    }
}
