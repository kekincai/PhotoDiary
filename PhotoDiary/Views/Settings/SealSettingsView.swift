import SealKit
import SwiftUI
import UIKit

/// 设置 → 印章：换印面（石头上刻的东西）。印泥、盖法、位置都不变，见 docs/seal-design.md“印章可以换”。
/// 最上面一张纸上是当前的印，点它再盖一次；下面一排预设和“自己的字”。改了立刻存、立刻生效，没有“保存”。
struct SealSettingsView: View {
    @Environment(\.sealFace) private var face
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.brand) private var brand

    /// 选了“自己的字”：下面出现输入框和白文/朱文、方/圆。
    @State private var custom = false
    @State private var draft = ""
    @State private var cut: SealFace.Cut = .white
    @State private var shape: SealFace.Shape = .square
    /// 正在打印文（键盘弹着）：换成紧凑版式，印、输入框、两个分段选择都在键盘上方。
    @State private var editing = false
    /// 键盘上方还剩多高（这一页可见的高度）。
    @State private var visibleHeight: CGFloat = 0
    /// “自己的字”那一格的印已经画好了（印面和配色）：画好之前保持虚线框，不空着。
    @State private var tileReady: TileKey?
    /// 最上面那枚：每盖一次换一个种子。
    @State private var seed: UInt32 = SealInk.Style().seed
    @State private var lifted = false
    @State private var landed = 0

    private static let bigSide: CGFloat = 120
    private static let presetSide: CGFloat = 56

    private var tone: SealInk.Tone { colorScheme == .dark ? .dark : .light }
    private var layout: SealSettings.EditingLayout {
        editing ? SealSettings.editingLayout(visibleHeight: visibleHeight) : .regular
    }
    /// 当前的印面是“自己的字”刻的（不是预设）。
    private var faceIsCustom: Bool { SealSettings.presetIndex(of: face) == nil }

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                Section {
                    bigSeal
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, layout.paperPadding)
                }
                .id(Anchor.paper)
                .listRowBackground((colorScheme == .dark ? MarkPalette.dark : .light).background)

                if layout.showsPresets {
                    Section {
                        presets
                            .listRowInsets(EdgeInsets())
                    }
                    .listRowBackground(Color.paperCard)
                }

                if custom {
                    customSection
                }
            }
            .listSectionSpacing(editing ? .compact : .default)
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { visibleHeight = $0 }
            // 键盘弹出：版式收紧后把最上面那张纸滚到顶，下面紧跟输入框和两个分段选择。收起键盘恢复原版式。
            .onChange(of: editing) {
                guard editing else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    withAnimation(.snappy) { proxy.scrollTo(Anchor.paper, anchor: .top) }
                }
            }
        }
        .animation(.snappy, value: editing)
        .navigationTitle("印章")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .medium), trigger: landed)
        .sensoryFeedback(.selection, trigger: face)
        .onAppear {
            custom = faceIsCustom
            draft = faceIsCustom ? face.text ?? "" : ""
            cut = face.cut
            shape = face.shape
        }
        // 边打边刻：停下 300 ms 再换印。没有字时不换（选了预设再点“自己的字”，印先不动）。
        .task(id: draft) {
            guard custom else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            carve()
        }
        // “自己的字”那一格：先在后台画好，再从虚线框换成印。
        .task(id: TileKey(face: face, tone: tone)) {
            guard faceIsCustom else { return }
            let key = TileKey(face: face, tone: tone)
            await SealMark.prepare(width: Self.presetSide, scale: displayScale, style: SealInk.Style(tone: tone, face: face))
            guard !Task.isCancelled else { return }
            tileReady = key
        }
    }

    private enum Anchor: Hashable { case paper }

    private struct TileKey: Hashable {
        let face: SealFace
        let tone: SealInk.Tone
    }

    // MARK: 当前的印

    /// 点它再盖一次：换个种子，先在后台画好，再从 1.25 倍、透明落到 1 倍（同详情页落印），落定中等触感。
    /// 打字时印缩小：按 120 pt 画好的图直接缩放，不重画，不会空一下。
    private var bigSeal: some View {
        let shrink = layout.sealSide / Self.bigSide
        return Button(action: restamp) {
            SealMark(width: Self.bigSide, style: SealInk.Style(seed: seed, tone: tone))
                .scaleEffect(lifted && !reduceMotion ? 1.25 : 1)
                .opacity(lifted ? 0 : 1)
                .frame(width: Self.bigSide * 1.2, height: Self.bigSide * 1.2)
                .scaleEffect(shrink)
                .frame(width: layout.sealSide * 1.2, height: layout.sealSide * 1.2)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("当前的印，轻点再盖一次"))
        .accessibilityValue(Text(SealSettings.spoken(face)))
        .accessibilityIdentifier("seal-current")
    }

    private func restamp() {
        let next = UInt32.random(in: 1...UInt32.max)
        let style = SealInk.Style(seed: next, tone: tone)
        let scale = displayScale, current = face
        Task {
            await SealMark.prepare(width: Self.bigSide, scale: scale, style: style, face: current)
            lifted = true
            seed = next
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeIn(duration: 0.16)) {
                lifted = false
            } completion: {
                landed += 1
            }
        }
    }

    // MARK: 预设

    /// 一排预设（56 pt 的印蜕），最后一格是“自己的字”。选中的那格下面一个主题色小圆点。
    /// 一行放得下就排开（间距 10–20 pt，左右留白相等），放不下（小屏、以后预设多了）才横向滚动。
    private var presets: some View {
        ViewThatFits(in: .horizontal) {
            presetRow(flexible: true)
            ScrollView(.horizontal, showsIndicators: false) {
                presetRow(flexible: false)
            }
        }
    }

    private func presetRow(flexible: Bool) -> some View {
        HStack(alignment: .top, spacing: flexible ? 0 : 14) {
            ForEach(Array(SealFace.presets.enumerated()), id: \.offset) { index, preset in
                cell(selected: !custom && preset == face, label: index == 0 ? Text("原印") : Text(SealSettings.spoken(preset))) {
                    custom = false
                    apply(preset)
                } content: {
                    SealMark(width: Self.presetSide, style: SealInk.Style(tone: tone, face: preset))
                        // 原印要显式是原印：环境里可能是别的印面。
                        .environment(\.sealFace, preset)
                }
                .accessibilityIdentifier("seal-preset-\(index)")
                if flexible {
                    Spacer(minLength: 10).frame(maxWidth: 20)
                }
            }
            cell(selected: custom, label: Text("自己的字")) {
                custom = true
                draft = faceIsCustom ? face.text ?? "" : ""
            } content: {
                customTile
            }
            .accessibilityIdentifier("seal-custom")
        }
        .padding(16)
        .frame(maxWidth: flexible ? .infinity : nil, alignment: .leading)
    }

    private func cell<Content: View>(selected: Bool, label: Text, action: @escaping () -> Void,
                                     @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                content()
                    .frame(width: Self.presetSide, height: Self.presetSide)
                Circle()
                    .fill(selected ? brand : .clear)
                    .frame(width: 6, height: 6)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// “自己的字”：已经刻了（而且画好了）就是那枚印；还没刻、或者还在画，是一个空的印框加“+”。
    @ViewBuilder private var customTile: some View {
        if faceIsCustom, tileReady == TileKey(face: face, tone: tone) {
            SealMark(width: Self.presetSide, style: SealInk.Style(tone: tone, face: face))
        } else {
            RoundedRectangle(cornerRadius: Self.presetSide * SealFace.corner, style: .continuous)
                .strokeBorder(Color.meta, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .overlay {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.meta)
                }
        }
    }

    // MARK: 自己的字

    private var customSection: some View {
        let roundAllowed = SealSettings.roundAllowed(for: draft)
        return Section {
            SealTextField(text: $draft, editing: $editing, placeholder: String(localized: "印文", bundle: .app, locale: .app))
                .frame(minHeight: 44)
            picker(selection: $cut) {
                Text("白文").tag(SealFace.Cut.white)
                Text("朱文").tag(SealFace.Cut.red)
            }
            // 字数超过 2 时只能是方印：显示“方”，整组不可选；删回 2 个字，原来选的圆印回来。
            picker(selection: roundAllowed ? $shape : .constant(.square)) {
                Text("方").tag(SealFace.Shape.square)
                Text("圆").tag(SealFace.Shape.round)
            }
            .disabled(!roundAllowed)
        }
        .listRowBackground(Color.paperCard)
        .onChange(of: cut) { carve() }
        .onChange(of: shape) { carve() }
    }

    /// 两段选择；辅助功能大字号放不下，换成菜单。
    @ViewBuilder
    private func picker<Value: Hashable, Options: View>(selection: Binding<Value>, @ViewBuilder options: () -> Options) -> some View {
        if typeSize.isAccessibilitySize {
            Picker(selection: selection, content: options) { EmptyView() }
                .pickerStyle(.menu)
                .labelsHidden()
        } else {
            Picker(selection: selection, content: options) { EmptyView() }
                .pickerStyle(.segmented)
                .labelsHidden()
        }
    }

    /// 按输入框和两个分段选择刻印；还没有字就不动。
    private func carve() {
        if let new = SealSettings.carved(draft, cut: cut, shape: shape) { apply(new) }
    }

    private func apply(_ new: SealFace) {
        guard new != face else { return }
        SealPreference.current = new
    }
}

/// 印文输入框：最多 4 个字。用 UITextField 是为了等输入法选完字再截：拼音还在组字时不能动它。
private struct SealTextField: UIViewRepresentable {
    @Binding var text: String
    @Binding var editing: Bool
    let placeholder: String

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.placeholder = placeholder
        field.text = text
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.returnKeyType = .done
        field.clearButtonMode = .whileEditing
        field.accessibilityIdentifier = "seal-text"
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if field.markedTextRange == nil, field.text != text { field.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SealTextField
        init(parent: SealTextField) { self.parent = parent }

        @objc func changed(_ field: UITextField) {
            // 输入法还在组字：先不截，也不刻。
            guard field.markedTextRange == nil else { return }
            let limited = SealSettings.limited(field.text ?? "")
            if field.text != limited { field.text = limited }
            parent.text = limited
        }

        func textFieldDidBeginEditing(_ field: UITextField) { parent.editing = true }
        func textFieldDidEndEditing(_ field: UITextField) { parent.editing = false }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return true
        }
    }
}
