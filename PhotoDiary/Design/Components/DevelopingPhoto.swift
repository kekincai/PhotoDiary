import SwiftUI
import Photos

/// 一张正在显影的照片：先是一片乳白，暗部先浮出来、颜色是淡的，
/// 亮部最后褪去乳白，色彩和反差一起到位。
///
/// `active` 第一次为真、并且照片已经取到时开始显影；显影过的不再重来。
/// 动画只是这张照片自己的，翻页、点按都不等它；按住（`holdsStill`）时停在那一刻，松手接着显。“减少动态效果”时照片直接出现（淡入）。
///
/// 每一帧用 Metal 着色器逐像素算（Developing.metal）：每个像素按自己的亮度决定什么时候显出来，
/// 药水的斑让整张有先后，刚出来时带颗粒。
struct DevelopingPhoto: View {
    let id: String
    var active = true
    var pointSize: CGSize

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.holdsStill) private var held
    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    @State private var development = Development()

    var body: some View {
        DevelopingLayer.milk
            .overlay {
                if let image {
                    TimelineView(.animation(paused: !development.isRunning)) { timeline in
                        DevelopingLayer(image: image, progress: development.progress(at: timeline.date), seed: Self.seed(for: id))
                    }
                        .transition(.opacity.animation(.easeOut(duration: 0.2)))
                }
            }
            .clipped()
            .task(id: id) {
                // 一年回顾里是整屏的卡片：放宽封顶，不然放大后发糊。
                let px = AssetImages.pixelSize(points: pointSize, scale: scale, cap: AssetImages.largePixels)
                for await img in AssetImages.shared.images(for: id, pixelSize: px, contentMode: .aspectFill, allowNetwork: true) {
                    image = img
                    develop()
                }
            }
            .onChange(of: active) { develop() }
            .onChange(of: held) { _, held in
                if held { development.pause(at: .now) } else { development.resume(at: .now) }
            }
            // 显完了就停表。
            .task(id: development) {
                guard development.isRunning else { return }
                try? await Task.sleep(for: .seconds(development.remaining(at: .now)))
                if !Task.isCancelled { development.finish() }
            }
            .accessibilityHidden(true)
    }

    /// 照片 id 的字节和，稳定（String 的 hashValue 每次启动都不同）。
    private static func seed(for id: String) -> Float {
        Float(id.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) % 9973 }) / 97
    }

    private func develop() {
        guard active, image != nil, development == Development() else { return }
        if reduceMotion {
            development.finish()
        } else {
            development.begin(at: .now)
            if held { development.pause(at: .now) }
        }
    }
}

/// 一张照片显到哪儿了：一块可以按停、再接着走的表。
struct Development: Equatable {
    static let duration: Double = 2.6
    private static let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.3, y: 0), endControlPoint: UnitPoint(x: 0.25, y: 1))

    private enum Phase: Equatable {
        case waiting
        /// 从这一刻走起，之前已经走了多少秒。
        case running(since: Date, after: Double)
        case paused(after: Double)
        case done
    }
    private var phase = Phase.waiting

    var isRunning: Bool { if case .running = phase { true } else { false } }

    mutating func begin(at now: Date) {
        if phase == .waiting { phase = .running(since: now, after: 0) }
    }

    mutating func pause(at now: Date) {
        if case .running = phase { phase = .paused(after: seconds(at: now)) }
    }

    mutating func resume(at now: Date) {
        if case .paused(let after) = phase { phase = .running(since: now, after: after) }
    }

    mutating func finish() { phase = .done }

    func remaining(at now: Date) -> Double { max(0, Self.duration - seconds(at: now)) }

    /// 0 是一片乳白，1 是显完了。
    func progress(at now: Date) -> Double { Self.curve.value(at: seconds(at: now) / Self.duration) }

    private func seconds(at now: Date) -> Double {
        switch phase {
        case .waiting: 0
        case .running(let since, let after): min(Self.duration, after + max(0, now.timeIntervalSince(since)))
        case .paused(let after): after
        case .done: Self.duration
        }
    }
}

extension EnvironmentValues {
    /// 按住不放：自己会动的东西（显影）都停在这一刻。
    @Entry var holdsStill = false
}

/// 按进度画一帧：表走到哪儿，就把进度交给着色器。
private struct DevelopingLayer: View {
    let image: UIImage
    var progress: Double

    static let milk = Color(hex: "#E9E3D6")

    /// 药水斑的种子：每张照片不一样，同一张每次一样。
    var seed: Float

    var body: some View {
        let photo = Image(uiImage: image).resizable().scaledToFill()
        if progress >= 1 {
            photo
        } else {
            let p = Float(progress), milk = Self.milk
            photo.visualEffect { content, proxy in
                content.colorEffect(ShaderLibrary.develop(
                    .float(p), .float2(proxy.size), .color(milk), .float(seed)))
            }
        }
    }
}
