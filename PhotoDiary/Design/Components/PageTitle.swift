import SwiftUI
import UIKit

// 标签页和从它们推入的页面，顶上没有条：大标题写在内容里，跟着一起滚走；内容从状态栏底下穿过去，只有纸钮浮在上面。
// 设置、编辑器、从照片添加这些弹出来的单子还是 `paperBar()`。

/// 页面自己的大标题，在内容的最上面。
struct PageTitle: View {
    let title: String
    /// 标题下面的小字，数字用圆体。
    var subtitle: Text? = nil
    /// 标签详情：名字前一枚主题色的荷札。
    var tag = false
    /// 日期：数字用圆体。
    var rounded = false
    /// 横着的 iPad：写在返回钮那一行，钮的右边，小字跟在标题后面。滚动视图要 `reachesTop()`。
    var inline = false
    @Environment(\.brand) private var brand

    /// 顶上那一行纸钮多高；字离状态栏下沿多远（汉字在行里偏下，比纸钮高一点才对得齐）。
    static let buttonRow: CGFloat = 44
    static let rowTop: CGFloat = 0
    /// 写在那一行时让开两头的纸钮。
    static let buttonClearance: CGFloat = 66

    var body: some View {
        let layout = inline
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if tag {
                    Image("glyph.tag")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(brand)
                        .accessibilityHidden(true)
                }
                Text(verbatim: title)
                    .font(.diary(inline ? 30 : 34, bold: true, relativeTo: .largeTitle))
                    .fontDesign(rounded ? .rounded : nil)
                    .foregroundStyle(Color.ink)
                    .lineLimit(inline ? 1 : 2)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
            }
            if let subtitle {
                subtitle
                    .font((inline ? Font.subheadline : .footnote).weight(.medium).monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, minHeight: inline ? Self.buttonRow : nil, alignment: .leading)
        .padding(.horizontal, inline ? Self.buttonClearance : Metrics.text)
        .padding(.top, inline ? Self.rowTop : 0)
    }
}

extension EnvironmentValues {
    /// 状态栏（刘海、灵动岛）占多高，不算导航栏。
    @Entry var statusBarInset: CGFloat = 0
}

extension View {
    /// 顶上没有条，滚走以后也不冒出居中的小标题。`spoken`：画面上没有标题的页面，给 VoiceOver 留一个。
    func openTop(spoken: String? = nil, veil: Bool = true) -> some View { modifier(OpenTop(spoken: spoken, veil: veil)) }

    /// 滚动视图从状态栏下沿开始排，不给导航栏留一行空：纸钮浮在第一行的右边。挂在 `ScrollView` 上。
    func reachesTop(_ enabled: Bool = true) -> some View { modifier(ReachesTop(enabled: enabled)) }
}

private struct OpenTop: ViewModifier {
    let spoken: String?
    /// 铺满整屏的画面（地图）不垫。
    var veil = true
    @Environment(\.statusBarInset) private var statusBar

    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectHidden(true, for: .top)
            // 内容一直滑到状态栏底下；只在钟点和电量那一行垫一层往下化开的纸色，字和照片滑过去时不和它们叠成一团。不占地方。
            .overlay(alignment: .top) {
                GeometryReader { geo in
                    LinearGradient(stops: [.init(color: Color.canvas, location: 0), .init(color: Color.canvas, location: 0.8), .init(color: Color.canvas.opacity(0), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        // 只垫状态栏那一行：iPad 的状态栏矮（24），导航栏那一截不算进来，不然第一行字被化掉半截；
                        // 也不能只有 24，化开的那一段正好落在钟点上。
                        .frame(height: min(statusBar > 0 ? max(statusBar, 36) : geo.safeAreaInsets.top, 62))
                        .opacity(veil ? 1 : 0)
                        .ignoresSafeArea(edges: .top)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 占住系统小标题的位置：`navigationTitle` 还在（返回、窗口的名字用它），只是不画出来。
                ToolbarItem(placement: .principal) {
                    Color.clear
                        .frame(width: 44, height: 30)
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: spoken ?? ""))
                        .accessibilityAddTraits([.isHeader, .isStaticText])
                        .accessibilityHidden(spoken == nil)
                }
                .sharedBackgroundVisibility(.hidden)
            }
    }
}

private struct ReachesTop: ViewModifier {
    let enabled: Bool
    @Environment(\.statusBarInset) private var inset

    func body(content: Content) -> some View {
        let on = enabled && inset > 0
        content
            .safeAreaPadding(.top, on ? inset : 0)
            .ignoresSafeArea(.container, edges: on ? .top : [])
    }
}
