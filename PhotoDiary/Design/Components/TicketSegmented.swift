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

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let total = ideal.reduce(0) { $0 + $1.width.rounded(.up) }
        let width = fills ? proposal.width.map { $0.isFinite ? $0 : total } ?? total : total
        return CGSize(width: width, height: ideal.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width.rounded(.up) }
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
