import SwiftUI

/// 下拉了多少（见 SearchView.pull）。
@Observable
final class PullAmount {
    var value: CGFloat = 0
}

/// 跟着下拉移动的镜子；只有它读下拉的距离。
struct PullToClearIndicator: View {
    let pull: PullAmount
    let threshold: CGFloat
    let armed: Bool

    var body: some View {
        PullToClear(progress: pull.value / threshold, armed: armed)
            .offset(y: pull.value / 2 - PullToClear.size / 2)
    }
}

/// 下拉清除筛选的提示：搜索图标的那面镜子，镜里的富士随着下拉沉下去，拉够了镜面变成主题色；松手筛选条件就清掉了。
/// “减少动态效果”时富士不沉、镜子不缩放，只变颜色。
struct PullToClear: View {
    let progress: CGFloat
    let armed: Bool
    @Environment(\.brand) private var brand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let size: CGFloat = 48

    /// 富士沉下去多少。先慢后快：刚拉的时候镜子还淡，山要等看得清了再沉。
    static func sink(_ progress: Double, reduceMotion: Bool) -> Double { reduceMotion ? 0 : progress * progress }

    static func scale(_ progress: Double, armed: Bool, reduceMotion: Bool) -> Double {
        reduceMotion ? 1 : armed ? 1.12 : 0.55 + 0.45 * progress
    }

    var body: some View {
        let p = Double(min(max(progress, 0), 1))
        Mirror(sink: Self.sink(p, reduceMotion: reduceMotion), flush: armed ? 1 : 0, brand: brand)
            .frame(width: Self.size, height: Self.size)
            .scaleEffect(Self.scale(p, armed: armed, reduceMotion: reduceMotion))
            .opacity(p)
            .animation(.snappy, value: armed)
            .accessibilityHidden(true)
    }
}

/// 一面带柄的圆镜，和 `glyph.search` 同一个造型（24 格的坐标也一样），镜里的山能沉到水平线下面。
struct Mirror: View, Animatable {
    /// 富士沉下去多少：0 全露着，1 全没了。
    var sink: Double
    /// 镜面变成主题色多少。
    var flush: Double
    let brand: Color

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(sink, flush) }
        set { sink = newValue.first; flush = newValue.second }
    }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            let glass = Path(ellipseIn: CGRect(x: 4, y: 4, width: 13.2, height: 13.2))
            context.fill(glass, with: .color(.paperCard))
            context.drawLayer { inside in
                inside.clip(to: glass)
                // 水平线：山从这里沉下去，线下面看不见。
                inside.clip(to: Path(CGRect(x: 0, y: 0, width: 24, height: Self.horizon)))
                inside.translateBy(x: 0, y: (Self.horizon - Self.summit) * min(max(sink, 0), 1))
                inside.fill(Self.fuji, with: .color(.glyphTone))
                inside.stroke(Self.snowLine, with: .color(.paperCard), style: StrokeStyle(lineWidth: 0.75, lineCap: .round, lineJoin: .round))
            }
            context.fill(glass, with: .color(brand.opacity(flush)))
            context.stroke(glass, with: .color(.ink), lineWidth: 1.8)
            var handle = Path()
            handle.move(to: CGPoint(x: 15.7, y: 15.7))
            handle.addLine(to: CGPoint(x: 20.4, y: 20.4))
            context.stroke(handle, with: .color(.ink), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
    }

    private static let horizon: CGFloat = 13.9
    private static let summit: CGFloat = 8.4

    private static let fuji = Path { path in
        path.move(to: CGPoint(x: 5.4, y: 14))
        path.addCurve(to: CGPoint(x: 9.6, y: 8.5), control1: CGPoint(x: 8.4, y: 13.2), control2: CGPoint(x: 8.3, y: 10.4))
        path.addLine(to: CGPoint(x: 11.6, y: 8.5))
        path.addCurve(to: CGPoint(x: 15.8, y: 14), control1: CGPoint(x: 12.9, y: 10.4), control2: CGPoint(x: 12.8, y: 13.2))
        path.closeSubpath()
    }

    private static let snowLine = Path { path in
        path.addLines([(8.0, 11.2), (9.1, 10.2), (9.8, 11.3), (10.6, 10.2), (11.4, 11.3), (12.1, 10.2), (13.2, 11.2)]
            .map { CGPoint(x: $0.0, y: $0.1) })
    }
}
