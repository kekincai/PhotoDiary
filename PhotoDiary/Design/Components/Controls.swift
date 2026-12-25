import SwiftUI

/// 浮在内容上的玻璃分段控件（iPad 上日记的四种视图），和底部的标签栏一种材质。
/// 给了 `glyph` 时每段是小图标加名字，放不下只留图标。
struct GlassSegmented<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    var glyph: ((Value) -> String)? = nil
    /// 点已选中的那一段。
    var onReselect: (() -> Void)? = nil
    @Namespace private var pill

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(titles: true)
            if glyph != nil { row(titles: false) }
        }
        .padding(Metrics.Spacing.xs)
        .glassEffect(.regular.interactive(), in: .capsule)
        // 浮在内容上，不能无限变大；再大的字号靠长按看大字。
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .animation(.snappy, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func row(titles: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    if selected { onReselect?() } else { selection = option }
                } label: {
                    SegmentLabel(title: title(option), glyph: glyph?(option), titleFont: titles ? .subheadline : nil, selected: selected)
                        .foregroundStyle(selected ? Color.ink : Color.inkSecondary)
                        .padding(.horizontal, Metrics.Spacing.m)
                        .frame(minWidth: 58, minHeight: 32)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Color.primary.opacity(0.075))
                                    .matchedGeometryEffect(id: titles ? "pill" : "pill-icon", in: pill)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.press)
                .accessibilityLabel(Text(title(option)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// 分段控件里的一段：小图标加名字，或只有一样。选中的字粗一档，但一直按粗的占位，换选中时旁边的不跟着挪。
/// 图标一直是 15 pt（随动态字体）；名字由外面的按钮读出来（`accessibilityLabel`）。
struct SegmentLabel: View {
    let title: String
    var glyph: String? = nil
    /// 名字的字号；空的就只留图标。
    var titleFont: Font? = .subheadline
    let selected: Bool

    var body: some View {
        HStack(spacing: 3) {
            if let glyph { Image(glyph).font(.subheadline.weight(selected ? .semibold : .medium)) }
            if let titleFont {
                Text(title)
                    .fontWeight(.semibold)
                    .hidden()
                    .overlay {
                        Text(title)
                            .fontWeight(selected ? .semibold : .medium)
                            .minimumScaleFactor(0.7)
                    }
                    .font(titleFont)
            }
        }
        .lineLimit(1)
    }
}

extension View {
    /// `trigger` 每变一次，`flag` 亮 1.5 秒再灭：“已拷贝”、同步发出后的对勾。连着点时从最后一次算起。
    func flash(_ flag: Binding<Bool>, on trigger: Int) -> some View {
        task(id: trigger) {
            guard trigger > 0 else { return }
            flag.wrappedValue = true
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { flag.wrappedValue = false }
        }
    }
}

/// 分组标题（22pt 日记字体粗体，里面的数字用圆体）；可点的组带暖灰箭头。
struct SectionTitle: View {
    let title: String
    var chevron = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(Self.roundingDigits(title))
                .font(.diary(22, bold: true, relativeTo: .title2))
                .foregroundStyle(Color.ink)
            if chevron {
                Image("glyph.chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.meta)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// 只有数字换成圆体，别的字还是日记字体。
    static func roundingDigits(_ title: String) -> AttributedString {
        var out = AttributedString()
        for character in title {
            var piece = AttributedString(String(character))
            if character.isASCII, character.isNumber { piece.font = .numeral(22, weight: .semibold, relativeTo: .title2) }
            out += piece
        }
        return out
    }
}

/// 胶囊：亚麻底（地点、时间），外加一圈 0.5pt 细边；`border` 传 nil 去掉。
struct Chip<Content: View>: View {
    var height: CGFloat = 36
    var fill: Color = .tile
    var border: Color? = .rim
    @ViewBuilder var content: Content

    var body: some View {
        // 最小高度：字号调大时胶囊跟着长高，不把字裁掉。
        HStack(spacing: 6) { content }
            .padding(.horizontal, Metrics.Spacing.l)
            .padding(.vertical, 6)
            .frame(minHeight: height)
            .background(fill, in: .capsule)
            .overlay {
                if let border { Capsule().strokeBorder(border, lineWidth: 0.5) }
            }
    }
}

/// 自动换行排列的标签。一枚就比整行还宽的，压到一行宽，名字在末尾截断。
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    /// 行与行之间；不写就和左右一样。
    var lineSpacing: CGFloat? = nil

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(width: bounds.width, subviews: subviews)
        for row in rows {
            var x = bounds.minX
            for index in row.indices {
                let size = Self.size(of: subviews[index], in: bounds.width)
                // 放得下的按它自己的大小摆：拿量出来的宽度再去提议，差一点点舍入字就被截断。
                let fits = subviews[index].sizeThatFits(.unspecified).width <= bounds.width
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: fits ? .unspecified : ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private static func size(of view: LayoutSubview, in width: CGFloat) -> CGSize {
        let size = view.sizeThatFits(.unspecified)
        return size.width > width ? view.sizeThatFits(ProposedViewSize(width: width, height: nil)) : size
    }

    private struct Row { var indices: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, view) in subviews.enumerated() {
            let size = Self.size(of: view, in: width)
            if rows[rows.count - 1].width + size.width > width, !rows[rows.count - 1].indices.isEmpty {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + (lineSpacing ?? spacing)))
            }
            rows[rows.count - 1].indices.append(i)
            rows[rows.count - 1].width += size.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}
