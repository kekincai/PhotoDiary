import SwiftUI

/// 隐藏的说明：上面是已隐藏的，下面是照片库里常见的短说明。每行左边是会受影响的照片张数，右边是原样的说明文字；
/// 已隐藏的行尾一个乂取消隐藏，常见的整行一个“隐藏”，点完立即可以反过来再点。
struct HiddenCaptionsView: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var captions = CaptionFilter.patterns

    var body: some View {
        let counts = store.hiddenCaptionCounts()
        let suggestions = store.frequentShortCaptions()
        // 分两栏时左边是已隐藏的，右边是可以隐藏的：点右边一行，它到左边去。没有常见的短说明就不分栏。
        SettingsSpread(splits: !suggestions.isEmpty) { _ in
            SettingsCard(title: Text("已隐藏"),
                         footer: Text("整条说明匹配时，这些照片不列入日记。忽略首尾空白和大小写，不修改照片说明。")) {
                if captions.isEmpty {
                    Text("没有隐藏的说明")
                        .font(.footnote)
                        .foregroundStyle(Color.meta)
                        .padding(.horizontal, SettingsMetrics.inset)
                        .frame(maxWidth: .infinity, minHeight: SettingsMetrics.rowHeight, alignment: .leading)
                }
                ForEach(captions, id: \.self) { caption in
                    hiddenRow(caption, count: counts[CaptionFilter.normalized(caption)] ?? 0)
                }
                AddCaptionRow(existing: captions, add: hide)
            }
        } trailing: { _ in
            if !suggestions.isEmpty {
                SettingsCard(title: Text("常见的短说明")) {
                    ForEach(suggestions, id: \.caption) { item in
                        Button { hide(item.caption) } label: {
                            row(item.caption, count: item.count) {
                                Text("隐藏").foregroundStyle(.tint)
                            }
                        }
                        .buttonStyle(.formRow)
                        .accessibilityLabel(Text("隐藏“\(item.caption)”，\(item.count) 张照片"))
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("隐藏的说明")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: captions)
    }

    /// 已隐藏的一行：行尾常驻一个乂，点了取消隐藏。
    private func hiddenRow(_ caption: String, count: Int) -> some View {
        row(caption, count: count) {
            Button { show(caption) } label: {
                Image("glyph.xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.inkSecondary)
                    .frame(width: 44, height: 36)
                    .contentShape(.rect)
            }
            .buttonStyle(.press)
            // 点按区伸到格子右边，乂对齐别的行尾符号。
            .padding(.trailing, -14)
            .accessibilityLabel(Text("取消隐藏“\(caption)”"))
        }
    }

    private func row(_ caption: String, count: Int, @ViewBuilder trailing: () -> some View) -> some View {
        FormCells {
            if count > 0 { Text("\(count) 张").monospacedDigit() }
        } value: {
            Text(verbatim: caption).lineLimit(2)
        } trailing: {
            trailing()
        }
    }

    private func hide(_ caption: String) {
        let text = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              !captions.contains(where: { CaptionFilter.normalized($0) == CaptionFilter.normalized(text) }) else { return }
        withAnimation(reduceMotion ? nil : .snappy) { captions.append(text) }
        save()
    }

    private func show(_ caption: String) {
        withAnimation(reduceMotion ? nil : .snappy) { captions.removeAll { $0 == caption } }
        save()
    }

    private func save() {
        CaptionFilter.patterns = captions
        store.captionFilterChanged()
    }
}

/// 添加一条隐藏规则：点“添加…”，这一行变成输入框。输入的字放在这里：放在页面上的话每敲一个字，整页（常见短说明要遍历全部说明）都要重算。
/// 空的、和已有规则重复的（忽略大小写和首尾空白）不能提交。
private struct AddCaptionRow: View {
    let existing: [String]
    let add: (String) -> Void
    @State private var open = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var canAdd: Bool {
        let key = CaptionFilter.normalized(draft)
        return !key.isEmpty && !existing.contains { CaptionFilter.normalized($0) == key }
    }

    var body: some View {
        if open {
            FormCells { Text("添加…") } value: {
                HStack(spacing: Metrics.Spacing.xs) {
                    TextField(text: $draft, prompt: Text("说明文字，例如 0").foregroundStyle(Color.meta)) { Text("说明文字，例如 0") }
                        .tint(Color.ink)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(submit)
                        .accessibilityIdentifier("caption-draft")
                    if !draft.isEmpty {
                        PaperClearButton { draft = "" }
                            .padding(.vertical, -4)
                    }
                }
            } trailing: {
                Button(action: submit) {
                    Text("隐藏")
                        .foregroundStyle(canAdd ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.meta))
                        .frame(minHeight: 36)
                        .contentShape(.rect)
                }
                .buttonStyle(.press)
                .disabled(!canAdd)
            }
            .onAppear { focused = true }
            // 没写字就走开：变回“添加…”。
            .onChange(of: focused) { if !focused, draft.isEmpty { open = false } }
        } else {
            Button { open = true } label: {
                SettingsRow(title: Text("添加…"), symbol: "glyph.plus")
            }
            .buttonStyle(.formRow)
        }
    }

    private func submit() {
        guard canAdd else { return }
        add(draft)
        draft = ""
        focused = false
        open = false
    }
}
