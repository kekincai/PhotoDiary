import SwiftUI

/// 便笺上的一个动作。
struct NoteAction: Identifiable {
    enum Kind {
        /// 不做这件事、留在原处：Esc、下滑、点便笺外面、旁白的“返回”手势都等于它。墨色粗体。
        case stay
        /// 墨色，一般粗细。
        case plain
        /// 默认要做的那件事（回车等于它）：主题色的票根、白的粗体，留下的那个让成一般粗细。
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
    /// 自绘的便笺弹层，代替系统的 `alert`、`confirmationDialog`：邮局的一张通知单，标题在表头带里，每个动作是一截票根。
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

/// 便笺自己：背后压一层 0.25 的黑，通知单居中偏下。从上面落下来挂住，点了哪截票根就先撕哪截。
struct NoteDialog: View {
    let title: Text
    var message: Text?
    var field: NoteField?
    let actions: [NoteAction]
    /// 便笺收好以后才调用一次。
    let onChoose: (NoteAction?) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var shown = false
    /// 挂上、收走各走到几成。
    @State private var hung: Double = 0
    @State private var left: Double = 0
    /// 正在撕的那截。
    @State private var torn: UUID?
    @State private var leaving = false
    @State private var drag: CGFloat = 0
    @FocusState private var typing: Bool

    private var stay: NoteAction? { actions.first { $0.kind == .stay } }

    var body: some View {
        // `Font.diary` 按当时的字号算好：读一下，便笺开着时改了字号也跟着变。
        _ = typeSize
        let slip = NoteSlipCard(title: title, message: message, actions: actions, hasField: field != nil, torn: torn, progress: left, still: reduceMotion) {
            if let field { input(field) }
        } onChoose: { leave($0) }
        return ZStack {
            Color.black.opacity(shown ? 0.25 : 0)
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture { leave(stay) }
                .accessibilityHidden(true)
            GeometryReader { geo in
                ViewThatFits(in: .vertical) {
                    slip
                    ScrollView { slip }.scrollBounceBehavior(.basedOnSize)
                }
                // 按屏幕坐标量：卡片跟着手指走，按自己的坐标量会把位移抵消掉。
                .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .onChanged { drag = $0.translation.height }
                    .onEnded { value in
                        if value.translation.height > 60 || value.predictedEndTranslation.height > 160 { leave(stay) }
                        else { withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .drawer) { drag = 0 } }
                    })
                .frame(maxWidth: NoteSlip.maxWidth)
                .padding(.horizontal, 28)
                .modifier(NoteMove(progress: hung, anchorY: NoteSlip.holeY) { [reduceMotion] in NoteMotion.hang($0, still: reduceMotion) })
                .modifier(NoteMove(progress: left) { [reduceMotion, drag] in NoteMotion.leave($0, still: reduceMotion, down: drag > 0) })
                // 居中偏下：上面的空白是下面的两倍。
                .frame(maxHeight: geo.size.height, alignment: .center)
                .position(x: (geo.size.width / 2).rounded(), y: (geo.size.height * (field == nil ? 0.6 : 0.5)).rounded())
            }
            .offset(y: reduceMotion ? 0 : max(0, drag))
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
            withAnimation(.easeOut(duration: 0.2)) { shown = true }
            // 落下、摆动的快慢都在 `NoteMotion.hang` 里，这里匀速走。
            withAnimation(.linear(duration: NoteMotion.hangTime)) { hung = 1 }
            if field != nil { typing = true }
        }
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
    }

    /// 收起便笺，再把选了什么交出去。连点两下只算第一下。
    private func leave(_ action: NoteAction?) {
        guard !leaving else { return }
        leaving = true
        typing = false
        // 往下拖着松手的，整张一起走，不撕。
        torn = drag > 0 ? nil : action?.id
        withAnimation(.linear(duration: NoteMotion.leaveTime)) {
            left = 1
            shown = false
        } completion: { onChoose(action) }
    }
}

/// 通知单这张纸：表头带、正文、撕线、票根。不管出入场，样张和测试直接画它。
struct NoteSlipCard<Field: View>: View {
    let title: Text
    var message: Text?
    let actions: [NoteAction]
    var hasField = false
    /// 正在撕的那截，和收走走到几成。
    var torn: UUID? = nil
    var progress: Double = 0
    var still = false
    @ViewBuilder let field: Field
    let onChoose: (NoteAction) -> Void
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var scale

    /// 粗体给默认的那个；没写明的话就是留下。
    private var strong: NoteAction.Kind { actions.contains { $0.kind == .primary } ? .primary : .stay }

    var body: some View {
        // 一两个动作放得下就并排，三个以上、大字号、长的名字就一行一个。
        if actions.count > 2 {
            slip(stacked: true)
        } else {
            ViewThatFits(in: .horizontal) {
                slip(stacked: false)
                slip(stacked: true)
            }
        }
    }

    private func slip(stacked: Bool) -> some View {
        VStack(spacing: 0) {
            WholeHeight { top }
                .backgroundPreferenceValue(BandKey.self) { band in
                    GeometryReader { geo in
                        TicketPaper(drawing: NoteSlip.body(size: geo.size, band: band.map { geo[$0].maxY } ?? 0,
                                                           crossings: stacked ? [] : (1..<max(actions.count, 1)).map { geo.size.width * CGFloat($0) / CGFloat(actions.count) },
                                                           brand: brand, dark: scheme == .dark, high: contrast == .increased, scale: scale))
                    }
                }
            let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(EqualColumns())
            layout {
                ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                    stub(action, tears: tears(index, stacked: stacked), stacked: stacked)
                        .modifier(NoteMove(progress: torn == action.id ? progress : 0) { [still, count = actions.count] in
                            NoteMotion.tear($0, still: still, stacked: stacked, leading: !stacked && index == 0 && count > 1)
                        })
                        .zIndex(torn == action.id ? 1 : 0)
                }
            }
        }
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                .font(.diary(19, bold: true, relativeTo: .headline))
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, NoteSlip.inset)
                .padding(.top, NoteSlip.titleTop)
                .padding(.bottom, 12)
                .anchorPreference(key: BandKey.self, value: .bounds) { $0 }
            if message != nil || hasField {
                VStack(alignment: .leading, spacing: 14) {
                    if let message {
                        message
                            .font(.subheadline)
                            .lineSpacing(NoteSlip.lineSpacing)
                            .foregroundStyle(Color.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .backgroundPreferenceValue(Text.LayoutKey.self) { RuledLines(layouts: $0) }
                    }
                    field
                }
                .padding(.horizontal, NoteSlip.inset)
                .padding(.top, 16)
                .padding(.bottom, 20)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tears(_ index: Int, stacked: Bool) -> Edge.Set {
        var out: Edge.Set = .top
        if index > 0, !stacked { out.insert(.leading) }
        if index < actions.count - 1 { out.insert(stacked ? .bottom : .trailing) }
        return out
    }

    private func stub(_ action: NoteAction, tears: Edge.Set, stacked: Bool) -> some View {
        Button(role: action.kind == .destructive ? .destructive : nil) { onChoose(action) } label: {
            NoteStub(action: action, strong: action.kind == strong, tears: tears, stacked: stacked)
        }
        .buttonStyle(NoteStubStyle())
    }
}

/// 一截票根。
private struct NoteStub: View {
    let action: NoteAction
    let strong: Bool
    let tears: Edge.Set
    let stacked: Bool
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var scale
    @Environment(\.stubPressed) private var pressed

    var body: some View {
        let dark = scheme == .dark, high = contrast == .increased
        WholeHeight {
            Text(action.title)
                .font(.body.weight(strong ? .semibold : .regular))
                .foregroundStyle(NoteSlip.inks(action.kind, brand: brand, dark: dark, high: high).ink)
                // 并排时名字不缩、不截：放不下由外面换成一行一个。
                .lineLimit(stacked ? 2 : 1)
                .fixedSize(horizontal: !stacked, vertical: true)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .background {
            GeometryReader { geo in
                TicketPaper(drawing: NoteSlip.stub(action.kind, size: geo.size, tears: tears, pressed: pressed, brand: brand, dark: dark, high: high, scale: scale))
            }
        }
        .contentShape(.rect)
    }
}

extension EnvironmentValues {
    @Entry fileprivate var stubPressed = false
}

/// 按住时那截票根下沉一点，颜色深一档。
private struct NoteStubStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.stubPressed, configuration.isPressed)
            .offset(y: configuration.isPressed ? 1 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// 几截票根一样宽、一样高；名字最长的那截放不下就说自己要更宽，由外面换排法。
private struct EqualColumns: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = (subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0) * CGFloat(subviews.count)
        let width = max(ideal, proposal.width.map { $0.isFinite ? $0 : ideal } ?? ideal)
        let column = ProposedViewSize(width: width / CGFloat(max(subviews.count, 1)), height: nil)
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(column).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = bounds.width / CGFloat(max(subviews.count, 1))
        for (i, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + width * CGFloat(i), y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
        }
    }
}

/// 表头带到哪：画纸的那层要知道。
private struct BandKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// 正文底下的填写线：每一行字下面一道，间距跟着字的行高走。
private struct RuledLines: View {
    let layouts: Text.LayoutKey.Value
    @Environment(\.displayScale) private var scale
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { geo in
            let bottoms = layouts.flatMap { item in item.layout.map { geo[item.origin].y + $0.typographicBounds.rect.maxY } }
            // 画到最后一道线的下面，超出文字的那几点也要在画布里。
            Canvas { context, size in
                for y in NoteSlip.rules(bottoms, scale: scale) {
                    context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1 / scale)), with: .color(.ink.opacity(contrast == .increased ? 0.45 : 0.18)))
                }
            }
            .frame(height: geo.size.height + NoteSlip.lineSpacing)
        }
        .accessibilityHidden(true)
    }
}
