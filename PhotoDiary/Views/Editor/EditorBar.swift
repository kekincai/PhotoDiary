import SwiftUI

/// 键盘上方的一条纸签：插入标签、标签联想或建议、收起键盘、字数。纸底，上沿一条墨线，不用系统的玻璃。
struct EditorBar: View {
    let tags: [String]
    /// 正在输入 #…：标签是用过的，点了补全；否则是模型建议的，点了接到正文末尾，前面有一枚 Apple Intelligence 标记。
    let typing: Bool
    /// 键盘开着才有“收起键盘”。
    let editing: Bool
    /// 写到 30 字才有。
    let count: Int?
    let onHash: () -> Void
    let onTag: (String) -> Void
    let onDismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height: CGFloat = 48

    var body: some View {
        HStack(spacing: 4) {
            key("hashtag", "插入标签", String(localized: "插入标签", bundle: .app, locale: .app), action: onHash)
            slips
            if editing {
                key("keyboard.down", "收起键盘", String(localized: "收起键盘", bundle: .app, locale: .app), action: onDismiss)
            }
            if let count {
                Text(verbatim: "\(count)")
                    .font(.caption.monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                    .fixedSize()
                    .padding(.trailing, 10)
                    .accessibilityLabel(Text("\(count) 个字"))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 8)
        .frame(minHeight: Self.height)
        .frame(maxWidth: PhotoPaper.maxWidth + PhotoPaper.margin * 2)
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .background { Color.paperCard.ignoresSafeArea(edges: [.bottom, .horizontal]) }
        .overlay(alignment: .top) {
            Rectangle().fill(Color.ink.opacity(0.3)).frame(height: 0.5).ignoresSafeArea(edges: .horizontal)
        }
        .animation(.snappy, value: tags)
        .animation(.snappy, value: count == nil)
    }

    private func key(_ glyph: String, _ label: LocalizedStringKey, _ large: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image("glyph.\(glyph)")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.ink)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
        .largeContent(large, image: "glyph.\(glyph)")
    }

    private var slips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if !typing, !tags.isEmpty {
                    IntelligenceMark()
                        .padding(.leading, 2)
                }
                ForEach(tags, id: \.self) { tag in
                    Button { onTag(tag) } label: { TagSlip(tag: tag) }
                        .buttonStyle(.press)
                        .accessibilityLabel(Spoken.tag(tag))
                        .accessibilityHint(typing ? Text("补全标签") : Text("加上这个标签"))
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity)
        // 容器自己有名字、里面的每个标签照常能选到（直接给滚动视图加 label 会盖掉每个标签的名字）。
        .accessibilityElement(children: .contain)
        .accessibilityLabel(typing ? Text("用过的标签") : Text("建议的标签"))
    }
}

/// 一枚荷札：左端削去两角、打一个小孔的纸签，写着标签的名字。
struct TagSlip: View {
    let tag: String
    @Environment(\.brand) private var brand

    var body: some View {
        Text(verbatim: "#\(tag)#")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(brand)
            .lineLimit(1)
            .padding(.leading, 20)
            .padding(.trailing, 10)
            .frame(minHeight: 30)
            .background(Color.paperCard, in: SlipShape())
            .overlay { SlipShape().stroke(Color.ink.opacity(0.45), lineWidth: 0.6) }
            .padding(.vertical, 7)
            .contentShape(.rect)
    }
}

struct SlipShape: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let cut = min(8, rect.height * 0.26), hole: CGFloat = 2.2
        var slip = Path()
        slip.addLines([CGPoint(x: rect.minX + cut, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY),
                       CGPoint(x: rect.minX + cut, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY - cut), CGPoint(x: rect.minX, y: rect.minY + cut)])
        slip.closeSubpath()
        return slip.subtracting(Path(ellipseIn: CGRect(x: rect.minX + 11 - hole, y: rect.midY - hole, width: hole * 2, height: hole * 2)))
    }
}
