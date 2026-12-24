import SealKit
import SwiftUI

/// 字体代，给 SwiftUI 观察用：`SealMark` 读它，换代时重画。
@MainActor @Observable final class SealFontState {
    static let shared = SealFontState()
    fileprivate(set) var generation = 0
}

extension EnvironmentValues {
    /// 用的人选的印面。根视图注入 `SealPreference.current`，`SealMark` 从这里取。
    @Entry var sealFace: SealFace = .original
}

/// 印蜕。`width` 是印面边长，也是布局尺寸；毛边和油晕画在布局框外面一点。
/// 印面：`style.face` 不是原印就用它（`ImageRenderer`、开屏这些拿不到环境或要固定印面的地方显式传）；
/// 是原印就用环境里的 `sealFace`。所以显式要“原印”而环境里是别的印面时，得把环境也设成原印。
/// 用 `Image` 而不是 `Canvas`：`ImageRenderer` 导出分享图时也在。
/// `reveal` 是首次读取照片库时用的进度：印蜕从上到下显出来。
struct SealMark: View, Animatable {
    var width: CGFloat
    var style = SealInk.Style()
    var rotation = Angle.degrees(-3)
    var reveal: CGFloat = 1
    @Environment(\.displayScale) private var displayScale
    @Environment(\.sealFace) private var environmentFace

    var animatableData: CGFloat {
        get { reveal }
        set { reveal = newValue }
    }

    var body: some View {
        let outer = width / SealInk.faceFraction
        let pixels = Int((outer * displayScale).rounded(.up))
        var style = style
        if style.face.isOriginal { style.face = environmentFace }
        // 读一下字体代：宋体下载到了，正显示着的文字印面当场重画。
        if !style.face.isOriginal { _ = SealFontState.shared.generation }
        return Color.clear
            .frame(width: width, height: width)
            .overlay {
                SealInkImage(request: SealInkCache.Request(pixels: pixels, style: style, scale: displayScale), scale: displayScale)
                    .frame(width: outer, height: outer)
                    .mask { if reveal < 1 { curtain } else { Color.black } }
                    .rotationEffect(rotation)
            }
            .accessibilityHidden(true)
    }

    /// 自上而下的遮罩，边上虚一点，像墨慢慢印上去。
    private var curtain: some View {
        let margin = SealInk.margin
        let line = margin + (1 - 2 * margin) * min(max(reveal, 0), 1)
        let feather = 0.05
        return LinearGradient(stops: [.init(color: .black, location: max(line - feather, 0)),
                                      .init(color: .clear, location: max(line, 0.001))],
                              startPoint: .top, endPoint: .bottom)
    }

    /// 印面用的字体（宋体）下载到了：文字印面换一代缓存键，界面上正显示着的跟着重画。原印、日期印不受影响。
    static func fontsDidChange() {
        SealFontState.shared.generation = SealInkCache.shared.fontsDidChange()
    }

    /// 提前在后台生成并缓存，之后同尺寸、同印面的 `SealMark` 首帧就有图。
    /// `face` 按 `SealMark` 的同一条规则合进 `style`：`style.face` 不是原印就用它，否则用 `face`（传环境里的那个）。
    nonisolated static func prepare(width: CGFloat, scale: CGFloat, style: SealInk.Style = .init(), face: SealFace = .original) async {
        let pixels = Int((width / SealInk.faceFraction * scale).rounded(.up))
        var style = style
        if style.face.isOriginal { style.face = face }
        _ = await SealInkCache.shared.image(for: .init(pixels: pixels, style: style, scale: scale))
    }
}

/// 生成不卡主线程：小图（分享图落款 26 pt、设置页尾 22 pt、段尾 30 pt，@3x 都在 110 px 以内）当场画，release 下一两毫秒，
/// 这样 `ImageRenderer` 同步导出时也有；大图在后台画，没好之前留空（换图时顶着上一张）。
/// `placeholder`（日期印的数字）：图没好之前先显示普通的字，图好了交叉淡入换成印；已在缓存里的直接是印。
/// 旋转只给印，字不转。
private struct SealInkImage: View {
    let request: SealInkCache.Request
    let scale: CGFloat
    var rotation = Angle.zero
    var placeholder: String? = nil
    @State private var loaded: (request: SealInkCache.Request, image: CGImage)?
    /// 上一次显示的图。换印面、换深浅色时新图还在后台画，先顶着它，不空一下。
    /// 是引用：在 body 里记下来不触发重画。
    @State private var shown = Shown()

    private final class Shown {
        var image: CGImage?
    }

    private static let immediatePixels = 110

    var body: some View {
        let cache = SealInkCache.shared
        let fresh = cache.cached(request)
            ?? (loaded?.request == request ? loaded?.image : nil)
            ?? (request.pixels <= Self.immediatePixels ? cache.render(request) : nil)
        // 日期印不顶旧图：那是另一天的数字，宁可先显示字。
        let image = fresh ?? cache.olderGeneration(of: request) ?? (placeholder == nil ? shown.image : nil)
        if let fresh { shown.image = fresh }
        return ZStack {
            if let image {
                Image(decorative: image, scale: scale).resizable()
                    .rotationEffect(rotation)
                    .transition(.opacity)
                    // 每张图是一个新视图，换图时才有交叉淡入。
                    .id(ObjectIdentifier(image))
            } else if let placeholder {
                Text(placeholder)
                    .font(.callout.weight(.medium).monospacedDigit())
                    .foregroundStyle(.primary)
                    .transition(.opacity)
            }
        }
        .task(id: request) {
            guard cache.cached(request) == nil else { return }
            let request = request
            if let image = await cache.image(for: request) {
                // 第一次出现的“記”印照旧直接出现；换掉旧图、日期印从字换成印，0.15 s 交叉淡入。
                if placeholder == nil && shown.image == nil {
                    loaded = (request, image)
                } else {
                    withAnimation(.easeInOut(duration: 0.15)) { loaded = (request, image) }
                }
            }
        }
    }
}

/// 按像素尺寸缓存印蜕。系统在后台线程上调用 `render`，所以整个类型不在主线程隔离里。
nonisolated final class SealInkCache: @unchecked Sendable {
    static let shared = SealInkCache()

    struct Request: Hashable, Sendable {
        var pixels: Int
        var style: SealInk.Style
        var scale: CGFloat
        /// 日期印的数字；nil 是“記”印。
        var text: String?
        /// 文字印面跟着字体代走：宋体下载到了，键就变了，重画。原印、日期印永远是 0。
        var fontGeneration: Int

        init(pixels: Int, style: SealInk.Style, scale: CGFloat, text: String? = nil) {
            self.pixels = pixels
            self.style = style
            self.scale = scale
            self.text = text
            fontGeneration = text == nil && !style.face.isOriginal ? SealInkCache.shared.fontGeneration : 0
        }
    }

    private let lock = NSLock()
    private var images: [Request: CGImage] = [:]
    private var generation = 0

    var fontGeneration: Int { lock.withLock { generation } }

    /// 换一代，返回新的代数。旧代的图留在缓存里，新图画好之前先顶着。
    func fontsDidChange() -> Int {
        lock.withLock {
            generation += 1
            return generation
        }
    }

    /// 同一枚印上一代（字体没到时画的）的图。
    func olderGeneration(of request: Request) -> CGImage? {
        var older = request
        while older.fontGeneration > 0 {
            older.fontGeneration -= 1
            if let image = cached(older) { return image }
        }
        return nil
    }

    func cached(_ request: Request) -> CGImage? {
        lock.withLock { images[request] }
    }

    func render(_ request: Request) -> CGImage? {
        if let image = cached(request) { return image }
        let image = if let text = request.text {
            SealInk.dateStamp(pixels: request.pixels, text: text, style: request.style, scale: request.scale)
        } else {
            SealInk.impression(pixels: request.pixels, style: request.style, scale: request.scale)
        }
        if let image {
            lock.withLock {
                // 开屏每次落印换种子，别让缓存无限长。
                if images.count > 48 { images.removeAll() }
                images[request] = image
            }
        }
        return image
    }

    func image(for request: Request) async -> CGImage? {
        await Task.detached(priority: .userInitiated) { [self] in
            ImageBox(image: render(request))
        }.value.image
    }

    private struct ImageBox: @unchecked Sendable {
        let image: CGImage?
    }
}

/// 日期印：那一天的数字刻成一枚印（“这周”、小组件）。`width` 是印面边长，也是布局尺寸；毛边画在布局框外面一点。
/// 数字刻在图里，图在后台画好之前先显示普通的数字，不让日期空一下。
struct DateSeal: View {
    var text: String
    var width: CGFloat
    var style: SealInk.Style
    var rotation: Angle
    @Environment(\.displayScale) private var displayScale

    init(_ text: String, width: CGFloat, style: SealInk.Style = .init(), rotation: Angle = .zero) {
        self.text = text
        self.width = width
        self.style = style
        self.rotation = rotation
    }

    var body: some View {
        let outer = width / SealInk.faceFraction
        let pixels = Int((outer * displayScale).rounded(.up))
        Color.clear
            .frame(width: width, height: width)
            .overlay {
                SealInkImage(request: SealInkCache.Request(pixels: pixels, style: style, scale: displayScale, text: text),
                             scale: displayScale, rotation: rotation, placeholder: text)
                    .frame(width: outer, height: outer)
            }
            .accessibilityHidden(true)
    }
}

/// 印石。`side` 是印面边长，也是布局尺寸：和同样大小的 `SealMark` 中心对齐时，`lift` 0 的正面把它完整盖住。
/// 高出印面的部分、侧面和抬起的石头画在布局框外面。石头先按 `side` 和屏幕倍率画成位图（`SealStoneCache`），
/// 每帧只把位图按 `SealStone.transform(lift:)` 摆上去，不重算上百条路径。
struct SealStoneView: View, Animatable {
    var side: CGFloat
    var lift: CGFloat = 0
    @Environment(\.displayScale) private var displayScale

    var animatableData: CGFloat {
        get { lift }
        set { lift = newValue }
    }

    var body: some View {
        let canvas = SealStone.canvas(side: side)
        let image = SealStoneCache.shared.image(side: side, displayScale: displayScale)
        let side = side, lift = lift
        Canvas { context, _ in
            guard let image else { return }
            context.translateBy(x: -canvas.minX, y: -canvas.minY)
            context.scaleBy(x: side, y: side)
            context.concatenate(SealStone.transform(lift: lift))
            context.draw(Image(decorative: image, scale: 1).interpolation(.high), in: SealStone.outline)
        }
        .frame(width: canvas.width, height: canvas.height)
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

