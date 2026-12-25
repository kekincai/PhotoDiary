import SwiftUI

/// 正在加载：巴（`glyph.refresh`）匀速转。全 App 的等待都用它，不用系统的转圈；有进度的仍用进度条。
/// 减少动态效果时不转，墨色一深一浅地呼吸。
struct InkSpinner: View {
    /// 三档：按钮和行里 16，单独一枚 22，盖在整页或照片上 34。
    enum Size: CGFloat, CaseIterable { case small = 16, medium = 22, large = 34 }

    var size: Size = .small
    var color: Color = .ink
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 转一圈（呼吸时是由深到浅的一半）的秒数。
    nonisolated static let period: TimeInterval = 1.1

    init(_ size: Size = .small, color: Color = .ink) {
        self.size = size
        self.color = color
    }

    var body: some View {
        // 按时刻算角度，不用 repeatForever：旁边的内容换了位置、重新排版时，那种动画会把图标甩出去。
        TimelineView(.animation) { timeline in
            // 导航栏的按钮里也用：那里只认按 UIImage 加载的符号（见 Image.bridged）。
            Image(uiImage: Self.symbol(size))
                .renderingMode(.template)
                .foregroundStyle(color)
                .rotationEffect(.degrees(reduceMotion ? 0 : Self.angle(at: timeline.date)))
                .opacity(reduceMotion ? Self.breath(at: timeline.date) : 1)
        }
        .frame(width: size.rawValue, height: size.rawValue)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("正在加载"))
    }

    private static func symbol(_ size: Size) -> UIImage {
        UIImage(named: "glyph.refresh")?
            .withConfiguration(UIImage.SymbolConfiguration(pointSize: size.rawValue, weight: .medium)) ?? UIImage()
    }

    /// 0…360，每 1.1 秒一圈，匀速。
    nonisolated static func angle(at date: Date) -> Double {
        let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        return (phase < 0 ? phase + 1 : phase) * 360
    }

    /// 0.4…1，一呼一吸两个 1.1 秒。
    nonisolated static func breath(at date: Date) -> Double {
        0.7 + 0.3 * cos(date.timeIntervalSinceReferenceDate / period * .pi)
    }
}
