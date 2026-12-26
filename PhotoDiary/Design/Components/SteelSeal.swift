import CoreImage
import SealKit
import SwiftUI

/// 钢印：原印的联珠边和字，不沾墨，把底下的邮票、卡纸、照片压出凹凸。
/// 和朱红的印（`SealMark`）不是一样东西：那枚是署名，一屏最多一枚；钢印是这张明信片出厂时就压着的，每张都有。
/// 印面跟设置里选的走（环境里的 `sealFace`）。
enum SteelSeal {
    /// 盖得略斜。
    static let tilt: Angle = .degrees(-10)
    /// 凸起多少（着色器里坡度的倍数）。印小了坡就陡，按边长折算，大小不同的印凸得一样高。
    static func depth(side: CGFloat) -> CGFloat { 3 * side / 58 }

    /// 印面的高度图：白是高处，边柔过，四周留了白。`side` 是它在界面上的边长（点），已含留白。
    struct Relief {
        let image: Image
        let side: CGFloat
    }

    private struct Key: Hashable {
        let pixels: Int
        let face: SealFace
    }

    private static var cache: [Key: Relief] = [:]
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    /// `side` 见方的一枚印面压出来的高度图。画一次记着：一屏的明信片用的是同一张。
    static func relief(side: CGFloat, face: SealFace, displayScale: CGFloat) -> Relief {
        let pixels = max(Int((side * displayScale).rounded(.up)), 1), key = Key(pixels: pixels, face: face)
        if let made = cache[key] { return made }
        // 坡的宽度：印越大坡越宽，凸起来的边是圆的。
        let soften = Double(pixels) * 0.017, margin = Int((soften * 3).rounded(.up)), full = pixels + margin * 2
        var image: CGImage?
        if let seal = SealCache.shared.image(.init(pixels: pixels, style: .init(tone: .light, face: face))),
           let cg = CGContext(data: nil, width: full, height: full, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            cg.translateBy(x: CGFloat(full) / 2, y: CGFloat(full) / 2)
            // CGContext 的 y 朝上，角度反过来。
            cg.rotate(by: -tilt.radians)
            cg.draw(seal, in: CGRect(x: -CGFloat(pixels) / 2, y: -CGFloat(pixels) / 2, width: CGFloat(pixels), height: CGFloat(pixels)))
            if let sharp = cg.makeImage() {
                let blurred = CIImage(cgImage: sharp).applyingGaussianBlur(sigma: soften)
                image = context.createCGImage(blurred, from: CGRect(x: 0, y: 0, width: full, height: full))
            }
        }
        let made = Relief(image: Image(decorative: image ?? blank, scale: displayScale), side: CGFloat(full) / displayScale)
        if image != nil { cache[key] = made }
        return made
    }

    /// 画不出来时垫的一张空图：高度处处是零，等于没盖。
    private static let blank: CGImage = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
}

extension View {
    /// 盖一枚钢印：`center` 是印心（这个视图自己的坐标），`side` 是印面的边长。
    /// 压的是这个视图里的东西本身。一枚印跨着几层时，只给它碰到的那几层加，位置写同一个；
    /// 别把整张卡一起包进来：卡上别的画布（`Canvas`）进了着色器，边上会被多描出淡淡的一圈。
    /// 这一层得是 SwiftUI 自己画的：系统视图（实况照片、视频、文本框）和一色的纸用 `SteelSealLight` 叠在上面。
    /// `shown` 为假时抬起来（不换视图，里面的状态不丢）。
    func steelSeal(at center: CGPoint, side: CGFloat, shown: Bool = true) -> some View {
        modifier(SteelSealPress(center: center, side: side, shown: shown))
    }
}

private struct SteelSealPress: ViewModifier {
    let center: CGPoint
    let side: CGFloat
    let shown: Bool
    @Environment(\.sealFace) private var face
    @Environment(\.displayScale) private var displayScale

    func body(content: Content) -> some View {
        let relief = SteelSeal.relief(side: side, face: face, displayScale: displayScale)
        // 垫一圈再算：卡纸的影子在边框外面，不垫会被裁掉。
        let pad: CGFloat = 24
        content.padding(pad)
            .layerEffect(ShaderLibrary.embossPress(.image(relief.image),
                                                   .float2(CGPoint(x: center.x + pad - relief.side / 2, y: center.y + pad - relief.side / 2)),
                                                   .float2(CGSize(width: relief.side, height: relief.side)), .float(shown ? SteelSeal.depth(side: side) : 0)),
                         maxSampleOffset: CGSize(width: 3, height: 3))
            .padding(-pad)
    }
}

/// 钢印落在系统画的东西上的那一块：只有明暗，底下的图不跟着错开。放进 `.overlay` 里，用 `.position` 摆到印心。
struct SteelSealLight: View {
    let side: CGFloat
    @Environment(\.sealFace) private var face
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let relief = SteelSeal.relief(side: side, face: face, displayScale: displayScale)
        Rectangle().fill(.black)
            .frame(width: relief.side, height: relief.side)
            .colorEffect(ShaderLibrary.embossLight(.image(relief.image), .float2(CGSize(width: relief.side, height: relief.side)), .float(SteelSeal.depth(side: side))))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
