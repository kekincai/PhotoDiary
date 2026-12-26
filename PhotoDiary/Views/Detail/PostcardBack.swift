import SwiftUI

// 详情页的下半是这张明信片的背面：和编辑器里写字的那张纸（RuledPage）、列表卡的通信栏是同一种——
// 白纸卡，横格，字一行一行坐在线上。地点是通信栏上那排邮编方格，标签挂在卡底。

/// 横格纸上的一摞：每个孩子的第一条基线都落在格子上，一行字占一格（字的行高要先定成 `pitch`，见 `onRules`）。
/// 基线在哪是量出来的，不靠算字体的升降：换字体、换字号、中英文混排都对得齐。
/// 可以套着用：一段是一摞，段和段再摞起来。
struct RuledStack: Layout {
    /// 一格多高。
    let pitch: CGFloat

    /// 基线在一格里离格顶多远。只决定整摞字离上边多远；线跟着基线走（`onRules`）。
    private var base: CGFloat { Self.base(pitch) }
    static func base(_ pitch: CGFloat) -> CGFloat { (pitch * 0.76).rounded() }

    private func width(_ proposal: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: proposal.width, height: nil) }

    /// 每个孩子占几格：第一条基线到最后一条基线之间有几个行高。
    private func rows(_ subviews: Subviews, _ proposal: ProposedViewSize) -> [Int] {
        subviews.map { view in
            let d = view.dimensions(in: width(proposal))
            return max(1, Int(((d[VerticalAlignment.lastTextBaseline] - d[VerticalAlignment.firstTextBaseline]) / pitch).rounded()) + 1)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widest = subviews.map { $0.sizeThatFits(width(proposal)).width }.max() ?? 0
        return CGSize(width: proposal.width ?? widest, height: CGFloat(rows(subviews, proposal).reduce(0, +)) * pitch)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let inside = ProposedViewSize(width: bounds.width, height: nil)
        var row = 0
        for (view, rows) in zip(subviews, rows(subviews, inside)) {
            let first = view.dimensions(in: inside)[VerticalAlignment.firstTextBaseline]
            view.place(at: CGPoint(x: bounds.minX, y: bounds.minY + CGFloat(row) * pitch + base - first), anchor: .topLeading, proposal: inside)
            row += rows
        }
    }

    /// 套在外面的一摞要知道这一摞的第一条、最后一条基线在哪。
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        if guide == .firstTextBaseline { return bounds.minY + base }
        if guide == .lastTextBaseline {
            let total = rows(subviews, ProposedViewSize(width: bounds.width, height: nil)).reduce(0, +)
            return bounds.minY + CGFloat(max(total, 1) - 1) * pitch + base
        }
        return nil
    }
}

/// 一块字底下的横格：每行一条，在基线下面 `drop`。
private nonisolated struct RuleLines: Shape {
    let pitch: CGFloat
    let drop: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for row in 0..<max(1, Int((rect.height / pitch).rounded())) {
            // 半点线落在像素上，不发虚。
            let y = (drop + CGFloat(row) * pitch).rounded() + 0.25
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}

private struct OnRules: ViewModifier {
    let page: RuledPage
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .lineHeight(.exact(points: page.pitch))
            .frame(maxWidth: .infinity, alignment: .leading)
            // 线的顶对着第一行字的基线：字在哪，线就在它下面。
            .background(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                RuleLines(pitch: page.pitch, drop: page.rule - page.baseline)
                    .stroke(Color.ink.opacity(RuledPage.ruleOpacity(dark: scheme == .dark, high: contrast == .increased)), lineWidth: 0.5)
                    .alignmentGuide(.firstTextBaseline) { _ in 0 }
                    .accessibilityHidden(true)
            }
    }
}

private struct OnRuleMark: ViewModifier {
    let page: RuledPage

    func body(content: Content) -> some View {
        // 不是字的东西（一排齿孔）：自己的中线落在这一格横格的位置上，代替那条线。
        let drop = page.rule - page.baseline
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .alignmentGuide(.firstTextBaseline) { $0.height / 2 - drop }
            .alignmentGuide(.lastTextBaseline) { $0.height / 2 - drop }
    }
}

extension View {
    /// 写在横格上的字：行高定成一格，每一行底下一条线。放在 `RuledStack` 里。
    func onRules(_ page: RuledPage) -> some View { modifier(OnRules(page: page)) }

    /// 占一格、放在横格那条线的位置上的记号（不画线）。放在 `RuledStack` 里。
    func onRule(_ page: RuledPage) -> some View { modifier(OnRuleMark(page: page)) }
}

/// 把剩下的高度补满横格：接着上面那一摞的格子往下画，放不下一整格就不画。
/// 详情页两面并排时用：背面和正面一样高，字写不满的地方也是横格纸。紧跟在 `RuledStack` 下面，中间不留缝。
struct RuledFill: View {
    let page: RuledPage
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let ink = Color.ink.opacity(RuledPage.ruleOpacity(dark: scheme == .dark, high: contrast == .increased))
        Canvas { context, size in
            let first = RuledStack.base(page.pitch) + page.rule - page.baseline
            var path = Path(), row = 0
            while CGFloat(row + 1) * page.pitch <= size.height {
                let y = (first + CGFloat(row) * page.pitch).rounded() + 0.25
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                row += 1
            }
            context.stroke(path, with: .color(ink), lineWidth: 0.5)
        }
        .frame(maxWidth: .infinity, idealHeight: 0, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}

/// 一行空着的横格：正文后面多留一行，还能接着写。
struct BlankRule: View {
    let page: RuledPage

    var body: some View {
        Text(verbatim: " ").font(.diary(RuledPage.size)).onRules(page).accessibilityHidden(true)
    }
}
