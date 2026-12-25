import MapKit
import Metal
import SwiftUI
import UIKit

// 我们自己画的那张地图：纸上淡淡一层水色是海，陆地是纸，一根细的藏青岸线，岸外一道细水线。没有路，没有国界，没有别的地名。
// 盖在苹果底图上面，跟着它的镜头走；每一帧只换几个数，路径不重建（见 Coast.metal、CoastAtlas）。

/// 镜头：正中间是哪里，屏幕上一点是多少地图点。
nonisolated struct MapFrame: Equatable, Sendable {
    var center: MKMapPoint
    var scale: Double
    var size: CGSize

    static func == (a: MapFrame, b: MapFrame) -> Bool { a.center.x == b.center.x && a.center.y == b.center.y && a.scale == b.scale && a.size == b.size }

    var rect: MKMapRect {
        let w = size.width * scale, h = size.height * scale
        return MKMapRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
    }

    /// 在屏幕上的哪里。地图横着是接起来的，取离画面近的那一份。
    func point(_ p: MKMapPoint) -> CGPoint {
        CGPoint(x: size.width / 2 + Self.wrap(p.x - center.x) / scale, y: size.height / 2 + (p.y - center.y) / scale)
    }

    /// 横着差多少，走近的那一边。
    static func wrap(_ dx: Double) -> Double { dx - (dx / MKMapSize.world.width).rounded() * MKMapSize.world.width }

    /// 屏幕上一点是地面上的几米。
    var metersPerPoint: Double { scale / MKMapPointsPerMeterAtLatitude(center.coordinate.latitude) }
}

/// 图上的四种颜色。海是图标里那块水色调进纸里，深色下调进夜空。
struct CoastInks: Equatable {
    let sea: UIColor, ripple: UIColor, land: UIColor, coast: UIColor

    init(dark: Bool, high: Bool) {
        let traits = UITraitCollection { $0.userInterfaceStyle = dark ? .dark : .light; $0.accessibilityContrast = high ? .high : .normal }
        func fixed(_ color: Color) -> UIColor { UIColor(color).resolvedColor(with: traits) }
        let water = fixed(.glyphTone), ink = fixed(.ink)
        if dark {
            let night = fixed(.canvas)
            // 海沉下去一点，陆地提亮一档：一眼分得开，都还是夜里的纸。
            sea = night.blended(with: water, 0.07); ripple = night.blended(with: water, 0.30)
            land = fixed(.tile).blended(with: water, 0.06); coast = ink.blended(with: night, high ? 0 : 0.35)
        } else {
            let paper = fixed(.canvas)
            // 纸上淡淡刷一层水色是海，陆地就是纸；岸线是一根细的藏青线。
            sea = paper.blended(with: water, 0.2); ripple = paper.blended(with: water, 0.5)
            land = paper; coast = ink.blended(with: water, high ? 0 : 0.3)
        }
    }
}

/// 显卡上的那一份：管线、解开的块。
@MainActor private final class CoastPress {
    static let shared = CoastPress()

    struct Tile { let buffer: any MTLBuffer; let rippled: Int, landStroked: Int, land: Int, lakeStroked: Int, lake: Int; let grid: Int }

    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let distance, sea, flat, stroke, fill: any MTLRenderPipelineState
    /// 照着模板填、填完清掉；翻转模板；不看模板。
    let cover, flip, plain: any MTLDepthStencilState
    private(set) var atlas: CoastAtlas?
    private var tiles: [CoastAtlas.Key: Tile?] = [:]
    private var recent: [CoastAtlas.Key] = []

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary() else { return nil }
        self.device = device
        self.queue = queue
        func pipeline(_ vertex: String, _ fragment: String?, _ format: MTLPixelFormat = .bgra8Unorm, stencil: Bool = true, blend: (MTLRenderPipelineColorAttachmentDescriptor) -> Void = { _ in }) -> (any MTLRenderPipelineState)? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = fragment.flatMap { library.makeFunction(name: $0) }
            d.colorAttachments[0].pixelFormat = format
            if stencil { d.stencilAttachmentPixelFormat = .stencil8 }
            blend(d.colorAttachments[0])
            return try? device.makeRenderPipelineState(descriptor: d)
        }
        func state(_ compare: MTLCompareFunction, _ pass: MTLStencilOperation) -> (any MTLDepthStencilState)? {
            let s = MTLStencilDescriptor()
            s.stencilCompareFunction = compare
            s.depthStencilPassOperation = pass
            let d = MTLDepthStencilDescriptor()
            d.frontFaceStencil = s
            d.backFaceStencil = s
            return device.makeDepthStencilState(descriptor: d)
        }
        guard let distance = pipeline("coastStrokeVertex", "coastDistance", .r16Float, stencil: false, blend: {
                  $0.isBlendingEnabled = true; $0.rgbBlendOperation = .min; $0.alphaBlendOperation = .min
                  $0.sourceRGBBlendFactor = .one; $0.destinationRGBBlendFactor = .one
              }),
              let sea = pipeline("coastSheetVertex", "coastSea"), let flat = pipeline("coastSheetVertex", "coastFlat"),
              let stroke = pipeline("coastStrokeVertex", "coastStroke", blend: {
                  $0.isBlendingEnabled = true
                  $0.sourceRGBBlendFactor = .one; $0.destinationRGBBlendFactor = .oneMinusSourceAlpha
                  $0.sourceAlphaBlendFactor = .one; $0.destinationAlphaBlendFactor = .oneMinusSourceAlpha
              }),
              let fill = pipeline("coastFillVertex", nil, blend: { $0.writeMask = [] }),
              let cover = state(.notEqual, .zero), let flip = state(.always, .invert), let plain = state(.always, .keep) else { return nil }
        (self.distance, self.sea, self.flat, self.stroke, self.fill) = (distance, sea, flat, stroke, fill)
        (self.cover, self.flip, self.plain) = (cover, flip, plain)
    }

    func load() async -> Bool {
        if atlas == nil { atlas = await CoastAtlas.shared.value }
        return atlas != nil
    }

    func tile(_ key: CoastAtlas.Key) -> Tile? {
        if let known = tiles[key] {
            if recent.last != key, let i = recent.lastIndex(of: key) { recent.remove(at: i); recent.append(key) }
            return known
        }
        var made: Tile?
        if let atlas, let s = atlas.segments(key), let buffer = device.makeBuffer(bytes: s.all, length: s.all.count * MemoryLayout<SIMD4<UInt16>>.stride, options: .storageModeShared) {
            made = Tile(buffer: buffer, rippled: s.rippled, landStroked: s.landStroked, land: s.land, lakeStroked: s.lakeStroked, lake: s.lake, grid: atlas.grid(key.z))
        }
        tiles[key] = .some(made)
        recent.append(key)
        // 一屏最多二十来块；多留几屏的。
        if recent.count > 240 { tiles[recent.removeFirst()] = nil }
        return made
    }
}

/// 自绘地图的画面。镜头一变就重画，和界面的其他部分在同一帧里换上去。
final class CoastView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private var metal: CAMetalLayer { layer as! CAMetalLayer }

    /// 水纹：离岸 9 点一道、4.6 点一道，一半的粗细。
    private static let rings = SIMD4<Float>(9, 0.36, 3.4, 0.3)
    /// 一点是几米时开始淡、淡完：外面一道、里面一道。海湾挤到一起时两道水纹会糊成一条粗边。
    private static func strength(_ meters: Double) -> SIMD2<Float> {
        func fade(_ from: Double, _ to: Double) -> Float { Float(1 - min(max(log(meters / from) / log(to / from), 0), 1)) }
        return SIMD2(0, fade(5000, 12000))
    }
    private static let coastWidth: Float = 1, lakeWidth: Float = 0.75

    private let press = CoastPress.shared
    private var frameNow: MapFrame?
    private var drawn: (frame: MapFrame, inks: CoastInks, ready: Bool)?
    private var stencil, distance: (any MTLTexture)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = true
        accessibilityElementsHidden = true
        if let press {
            metal.device = press.device
            metal.pixelFormat = .bgra8Unorm
            metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            metal.isOpaque = true
            // 和票、地名同一帧换上去，拖动时不脱节。
            metal.presentsWithTransaction = true
        }
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitDisplayScale.self]) { (view: CoastView, _) in view.redraw() }
        paintBackground()
        Task { [weak self] in
            if await self?.press?.load() == true { self?.redraw() }
        }
    }

    /// 进日记页时先备好管线和海岸线，打开地图的第一帧就画得出来。
    static func warm() { Task { _ = await CoastPress.shared?.load() } }

    required init?(coder: NSCoder) { fatalError() }

    /// 画不了（没有显卡）时不盖住苹果底图。
    var works: Bool { press != nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        redraw()
    }

    func show(_ frame: MapFrame) {
        frameNow = frame
        redraw()
    }

    private var inks: CoastInks { CoastInks(dark: traitCollection.userInterfaceStyle == .dark, high: traitCollection.accessibilityContrast == .high) }
    private func paintBackground() { metal.backgroundColor = inks.sea.cgColor }

    private struct TileUniform { var box: SIMD4<Float>; var view: SIMD2<Float>; var grid: Float; var halfWidth: Float; var scale: Float }
    private struct InkUniform { var sea, ripple, land, coast, rings: SIMD4<Float>; var strength: SIMD2<Float> }

    private func redraw() {
        guard let press, let frame = frameNow, bounds.width > 0, bounds.height > 0, window != nil else { return }
        let inks = inks, ready = press.atlas != nil
        if let drawn, drawn.frame == frame, drawn.inks == inks, drawn.ready == ready { return }
        if drawn?.inks != inks { paintBackground() }

        let scale = max(traitCollection.displayScale, 1), pixels = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if metal.drawableSize != pixels || stencil == nil {
            metal.contentsScale = scale
            metal.drawableSize = pixels
            func texture(_ format: MTLPixelFormat, _ w: CGFloat, _ h: CGFloat, _ usage: MTLTextureUsage) -> (any MTLTexture)? {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, Int(w)), height: max(1, Int(h)), mipmapped: false)
                d.usage = usage
                d.storageMode = .private
                return press.device.makeTexture(descriptor: d)
            }
            stencil = texture(.stencil8, pixels.width, pixels.height, .renderTarget)
            distance = texture(.r16Float, pixels.width, pixels.height, [.renderTarget, .shaderRead])
        }
        guard let stencil, let distance, let commands = press.queue.makeCommandBuffer(), let drawable = metal.nextDrawable() else { return }

        let view = SIMD2(Float(bounds.width), Float(bounds.height))
        let tiles = visibleTiles(frame, press)
        func each(_ encoder: any MTLRenderCommandEncoder, halfWidth: Float, scale: CGFloat, _ range: (CoastPress.Tile) -> (Int, Int)) {
            for (tile, box) in tiles {
                let (start, count) = range(tile)
                guard count > 0 else { continue }
                var uniform = TileUniform(box: box, view: view, grid: Float(tile.grid), halfWidth: halfWidth, scale: Float(scale))
                encoder.setVertexBuffer(tile.buffer, offset: start * MemoryLayout<SIMD4<UInt16>>.stride, index: 0)
                encoder.setVertexBytes(&uniform, length: MemoryLayout<TileUniform>.stride, index: 1)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
            }
        }

        // 第一遍：离岸多远。
        let first = MTLRenderPassDescriptor()
        first.colorAttachments[0].texture = distance
        first.colorAttachments[0].loadAction = .clear
        first.colorAttachments[0].clearColor = MTLClearColor(red: 1000, green: 0, blue: 0, alpha: 0)
        first.colorAttachments[0].storeAction = .store
        guard let near = commands.makeRenderCommandEncoder(descriptor: first) else { return }
        near.setRenderPipelineState(press.distance)
        each(near, halfWidth: Self.rings.z + 2, scale: scale) { (0, $0.rippled) }
        near.endEncoding()

        // 第二遍：海和水纹 → 陆地 → 海岸线 → 湖。
        let second = MTLRenderPassDescriptor()
        second.colorAttachments[0].texture = drawable.texture
        second.colorAttachments[0].loadAction = .dontCare
        second.colorAttachments[0].storeAction = .store
        second.stencilAttachment.texture = stencil
        second.stencilAttachment.loadAction = .clear
        second.stencilAttachment.clearStencil = 0
        second.stencilAttachment.storeAction = .dontCare
        guard let sheet = commands.makeRenderCommandEncoder(descriptor: second) else { return }
        func color(_ c: UIColor) -> SIMD4<Float> {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
            c.getRed(&r, green: &g, blue: &b, alpha: nil)
            return SIMD4(Float(r), Float(g), Float(b), 1)
        }
        var uniform = InkUniform(sea: color(inks.sea), ripple: color(inks.ripple), land: color(inks.land), coast: color(inks.coast), rings: Self.rings, strength: Self.strength(frame.metersPerPoint))
        var pixelsPerPoint = Float(scale)
        sheet.setRenderPipelineState(press.sea)
        sheet.setDepthStencilState(press.plain)
        sheet.setFragmentTexture(distance, index: 0)
        sheet.setFragmentBytes(&uniform, length: MemoryLayout<InkUniform>.stride, index: 0)
        sheet.setFragmentBytes(&pixelsPerPoint, length: MemoryLayout<Float>.stride, index: 1)
        sheet.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        func body(_ ink: SIMD4<Float>, width: Float, fill: (CoastPress.Tile) -> (Int, Int), line: (CoastPress.Tile) -> (Int, Int)) {
            var ink = ink, coast = uniform.coast
            sheet.setRenderPipelineState(press.fill)
            sheet.setDepthStencilState(press.flip)
            each(sheet, halfWidth: 0, scale: scale, fill)
            sheet.setRenderPipelineState(press.flat)
            sheet.setDepthStencilState(press.cover)
            sheet.setFragmentBytes(&ink, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            sheet.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            sheet.setRenderPipelineState(press.stroke)
            sheet.setDepthStencilState(press.plain)
            sheet.setFragmentBytes(&coast, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            each(sheet, halfWidth: width / 2, scale: scale, line)
        }
        body(uniform.land, width: Self.coastWidth, fill: { (0, $0.land) }, line: { (0, $0.landStroked) })
        body(uniform.sea, width: Self.lakeWidth, fill: { ($0.land, $0.lake) }, line: { ($0.land, $0.lakeStroked) })
        sheet.endEncoding()

        commands.commit()
        commands.waitUntilScheduled()
        drawable.present()
        drawn = (frame, inks, ready)
    }

    /// 画面上（四周多出水纹那么宽）的块，和它们在屏幕上的方框。
    private func visibleTiles(_ frame: MapFrame, _ press: CoastPress) -> [(CoastPress.Tile, SIMD4<Float>)] {
        guard let atlas = press.atlas else { return [] }
        let world = MKMapSize.world.width, points = world / frame.scale
        let z = min(max(Int(log2(points / CoastAtlas.span).rounded(.down)), 0), atlas.deepest), count = 1 << z, side = points / Double(count)
        // 世界的左上角在屏幕上的位置。
        let ox = frame.size.width / 2 - frame.center.x / frame.scale, oy = frame.size.height / 2 - frame.center.y / frame.scale
        let margin = Double(Self.rings.x) + 3
        func index(_ v: Double) -> Int { Int((v / side).rounded(.down)) }
        let top = max(0, index(-margin - oy)), bottom = min(count - 1, index(frame.size.height + margin - oy))
        guard top <= bottom else { return [] }
        var out: [(CoastPress.Tile, SIMD4<Float>)] = []
        for column in index(-margin - ox)...index(frame.size.width + margin - ox) {
            for row in top...bottom {
                guard let tile = press.tile(.init(z: z, x: ((column % count) + count) % count, y: row)) else { continue }
                out.append((tile, SIMD4(Float(ox + Double(column) * side), Float(oy + Double(row) * side), Float(ox + Double(column + 1) * side), Float(oy + Double(row + 1) * side))))
            }
        }
        return out
    }
}
