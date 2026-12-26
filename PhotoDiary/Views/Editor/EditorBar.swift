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
    /// 纸多宽、纸的中线比屏幕的中线偏右多少：这一条上的东西和纸对齐。
    var column: CGFloat = PhotoPaper.maxWidth
    var shift: CGFloat = 0
    let onHash: () -> Void
    let onTag: (String) -> Void
    let onDismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 刚点的那枚签：它是被取走的，弹一下再不见；别的只是淡掉。
    @State private var taken = Taken()

    /// 点的那一下签就被拿掉了，来不及刷新画面，所以记在外面、播动画时现查。
    private final class Taken { var tag: String? }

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
        .frame(maxWidth: column + PhotoPaper.margin * 2)
        .padding(.leading, shift * 2)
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
                    Button { take(tag) } label: {
                        // 签高 36，上下各让出 4 点，点按区够 44。
                        TagLabel(name: tag).padding(.vertical, 4)
                    }
                    .buttonStyle(.tag)
                    .accessibilityLabel(Spoken.tag(tag))
                    .accessibilityHint(typing ? Text("补全标签") : Text("加上这个标签"))
                    .transition(.asymmetric(insertion: reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)), removal: removal(tag)))
                }
                // 最后一枚取走时这一排不塌：塌了，正在弹起来的签会跟着往下掉。
                Color.clear.frame(width: 0, height: 44).accessibilityHidden(true)
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
        // 弹起来的签可以高出这一条，左右照旧裁在两个按钮之间。
        .scrollClipDisabled()
        .mask { Rectangle().padding(.vertical, -40) }
        .frame(maxWidth: .infinity)
        // 容器自己有名字、里面的每个标签照常能选到（直接给滚动视图加 label 会盖掉每个标签的名字）。
        .accessibilityElement(children: .contain)
        .accessibilityLabel(typing ? Text("用过的标签") : Text("建议的标签"))
    }

    private func take(_ tag: String) {
        taken.tag = tag
        onTag(tag)
        Task {
            try? await Task.sleep(for: .seconds(TagMotion.takeTime * 2))
            if taken.tag == tag { taken.tag = nil }
        }
    }

    private func removal(_ tag: String) -> AnyTransition {
        let pose = { [taken, reduceMotion] (t: Double) in TagMotion.take(t, still: reduceMotion || taken.tag != tag) }
        return .modifier(active: TagAction(progress: 1, pose: pose), identity: TagAction(progress: 0, pose: pose))
            .animation(.linear(duration: TagMotion.takeTime))
    }
}
