import SwiftUI

/// 隐藏的说明：上面是已隐藏的，下面是照片库里常见的短说明。每行左边是原样的说明文字，右边是会受影响的照片张数和要做的事
///（“取消隐藏”或“隐藏”），整行一个按钮，点完立即可以反过来再点。
struct HiddenCaptionsView: View {
    @Environment(DiaryStore.self) private var store
    @State private var captions = CaptionFilter.patterns
    @State private var adding = false

    var body: some View {
        let counts = store.hiddenCaptionCounts()
        let suggestions = store.frequentShortCaptions()
        Form {
            Section {
                if captions.isEmpty {
                    Text("没有隐藏的说明")
                        .font(.footnote)
                        .foregroundStyle(Color.meta)
                }
                ForEach(captions, id: \.self) { caption in
                    row(caption, count: counts[CaptionFilter.normalized(caption)] ?? 0, hidden: true)
                        // 自己写左滑按钮：系统 onDelete 的“删除”跟系统语言，App 内切换语言时不会变。
                        .swipeActions {
                            Button("取消隐藏", glyph: "eye") { show(caption) }
                        }
                }
                Button {
                    adding = true
                } label: {
                    HStack {
                        Text("添加…").foregroundStyle(Color.ink)
                        Spacer()
                        Image("glyph.plus")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.meta)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } header: {
                Text("已隐藏")
            } footer: {
                Text("整条说明匹配时，这些照片不列入日记。忽略首尾空白和大小写，不修改照片说明。")
            }
            .listRowBackground(Color.paperCard)
            if !suggestions.isEmpty {
                Section("常见的短说明") {
                    ForEach(suggestions, id: \.caption) { item in
                        row(item.caption, count: item.count, hidden: false)
                    }
                }
                .listRowBackground(Color.paperCard)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas)
        .navigationTitle("隐藏的说明")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: captions)
        .modifier(AddCaptionAlert(isPresented: $adding, existing: captions, add: hide))
    }

    private func row(_ caption: String, count: Int, hidden: Bool) -> some View {
        Button {
            if hidden { show(caption) } else { hide(caption) }
        } label: {
            HStack(spacing: Metrics.Spacing.m) {
                Text(verbatim: caption)
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                Spacer(minLength: 12)
                if count > 0 {
                    Text("\(count) 张")
                        .monospacedDigit()
                        .foregroundStyle(Color.inkSecondary)
                }
                Text(hidden ? "取消隐藏" : "隐藏")
                    .foregroundStyle(.tint)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hidden ? Text("取消隐藏“\(caption)”") : Text("隐藏“\(caption)”，\(count) 张照片"))
    }

    private func hide(_ caption: String) {
        let text = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              !captions.contains(where: { CaptionFilter.normalized($0) == CaptionFilter.normalized(text) }) else { return }
        withAnimation(.snappy) { captions.append(text) }
        save()
    }

    private func show(_ caption: String) {
        withAnimation(.snappy) { captions.removeAll { $0 == caption } }
        save()
    }

    private func save() {
        CaptionFilter.patterns = captions
        store.captionFilterChanged()
    }
}

/// 添加一条隐藏规则的弹窗。输入的字放在这里：放在页面上的话每敲一个字，整页（常见短说明要遍历全部说明）都要重算。
/// 空的、和已有规则重复的（忽略大小写和首尾空白）不能提交。
private struct AddCaptionAlert: ViewModifier {
    @Binding var isPresented: Bool
    let existing: [String]
    let add: (String) -> Void
    @State private var draft = ""

    private var canAdd: Bool {
        let key = CaptionFilter.normalized(draft)
        return !key.isEmpty && !existing.contains { CaptionFilter.normalized($0) == key }
    }

    func body(content: Content) -> some View {
        content.alert("隐藏这段说明", isPresented: $isPresented) {
            TextField("说明文字，例如 0", text: $draft)
            Button("取消", role: .cancel) { draft = "" }
            Button("隐藏") { add(draft); draft = "" }
                .disabled(!canAdd)
        }
    }
}
