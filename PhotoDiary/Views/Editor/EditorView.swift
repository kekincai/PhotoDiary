import SwiftUI
import Photos

/// 写日记 / 追加感想 / 编辑说明：明信片的背面。
/// 一张纸卡，画着横格；右上角贴着这张照片做的邮票、压着邮戳，正文绕开它写。追加时以前写的几段印在前面，一排短齿孔之后接着写。
/// 点邮票收起键盘、把它揭起来看完整的照片，点回去接着写。
struct EditorView: View {
    let assetID: String
    let mode: DiaryStore.WriteMode
    /// saved = true 表示已写入照片说明。
    var onFinish: (_ saved: Bool) -> Void

    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Intelligence.self) private var intelligence
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.legibilityWeight) private var weight
    @State private var controller: EditorController
    /// 模型按正文建议的标签；点一下才写进正文。
    @State private var suggested: [String] = []
    @State private var original: String
    @State private var saving = false
    @State private var confirmDiscard = false
    @State private var confirmClear = false
    @State private var errorMessage: String?
    @State private var savedCount = 0
    /// 点“#”、点联想或建议的标签，配触感用。
    @State private var tagTaps = 0
    /// 保存了，或者用户明确放弃了。没走到这一步就被收起（zoom 手势）时，没保存的字留成草稿。
    @State private var finished = false
    /// 邮票揭起来看：完整的照片。开始输入就贴回去。
    @State private var expanded = false
    /// 问要不要放弃之前正在写：选“继续写”键盘接着升起来。
    @State private var wasWriting = false
    /// 这一页多大（顶栏以下、键盘上那条纸签以上）：够宽时照片和纸并排（EditorSpread）。
    @State private var room: CGSize = .zero

    init(assetID: String, mode: DiaryStore.WriteMode, existingCaption: String?, seed: String? = nil,
         onFinish: @escaping (Bool) -> Void) {
        self.assetID = assetID
        self.mode = mode
        self.onFinish = onFinish
        let initial = mode == .edit ? (existingCaption ?? "") : ""
        _controller = State(initialValue: EditorController(text: mode == .edit ? initial : (seed ?? "")))
        _original = State(initialValue: initial)
    }

    private var entry: DiaryEntry? { store.entry(assetID) }
    private var asset: PHAsset? { AssetImages.shared.asset(assetID) }
    /// 写的是照片还是视频。
    private var words: MediaWords { MediaWords(entry?.mediaKind ?? (asset?.mediaType == .video ? .video : .photo)) }
    private var photoDate: Date { entry?.displayDate ?? asset?.creationDate ?? .now }

    private var isDirty: Bool { controller.text != original }
    private var canSave: Bool {
        switch mode {
        case .new, .append: !controller.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .edit: isDirty
        }
    }

    private var isShared: Bool {
        entry?.isCloudShared ?? asset?.sourceType.contains(.typeCloudShared) ?? false
    }

    private var spread: EditorSpread? { EditorSpread(room: room, ratio: photoRatio) }
    private var photoRatio: CGFloat { asset.map { CGFloat($0.pixelWidth) / CGFloat(max($0.pixelHeight, 1)) } ?? 4 / 3 }

    var body: some View {
        page
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { old, new in
                // 键盘升降：照片跟着变大变小，两样东西一起挪到屏幕中间，不是跳过去。
                if old == .zero || reduceMotion { room = new } else { withAnimation(.smooth(duration: 0.3)) { room = new } }
            }
            .background { Color.canvas.ignoresSafeArea() }
            .containerBackground(Color.canvas, for: .navigation)
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
            .navigationBarBackButtonHidden()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .interactiveDismissDisabled(isDirty)
            .noteDialog("放弃这次修改？", isPresented: $confirmDiscard, actions: [
                .destructive("放弃") { close(saved: false) },
                .stay("继续写") { if wasWriting { controller.focus() } },
            ])
            .noteDialog(Text(verbatim: words.clearQuestion), isPresented: $confirmClear,
                        message: Text("日记写在说明里，清除后在照片 App 里也看不到了。"), actions: [
                .destructive("清除说明") { save() },
                .stay("取消") { if wasWriting { controller.focus() } },
            ])
            .noteDialog("没有保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
                        message: Text(errorMessage ?? ""), actions: [.stay("好")])
            .sensoryFeedback(.success, trigger: savedCount)
            .sensoryFeedback(.error, trigger: errorMessage) { _, new in new != nil }
            .sensoryFeedback(.selection, trigger: tagTaps)
            // 有没保存的字时，从外面来的链接（小组件、快捷指令）先不顶掉编辑器。
            .onChange(of: isDirty, initial: true) { router.editorIsDirty = isDirty }
            .onAppear {
                if !isDirty, let draft = router.takeDraft(for: assetID, mode: mode) { controller.restore(draft) }
            }
            // 编辑整条说明时以照片库里现在的为准：索引里的可能是旧的（别处刚改过），整条写回会盖掉那边的修改。
            .task {
                guard mode == .edit, let current = await store.currentCaption(for: assetID),
                      current != original, !isDirty else { return }
                original = current
                controller.restore(current)
            }
            .onDisappear {
                if !finished, isDirty { router.saveDraft(controller.text, for: assetID, mode: mode) }
                router.editorIsDirty = false
            }
            // 点回正文开始输入：邮票贴回角上，给键盘上方留出写字的地方。
            .onChange(of: controller.isEditing) { _, editing in
                if editing, expanded { withAnimation(reduceMotion ? nil : .snappy) { expanded = false } }
            }
            // 停笔不到一秒就按正文建议标签；追加时连同以前写的一起看。
            .task(id: controller.text) {
                let text = controller.text
                guard intelligence.isEnabled, text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 6 else {
                    if !suggested.isEmpty { suggested = [] }
                    return
                }
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled else { return }
                let input = mode == .append ? [entry?.caption ?? "", text].joined(separator: "\n") : text
                let tags = await intelligence.engine.suggestTags(for: input, existing: store.allTags)
                guard !Task.isCancelled, text == controller.text else { return }
                suggested = tags
            }
    }

    private func close(saved: Bool) {
        finished = true
        controller.dismissKeyboard()
        onFinish(saved)
    }

    // MARK: 纸面

    /// 共享提示、一张卡。卡一直是同一张，揭起、贴回邮票都不重建正文框。
    /// 横着的 iPad 上（EditorSpread）照片整张摆在纸的左边，纸上不再贴邮票。
    private var page: some View {
        let spread = spread
        return HStack(alignment: .top, spacing: EditorSpread.gap) {
            if let spread { reference.frame(width: spread.photo) }
            VStack(alignment: .leading, spacing: 10) {
                if isShared { sharedWarning.padding(.horizontal, 4) }
                GeometryReader { geo in card(size: geo.size, stamped: spread == nil) }
                    .background { PhotoPaper() }
            }
            .frame(maxWidth: spread?.paper ?? PhotoPaper.maxWidth)
        }
        .padding(.horizontal, PhotoPaper.margin)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// 并排时左边那一栏：这张照片，完整的一枚，一直揭着；键盘升起来它跟着缩小。
    private var reference: some View {
        LiftedStamp(assetID: assetID, ratio: photoRatio, caption: photoCaption, alignment: .topTrailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: words.name))
            .accessibilityValue(Text(verbatim: photoCaption))
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("editor.reference.photo")
    }

    /// 卡上的东西：横格纸和正文在底下，以前写的字、邮票、邮戳跟着正文一起滚。
    private func card(size: CGSize, stamped: Bool) -> some View {
        // 字号、粗体文本一变，行高和绕排都要重算：读一下，变了就重画。
        _ = (typeSize, weight)
        let writing = size.width - RuledPage.side * 2
        let earlier = earlierText
        let expanded = expanded && stamped
        var page = stamped ? EditorStamp.page() : RuledPage()
        // 以前写的几段，加上隔开新旧的那一行齿孔。
        if let earlier { page.earlier = RuledText.rows(earlier, page: page, width: writing) + 1 }
        let ruled = page
        return ZStack(alignment: .topLeading) {
            DiaryTextView(controller: controller, page: ruled, hint: placeholder)
                .overlay(alignment: .topLeading) { printed(earlier, page: ruled, width: writing) }
                .opacity(expanded ? 0.08 : 1)
                .accessibilityHidden(expanded)
            if stamped {
                stamp
                    .frame(width: size.width, alignment: .topLeading)
                    .modifier(ScrollsWithText(scroll: controller.scroll))
            }
            if expanded { liftedStamp }
        }
        .clipShape(PhotoPaper.shape)
    }

    /// 印在横格上、不能改的字：追加时以前写的几段和一排短齿孔；还没写时的提示。
    private func printed(_ earlier: NSAttributedString?, page: RuledPage, width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if let earlier {
                RuledText(text: earlier, page: page)
                    .frame(width: width)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: earlier.string))
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityIdentifier("editor.earlier")
                PerforationLines(columns: 1, rows: 2)
                    .frame(width: 64, height: 4)
                    .offset(y: (CGFloat(page.earlier) - 0.5) * page.pitch)
            }
            if controller.text.isEmpty {
                RuledText(text: hintText, page: page, row: page.earlier)
                    .frame(width: width)
                    .offset(y: CGFloat(page.earlier) * page.pitch)
                    // 提示已经作为正文框的提示读出来了。
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, RuledPage.side)
        .padding(.top, RuledPage.top)
        .modifier(ScrollsWithText(scroll: controller.scroll))
        // 点在这些字上也是点正文。
        .allowsHitTesting(false)
    }

    /// 追加时以前写的每一段：一行小字日期，下面是正文，比新写的灰一档。
    private var earlierText: NSAttributedString? {
        guard mode == .append, let entry else { return nil }
        let segments = entry.displaySegments.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !segments.isEmpty else { return nil }
        let base = controller.baseAttributes, out = NSMutableAttributedString()
        let small = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .monospacedDigitSystemFont(ofSize: 13, weight: .regular))
        for segment in segments {
            let day = segment.date.map { DiaryDates.full($0) } ?? String(localized: "未注明日期", bundle: .app, locale: .app)
            let font = UIFont(descriptor: small.fontDescriptor.withDesign(.rounded) ?? small.fontDescriptor, size: small.pointSize)
            if out.length > 0 { out.append(NSAttributedString(string: "\n", attributes: base)) }
            out.append(NSAttributedString(string: day + "\n", attributes: base.merging([
                // 小字的基线比正文低一点，抬回同一条线上。
                .font: font, .foregroundColor: UIColor(Color.meta), .baselineOffset: font.descender - DiaryFonts.shared.uiFont(size: RuledPage.size).descender,
            ]) { $1 }))
            out.append(NSAttributedString(string: segment.text, attributes: base.merging([.foregroundColor: UIColor(Color.meta)]) { $1 }))
        }
        return out
    }

    private var hintText: NSAttributedString {
        NSAttributedString(string: placeholder, attributes: controller.baseAttributes.merging([.foregroundColor: UIColor.placeholderText]) { $1 })
    }

    // MARK: 邮票

    /// 右上角：这张照片做的邮票，左下角压着墨色的邮戳。点它揭起来看完整的照片。
    private var stamp: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: expand) {
                PhotoStamp(assetID: assetID, photo: CGSize(width: EditorStamp.size.width - 10, height: EditorStamp.size.height - 10))
                    .rotationEffect(EditorStamp.tilt)
                    .contentShape(.rect)
            }
            .buttonStyle(.press)
            .accessibilityLabel(Text(verbatim: words.name))
            .accessibilityValue(Text(verbatim: photoCaption))
            .accessibilityHint(Text("全屏查看"))
            .accessibilityIdentifier("editor.reference")
            .offset(x: EditorStamp.center.x + EditorStamp.size.width / 2, y: EditorStamp.center.y - EditorStamp.size.height / 2)
            Postmark(place: entry?.placeName ?? DiaryDates.year(photoDate), date: DiaryDates.postmark(photoDate), year: DiaryDates.year(photoDate))
                .foregroundStyle(Postmark.Ink.onPaper(.ink))
                .offset(x: EditorStamp.mark.x + Postmark.diameter / 2, y: EditorStamp.mark.y - Postmark.diameter / 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .topTrailing)
        .opacity(expanded ? 0 : 1)
        .accessibilityHidden(expanded)
    }

    /// 揭起来的邮票：完整的照片；点它贴回去，接着写。
    private var liftedStamp: some View {
        Button(action: collapse) {
            LiftedStamp(assetID: assetID, ratio: photoRatio, caption: photoCaption)
                .padding(18)
                .contentShape(.rect)
        }
        .buttonStyle(.press)
        .accessibilityLabel(Text(verbatim: words.name))
        .accessibilityValue(Text(verbatim: photoCaption))
        .accessibilityHint(Text("继续写"))
        .accessibilityIdentifier("editor.reference.photo")
        .transition(reduceMotion ? .opacity : .scale(scale: 0.25, anchor: .topTrailing).combined(with: .opacity))
    }

    private func expand() {
        controller.dismissKeyboard()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .drawer) { expanded = true }
    }

    private func collapse() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .snappy) { expanded = false }
        controller.focus()
    }

    /// 什么时候、在哪拍的。
    private var photoCaption: String {
        let when = asset?.creationDate.map(DiaryDates.dayAndTime) ?? DiaryDates.full(DayStamp(photoDate))
        return [when, entry?.placeName].compactMap { $0 }.joined(separator: " · ")
    }

    private var placeholder: String {
        mode == .append
            ? words.appendPrompt
            : String(localized: "写下当时的感受，用 #话题# 加标签", bundle: .app, locale: .app)
    }

    private var sharedWarning: some View {
        Label {
            Text(verbatim: words.sharedNote)
        } icon: {
            Image("glyph.people")
        }
        .font(.footnote)
        .foregroundStyle(Color.inkSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 顶栏：✕ / 日期 / ✓

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        PaperToolbarItem(placement: .cancellationAction) {
            Button("取消", glyph: "xmark") {
                if isDirty { ask($confirmDiscard) } else { close(saved: false) }
            }
        }
        ToolbarItem(placement: .principal) {
            EditorTitle(day: DayStamp(photoDate), heading: heading)
        }
        PaperToolbarItem(placement: .confirmationAction, primary: true) {
            Button {
                // 保存中不用 disabled：按钮会变灰，白色的转圈就看不见了。
                guard !saving else { return }
                if mode == .edit && controller.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ask($confirmClear)
                } else {
                    save()
                }
            } label: {
                if saving {
                    InkSpinner(.small, color: .white)
                } else {
                    GlyphIcon("完成", "checkmark", color: canSave ? .white : Color(.tertiaryLabel))
                }
            }
            .disabled(!canSave)
        }
    }

    private var heading: EditorHeading {
        // 新写的一存好就有日记了：表单收起的那一下还是“写日记”，不跳成“补写日记”。
        EditorHeading(mode: mode, hasEntry: entry != nil && !saving && !finished)
    }

    /// 先收起键盘再问：便笺出现时背后的纸不晃。
    private func ask(_ dialog: Binding<Bool>) {
        wasWriting = controller.isEditing
        controller.dismissKeyboard()
        dialog.wrappedValue = true
    }

    // MARK: 键盘上方的纸签

    private var bar: some View {
        // 正在输入 #… 时联想已有标签；没在输入时放模型建议的标签。
        let typing = controller.tagQuery != nil
        return EditorBar(tags: typing ? tagSuggestions : suggested, typing: typing, editing: controller.isEditing,
                         count: Self.shownCount(for: controller.text),
                         column: spread?.paper ?? PhotoPaper.maxWidth, shift: spread?.shift ?? 0) {
            controller.insertHash()
            tagTaps += 1
        } onTag: { tag in
            if typing { controller.complete(tag) } else { adoptSuggestion(tag) }
            tagTaps += 1
        } onDismiss: {
            controller.dismissKeyboard()
        }
    }

    /// 工具条最右的字数：写到 30 字才出现，短短一两句不催人数字数。
    static func shownCount(for text: String) -> Int? {
        let count = CaptionFormat.characterCount(in: text)
        return count >= 30 ? count : nil
    }

    /// 采纳建议：标签接到正文末尾（正文里马上高亮出来），胶囊淡出。
    private func adoptSuggestion(_ tag: String) {
        controller.appendTag(tag)
        suggested.removeAll { $0 == tag }
    }

    private var tagSuggestions: [String] {
        guard let q = controller.tagQuery else { return [] }
        let all = store.allTags
        if q.isEmpty { return Array(all.prefix(8)) }
        let prefix = all.filter { $0.hasPrefix(q) && $0 != q }
        let contains = all.filter { !$0.hasPrefix(q) && $0.localizedStandardContains(q) }
        return Array((prefix + contains).prefix(8))
    }

    // MARK: 保存

    private func save() {
        saving = true
        controller.dismissKeyboard()
        Task {
            defer { saving = false }
            do {
                try await store.save(text: controller.text, mode: mode, for: assetID)
                // 写进照片的那一下配触感，然后收回按钮；新的那段在详情页上洇出来。
                savedCount += 1
                AccessibilityNotification.Announcement(String(localized: "已写进说明", bundle: .app, locale: .app)).post()
                original = controller.text
                close(saved: true)
            } catch {
                if error.isUserCancellation { return }
                errorMessage = String(localized: "写入说明失败：\(error.localizedDescription)", bundle: .app, locale: .app)
            }
        }
    }
}

/// 跟着正文一起滚：只有它自己读滚动位置，正文滚动时别的都不重画。
private struct ScrollsWithText: ViewModifier {
    let scroll: EditorScroll

    func body(content: Content) -> some View {
        content.offset(y: -scroll.y)
    }
}

/// 顶栏的副标题：这次是写、补写、追加还是编辑，前面一个小图标。
enum EditorHeading: CaseIterable {
    case new, backfill, append, edit

    init(mode: DiaryStore.WriteMode, hasEntry: Bool) {
        switch mode {
        case .new: self = hasEntry ? .backfill : .new
        case .append: self = .append
        case .edit: self = .edit
        }
    }

    var title: String {
        switch self {
        case .new: String(localized: "写日记", bundle: .app, locale: .app)
        case .backfill: String(localized: "补写日记", bundle: .app, locale: .app)
        case .append: String(localized: "追加感想", bundle: .app, locale: .app)
        case .edit: String(localized: "编辑", bundle: .app, locale: .app)
        }
    }

    /// `glyph.` 后面的名字。
    var glyph: String {
        switch self {
        case .new: "plus"
        case .backfill: "calendar"
        case .append: "append"
        case .edit: "edit"
        }
    }
}

/// 顶栏正中：照片的日期，下面一行小图标加副标题。
struct EditorTitle: View {
    let day: DayStamp
    let heading: EditorHeading
    /// 图标 12 pt，跟着副标题的字一起缩放。
    @ScaledMetric(relativeTo: .caption) private var glyphSize: CGFloat = 12

    var body: some View {
        VStack(spacing: 1) {
            Text(DiaryDates.full(day))
                .font(.callout.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.ink)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                glyph
                Text(heading.title)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.meta)
        }
        .accessibilityElement(children: .combine)
    }

    /// 导航栏里只认按 UIImage 加载的符号（见 Image.bridged），`Image("glyph.xxx")` 是一块空白。
    /// UIImage 不带基线，自己报给 HStack，图标才和字在一条线上。
    private var glyph: some View {
        let symbol = UIImage(named: "glyph.\(heading.glyph)")?
            .withConfiguration(UIImage.SymbolConfiguration(pointSize: glyphSize, weight: .medium)) ?? UIImage()
        return Image(uiImage: symbol)
            .renderingMode(.template)
            .alignmentGuide(.firstTextBaseline) { $0.height - (symbol.baselineOffsetFromBottom ?? 0) }
            .accessibilityHidden(true)
    }
}

/// 横着的 iPad 上写字的那一页：照片整张摆在左边，纸在右边。手机上照片只能是纸角上一枚小邮票，这里地方够，边看边写。
/// 照片和纸一样高（键盘升起来就矮，照片跟着小），两样合在一起居中。
struct EditorSpread: Equatable {
    static let gap: CGFloat = 20
    /// 左边那枚照片多宽（连白边），右边的纸多宽。
    let photo: CGFloat
    let paper: CGFloat = 680
    /// 纸的中线比屏幕的中线偏右多少：键盘上面那条纸签跟着它对齐。
    var shift: CGFloat { (photo + Self.gap) / 2 }

    /// `room`：顶栏以下、纸签以上那一块；`ratio`：照片的宽比高。
    init?(room: CGSize, ratio: CGFloat) {
        guard room.width >= SpreadLayout.spreadWidth else { return nil }
        let widest = min(room.width - PhotoPaper.margin * 2 - Self.gap - paper, 480)
        // 和纸一样高时照片多宽（EditorView.page 上下留 8 和 12，LiftedStamp 自己的白边和那行字）。
        let tall = room.height - 20 - LiftedStamp.border - LiftedStamp.captionHeight
        photo = min(widest, max(tall * ratio, 60) + LiftedStamp.border * 2).rounded()
    }
}

extension View {
    /// 编辑器怎么出来：手机上是表单；iPad 上铺满一屏——是正经写字的一页，不是屏幕中间临时垫着的一张小卡。
    func editor(_ request: Binding<EditorRequest?>, fullScreen: Bool, zoom: Namespace.ID) -> some View {
        sheet(item: fullScreen ? .constant(nil) : request) { EditorSheet(request: $0).environment(\.zoomNamespace, zoom) }
            .fullScreenCover(item: fullScreen ? request : .constant(nil)) { EditorSheet(request: $0).environment(\.zoomNamespace, zoom) }
    }
}

/// 从详情页、回顾页打开的编辑器：表单（iPad 上铺满一屏，见 `editor(_:fullScreen:zoom:)`）。从“追加感想”按钮打开时，按钮放大成表单，关闭时收回按钮（系统的 zoom 转场，全程可以拖着中途放回去）。
/// 写完一篇新日记后和“从照片添加”一样：回到日记、打开这篇。追加和编辑只收起表单，回到原来的地方。
struct EditorSheet: View {
    let request: EditorRequest
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.zoomNamespace) private var namespace

    var body: some View {
        NavigationStack {
            EditorView(assetID: request.assetID, mode: request.mode,
                       existingCaption: store.entry(request.assetID)?.caption,
                       seed: request.seed) { saved in
                dismiss()
                if saved, request.mode == .new { router.showNewEntry(request.assetID) }
                if saved, request.mode == .append, request.landsInDetail {
                    router.appendLanding = Router.AppendLanding(assetID: request.assetID)
                }
            }
        }
        .zoomDestination(request.zoomSource, in: namespace)
    }
}
