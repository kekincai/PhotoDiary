import SwiftUI

/// 底部浮动控件后面的渐隐，让下面的内容退后。
struct BottomFade: View {
    let height: CGFloat

    var body: some View {
        let bg = Color.canvas
        // 四段缓动：上沿看不出起点，底部几乎实色。
        LinearGradient(stops: [
            .init(color: bg.opacity(0), location: 0),
            .init(color: bg.opacity(0.42), location: 0.36),
            .init(color: bg.opacity(0.82), location: 0.72),
            .init(color: bg.opacity(0.97), location: 1.0),
        ], startPoint: .top, endPoint: .bottom)
        .frame(height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 照片上压字时用的黑色渐变：顶部或底部。
struct PhotoScrim: View {
    enum Edge { case top, bottom }
    let edge: Edge
    var strength: Double = 0.55

    var body: some View {
        LinearGradient(stops: [
            .init(color: .black.opacity(strength), location: 0),
            .init(color: .black.opacity(strength * 0.62), location: 0.38),
            .init(color: .black.opacity(strength * 0.22), location: 0.72),
            .init(color: .black.opacity(0), location: 1.0),
        ], startPoint: edge == .top ? .top : .bottom, endPoint: edge == .top ? .bottom : .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 占位内容上从左到右扫过的高光；“减少动态效果”时不动。
struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, Color.canvas.opacity(0.65), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.5)
                            .offset(x: phase * geo.size.width * 1.5)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) { phase = 1 }
            }
    }
}

extension View {
    func shimmer() -> some View { modifier(Shimmer()) }
}

/// 滚动视图里顶部的照片：下拉时跟着拉伸放大（照片、音乐 App 的做法），上滑时正常滚走。
/// 照片本身要铺满给定高度；拉伸发生在 ScrollView 坐标系里，所以只在 ScrollView 里有效。
struct StretchyHeader: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.visualEffect { [reduceMotion] content, geo in
            let minY = geo.frame(in: .scrollView(axis: .vertical)).minY
            let pull = reduceMotion ? 0 : max(0, minY)
            let height = geo.size.height
            // 顶边钉在屏幕顶上，照片向下长高，正好接上下面的正文。
            return content
                .scaleEffect(height > 0 ? 1 + pull / height : 1, anchor: .top)
                .offset(y: -pull)
        }
    }
}

extension View {
    func stretchyHeader() -> some View { modifier(StretchyHeader()) }
}

// MARK: 画廊：照片框、卡片

/// 照片的框：连续圆角裁切，内侧一圈 0.5pt 细边；需要时加一层贴地投影和一层环境投影。
struct EditorialPhotoFrame: ViewModifier {
    let cornerRadius: CGFloat
    let shadow: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let dark = colorScheme == .dark
        content
            .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.photoRim, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: shadow ? .black.opacity(dark ? 0.24 : 0.04) : .clear, radius: 2, y: 1)
            .shadow(color: shadow ? .black.opacity(dark ? 0.38 : 0.08) : .clear, radius: 14, y: 6)
    }
}

/// 画廊卡片：纸面底色、0.5pt 描边、很淡的贴地加环境投影。
struct GalleryCard: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let dark = colorScheme == .dark
        content
            .background(Color.paperCard, in: .rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.rim, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(dark ? 0.25 : 0.025), radius: 2, y: 1)
            .shadow(color: .black.opacity(dark ? 0.42 : 0.055), radius: dark ? 18 : 16, y: dark ? 8 : 7)
    }
}

extension View {
    func editorialPhotoFrame(cornerRadius: CGFloat = Metrics.Radius.innerPhoto, shadow: Bool = false) -> some View {
        modifier(EditorialPhotoFrame(cornerRadius: cornerRadius, shadow: shadow))
    }

    func galleryCard(cornerRadius: CGFloat = Metrics.Radius.hero) -> some View {
        modifier(GalleryCard(cornerRadius: cornerRadius))
    }
}
