import SwiftUI

/// 便笺上的一个动作。
struct NoteAction: Identifiable {
    enum Kind {
        /// 不做这件事、留在原处：Esc、下滑、点便笺外面、旁白的“返回”手势都等于它。墨色粗体。
        case stay
        /// 墨色，一般粗细。
        case plain
        /// 默认要做的那件事（回车等于它）：墨色粗体，留下的那个让成一般粗细。
        case primary
        /// 不能撤销：系统的红，不用朱红（朱红是“写了”）。
        case destructive
    }

    let id = UUID()
    let title: LocalizedStringKey
    let kind: Kind
    let perform: () -> Void

    static func stay(_ title: LocalizedStringKey, perform: @escaping () -> Void = {}) -> Self { Self(title: title, kind: .stay, perform: perform) }
    static func plain(_ title: LocalizedStringKey, perform: @escaping () -> Void) -> Self { Self(title: title, kind: .plain, perform: perform) }
    static func primary(_ title: LocalizedStringKey, perform: @escaping () -> Void) -> Self { Self(title: title, kind: .primary, perform: perform) }
    static func destructive(_ title: LocalizedStringKey, perform: @escaping () -> Void) -> Self { Self(title: title, kind: .destructive, perform: perform) }
}

/// 便笺里的一行输入（改名用）。
struct NoteField {
    let prompt: LocalizedStringKey
    let text: Binding<String>
}

extension View {
    /// 自绘的便笺弹层，代替系统的 `alert`、`confirmationDialog`：一张小纸卡，一句墨色的标题，几个文字按钮。
    /// 点了按钮，等便笺收好才做那件事，接着要弹的、要关的不会和它撞上。
    func noteDialog(_ title: LocalizedStringKey, isPresented: Binding<Bool>, message: Text? = nil, field: NoteField? = nil,
                    actions: [NoteAction]) -> some View {
        noteDialog(Text(title), isPresented: isPresented, message: message, field: field, actions: actions)
    }

    /// 标题是现成的文字时用。
    func noteDialog(_ title: Text, isPresented: Binding<Bool>, message: Text? = nil, field: NoteField? = nil,
                    actions: [NoteAction]) -> some View {
        modifier(NotePresenter(isPresented: isPresented, title: title, message: message, field: field, actions: actions))
    }
}

/// 盖住整个窗口（连导航栏、表单外面），所以借系统的全屏层，底是透明的，出入场自己画。
private struct NotePresenter: ViewModifier {
    @Binding var isPresented: Bool
    let title: Text
    let message: Text?
    let field: NoteField?
    let actions: [NoteAction]
    @State private var covering = false
    @State private var chosen: NoteAction?

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented, initial: true) { _, wanted in
                if wanted { chosen = nil }
                cover(wanted)
            }
            .fullScreenCover(isPresented: $covering, onDismiss: {
                isPresented = false
                chosen?.perform()
                chosen = nil
            }) {
                NoteDialog(title: title, message: message, field: field, actions: actions) { action in
                    chosen = action
                    cover(false)
                }
                .presentationBackground(.clear)
            }
    }

    private func cover(_ on: Bool) {
        guard covering != on else { return }
        withTransaction(\.disablesAnimations, true) { covering = on }
    }
}

/// 便笺自己：背后压一层 0.25 的黑，纸卡居中偏下。
struct NoteDialog: View {
    let title: Text
    var message: Text?
    var field: NoteField?
    let actions: [NoteAction]
    /// 便笺收好以后才调用一次。
    let onChoose: (NoteAction?) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var shown = false
    @State private var leaving = false
    @State private var drag: CGFloat = 0
    @FocusState private var typing: Bool

    static let maxWidth: CGFloat = 320

    /// 粗体给默认的那个；没写明的话就是留下。
    private var strong: NoteAction.Kind { actions.contains { $0.kind == .primary } ? .primary : .stay }
    private var stay: NoteAction? { actions.first { $0.kind == .stay } }

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.25 : 0)
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture { leave(stay) }
                .accessibilityHidden(true)
            GeometryReader { geo in
                ViewThatFits(in: .vertical) {
                    card
                    ScrollView { card }.scrollBounceBehavior(.basedOnSize)
                }
                .frame(maxWidth: Self.maxWidth)
                .padding(.horizontal, 28)
                // 居中偏下：上面的空白是下面的两倍。
                .frame(maxHeight: geo.size.height, alignment: .center)
                .position(x: geo.size.width / 2, y: geo.size.height * (field == nil ? 0.6 : 0.5))
            }
            .offset(y: reduceMotion ? 0 : (shown ? max(0, drag) : 36))
            .opacity(shown ? 1 : 0)
        }
        // Esc 等于留下。
        .background {
            Button("") { leave(stay) }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("note-dialog")
        .accessibilityAction(.escape) { leave(stay) }
        .onAppear {
            withAnimation(motion) { shown = true }
            if field != nil { typing = true }
        }
    }

    private var motion: Animation { reduceMotion ? .easeOut(duration: 0.2) : .drawer }

    private var card: some View {
        // `Font.diary` 按当时的字号算好：读一下，便笺开着时改了字号也跟着变。
        _ = typeSize
        let shape = RoundedRectangle(cornerRadius: 4)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                title
                    .font(.diary(19, bold: true, relativeTo: .headline))
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                if let message {
                    message
                        .font(.subheadline)
                        .foregroundStyle(Color.inkSecondary)
                }
                if let field { input(field) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 22)
            Rectangle().fill(Color.hairline).frame(height: 0.5)
            // 一排放得下就并排，大字号、长的名字就一行一个。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                        if index > 0 { Rectangle().fill(Color.hairline).frame(width: 0.5) }
                        button(action)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                        if index > 0 { Rectangle().fill(Color.hairline).frame(height: 0.5) }
                        button(action)
                    }
                }
            }
        }
        .clipShape(shape)
        .background {
            shape.fill(Color.paperCard)
                .overlay { shape.strokeBorder(Color.rim, lineWidth: 0.5) }
                .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.18), radius: 14, y: 6)
        }
        // 按屏幕坐标量：卡片跟着手指走，按自己的坐标量会把位移抵消掉。
        .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { drag = $0.translation.height }
            .onEnded { value in
                if value.translation.height > 60 || value.predictedEndTranslation.height > 160 { leave(stay) }
                else { withAnimation(motion) { drag = 0 } }
            })
    }

    private func button(_ action: NoteAction) -> some View {
        Button(role: action.kind == .destructive ? .destructive : nil) { leave(action) } label: {
            Text(action.title)
                .font(.body.weight(action.kind == strong ? .semibold : .regular))
                .foregroundStyle(action.kind == .destructive ? Color.red : Color.ink)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 50)
                .contentShape(.rect)
        }
        .buttonStyle(.row)
    }

    private func input(_ field: NoteField) -> some View {
        HStack(spacing: 0) {
            TextField(text: field.text, prompt: Text(field.prompt).foregroundStyle(Color.meta)) { Text(field.prompt) }
                .font(.diary(17))
                .focused($typing)
                .submitLabel(.done)
                .onSubmit { leave(actions.first { $0.kind != .stay }) }
                .padding(.vertical, 10)
            if !field.text.wrappedValue.isEmpty {
                PaperClearButton { field.text.wrappedValue = "" }
            }
        }
        .padding(.leading, 12)
        .frame(minHeight: 44)
        .paperField(cornerRadius: 4)
        .padding(.top, 6)
    }

    /// 收起便笺，再把选了什么交出去。连点两下只算第一下。
    private func leave(_ action: NoteAction?) {
        guard !leaving else { return }
        leaving = true
        typing = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .snappy) { shown = false } completion: { onChoose(action) }
    }
}
