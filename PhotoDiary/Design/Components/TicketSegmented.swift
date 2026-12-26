import SwiftUI

/// 分段是一条连票：“从照片添加”的范围。选中的那张撕起一点。
struct TicketSegmented<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        FittedRow(fills: false) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button { selection = option } label: {
                    SegmentLabel(title: title(option), glyph: nil, titleFont: .subheadline, selected: selected)
                        .foregroundStyle(selected ? Color.ink : Color.inkSecondary)
                        .padding(.horizontal, Metrics.Spacing.m)
                        .frame(minWidth: 58)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(TicketCellStyle(selected: selected, first: option == options.first, last: option == options.last, radius: 8))
                .accessibilityLabel(Text(title(option)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        // 浮在内容上，不能无限变大。
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// 一行排开，各取所需：每项先拿到自己文字的宽度，剩下的平分；放不下才一起按比例缩。
/// 平分的话，“Calendar”“カレンダー”这样长的名字会被单独缩小，挤在一格里。标签栏旁的视图切换、分段都用。
struct FittedRow: Layout {
    var fills = true
    /// 行高由外面给：给了高度就占满，各项不用自己带着高度。
    /// 标签栏收起、展开时这一排的高度在做动画，各项自己要多大并没有变，这样就不用每一帧把四项重量一遍。
    var tall = false

    /// 各项自己要多大：量一遍，算尺寸和摆放共用。哪一项变了，系统会换一份新的（`updateCache` 默认重建）。
    struct Sizes { var ideal: [CGSize]? }

    func makeCache(subviews: Subviews) -> Sizes { Sizes() }

    private func ideal(_ subviews: Subviews, _ cache: inout Sizes) -> [CGSize] {
        if let sizes = cache.ideal, sizes.count == subviews.count { return sizes }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        cache.ideal = sizes
        return sizes
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Sizes) -> CGSize {
        let ideal = ideal(subviews, &cache)
        let total = ideal.reduce(0) { $0 + $1.width.rounded(.up) }
        let width = fills ? proposal.width.map { $0.isFinite ? $0 : total } ?? total : total
        let natural = ideal.map(\.height).max() ?? 0
        let height = tall ? proposal.height.map { $0.isFinite ? $0 : natural } ?? natural : natural
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Sizes) {
        let ideal = ideal(subviews, &cache).map { $0.width.rounded(.up) }
        let total = ideal.reduce(0, +)
        guard !subviews.isEmpty, total > 0 else { return }
        let spare = (bounds.width - total) / CGFloat(subviews.count)
        var x: CGFloat = 0
        for (subview, natural) in zip(subviews, ideal) {
            // 格与格的边落在整点上：两格各咬的半个缺口才拼得起来。
            let end = (x + (spare >= 0 ? natural + spare : natural * bounds.width / total))
            let left = x.rounded(), right = min(end.rounded(), bounds.width)
            subview.place(at: CGPoint(x: bounds.minX + left, y: bounds.minY), proposal: ProposedViewSize(width: right - left, height: bounds.height))
            x = end
        }
    }
}
