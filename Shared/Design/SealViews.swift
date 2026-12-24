import SealKit
import SwiftUI

extension EnvironmentValues {
    /// 用的人选的印面。根视图注入 `SealPreference.current`，`SealMark` 从这里取。
    @Entry var sealFace: SealFace = .original
}

/// 印。`width` 是印面边长，也是布局尺寸。
/// 印面：`style.face` 不是原印就用它（`ImageRenderer`、开屏这些拿不到环境或要固定印面的地方显式传）；
/// 是原印就用环境里的 `sealFace`。所以显式要“原印”而环境里是别的印面时，得把环境也设成原印。
/// 用 `Image` 而不是 `Canvas`：`ImageRenderer` 导出分享图时也在。
/// `reveal` 是首次读取照片库时用的进度：印从上到下显出来。
struct SealMark: View, Animatable {
    var width: CGFloat
    var style = SealInk.Style()
    var reveal: CGFloat = 1
    @Environment(\.displayScale) private var displayScale
    @Environment(\.sealFace) private var environmentFace

    var animatableData: CGFloat {
        get { reveal }
        set { reveal = newValue }
    }

    var body: some View {
        var style = style
        if style.face.isOriginal { style.face = environmentFace }
        return SealImage(request: .init(pixels: Int((width * displayScale).rounded(.up)), style: style), scale: displayScale)
            .frame(width: width, height: width)
            .mask { if reveal < 1 { curtain } else { Color.black } }
            .accessibilityHidden(true)
    }

    /// 自上而下的遮罩，边上虚一点。
    private var curtain: some View {
        let line = min(max(reveal, 0), 1)
        let feather = 0.05
        return LinearGradient(stops: [.init(color: .black, location: max(line - feather, 0)),
                                      .init(color: .clear, location: max(line, 0.001))],
                              startPoint: .top, endPoint: .bottom)
    }
}

/// 日期印：那一天的数字做成一枚印（“这周”、小组件）。`width` 是印面边长，也是布局尺寸。
struct DateSeal: View {
    var text: String
    var width: CGFloat
    var style: SealInk.Style
    @Environment(\.displayScale) private var displayScale

    init(_ text: String, width: CGFloat, style: SealInk.Style = .init()) {
        self.text = text
        self.width = width
        self.style = style
    }

    var body: some View {
        SealImage(request: .init(pixels: Int((width * displayScale).rounded(.up)), style: style, text: text), scale: displayScale)
            .frame(width: width, height: width)
            .accessibilityHidden(true)
    }
}

/// 印是几条矢量路径，当场画（不到一毫秒），所以 `ImageRenderer` 同步导出时也在。
private struct SealImage: View {
    let request: SealCache.Request
    let scale: CGFloat

    var body: some View {
        if let image = SealCache.shared.image(request) {
            Image(decorative: image, scale: scale).resizable()
        }
    }
}

/// 按像素尺寸缓存画好的印。小组件、分享图导出会在后台线程上用到，所以整个类型不在主线程隔离里。
nonisolated final class SealCache: @unchecked Sendable {
    static let shared = SealCache()

    struct Request: Hashable, Sendable {
        var pixels: Int
        var style: SealInk.Style
        /// 日期印的数字；nil 是印。
        var text: String?
    }

    private let lock = NSLock()
    private var images: [Request: CGImage] = [:]

    func image(_ request: Request) -> CGImage? {
        if let image = lock.withLock({ images[request] }) { return image }
        let image = if let text = request.text {
            SealInk.dateStamp(pixels: request.pixels, text: text, style: request.style)
        } else {
            SealInk.impression(pixels: request.pixels, style: request.style)
        }
        if let image {
            lock.withLock {
                if images.count > 64 { images.removeAll() }
                images[request] = image
            }
        }
        return image
    }
}
