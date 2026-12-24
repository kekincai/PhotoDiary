import SwiftUI
import Photos

/// 写日记 / 追加感想 / 编辑说明。
/// 键盘弹起时先看见光标：顶上只有一行参照（小照片，追加时是上次写的那段开头），下面就是写字的地方。
/// 点小照片收起键盘、看完整的照片和以前写的字，点回正文接着写。
struct EditorView: View {
    let assetID: String
    let mode: DiaryStore.WriteMode
    /// saved = true 表示已写入照片说明。
    var onFinish: (_ saved: Bool) -> Void

    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Intelligence.self) private var intelligence
    @Environment(\.brand) private var brand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
    /// 参照区展开：完整的照片和以前写的字。开始输入就收回成一行。
    @State private var expanded = false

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

    var body: some View {
        page
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { PhotoPaper().ignoresSafeArea() }
            .containerBackground(PhotoPaper.color, for: .navigation)
            .safeAreaInset(edge: .bottom, spacing: 0) { accessory }
            .navigationBarBackButtonHidden()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .interactiveDismissDisabled(isDirty)
            .alert("没有保存", isPresented: .constant(errorMessage != nil)) {
                Button("好") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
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
            // 点回正文开始输入：参照区收回成一行，给键盘上方留出写字的地方。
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

    /// 参照区、共享提示、正文。正文框一直是同一个，展开、收起参照区都不重建它。
    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            reference
            if isShared { sharedWarning.padding(.top, 12) }
            DiaryTextView(controller: controller, hint: placeholder)
                .overlay(alignment: .topLeading) {
                    if controller.text.isEmpty {
                        Text(placeholder)
                            .font(.diary(19))
                            .foregroundStyle(Color(.placeholderText))
                            .padding(.top, 4)
                            .allowsHitTesting(false)
                            // 提示已经作为正文框的提示读出来了。
                            .accessibilityHidden(true)
                    }
                }
                .padding(.top, 16)
        }
        .padding(.horizontal, PhotoPaper.inset)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// 一行参照：左边小照片；新写时右边是拍摄时间和地点，追加时是上次写的日期和那段的开头，编辑整条时只有拍摄信息。
    /// 展开后是完整的照片和以前写的字。
    @ViewBuilder private var reference: some View {
        VStack(alignment: .leading, spacing: 0) {
            if expanded {
                expandedReference
            } else {
                Button(action: expand) {
                    HStack(alignment: .center, spacing: 14) {
                        AssetImage(id: assetID, pointSize: CGSize(width: Self.thumb, height: Self.thumb))
                            .frame(width: Self.thumb, height: Self.thumb)
                            .editorialPhotoFrame(cornerRadius: Metrics.Radius.photo)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(referenceCaption)
                                .font(.footnote)
                                .foregroundStyle(Color.meta)
                                .lineLimit(1)
                            if let last = lastWriting {
                                Text(last.text)
                                    .font(.diary(15, relativeTo: .subheadline))
                                    .lineSpacing(4)
                                    .foregroundStyle(Color.inkSecondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.press)
                .accessibilityElement(children: .combine)
                .accessibilityHint(Text("查看照片和之前写的"))
                .accessibilityIdentifier("editor.reference")
            }
        }
        .padding(.bottom, 14)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.hairline).frame(height: 0.5) }
        // 大字号时参照区最先让位：最多两档辅助字号，保住键盘上方写字的地方。
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private static let thumb: CGFloat = 56

    /// 完整的照片（按原比例）和以前写的每一段；点照片回到正文接着写。太长时在这一块里滚动。
    private var expandedReference: some View {
        let ratio = asset.map { CGFloat($0.pixelWidth) / CGFloat(max($0.pixelHeight, 1)) } ?? 4 / 3
        let content = VStack(alignment: .leading, spacing: 14) {
            Button(action: collapse) {
                AssetImage(id: assetID, allowNetwork: true, pointSize: CGSize(width: 680, height: 680 / ratio))
                    .aspectRatio(ratio, contentMode: .fit)
                    .frame(maxHeight: 320)
                    .editorialPhotoFrame(cornerRadius: Metrics.Radius.photo)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.press)
            .accessibilityLabel(Text("照片"))
            .accessibilityHint(Text("继续写"))
            .accessibilityIdentifier("editor.reference.photo")
            if mode != .edit, let entry {
                ForEach(Array(entry.displaySegments.enumerated()), id: \.offset) { index, segment in
                    VStack(alignment: .leading, spacing: 4) {
                        if let date = segment.date {
                            Text(DiaryDates.full(date)).font(.footnote).foregroundStyle(Color.meta)
                        }
                        Text(segment.text)
                            .font(.diary(16, relativeTo: .subheadline))
                            .lineSpacing(7)
                            .foregroundStyle(Color.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        return ViewThatFits(in: .vertical) {
            content
            ScrollView { content }.frame(maxHeight: 440)
        }
        .transition(.opacity)
    }

    private func expand() {
        controller.dismissKeyboard()
        withAnimation(reduceMotion ? nil : .snappy) { expanded = true }
    }

    private func collapse() {
        withAnimation(reduceMotion ? nil : .snappy) { expanded = false }
        controller.focus()
    }

    /// 参照行的小字：追加时是上次写的日期（没注明就说没注明），其余是拍摄时间和地点。
    private var referenceCaption: String {
        if mode == .append, let last = lastWriting {
            return last.date.map { DiaryDates.full($0) } ?? String(localized: "未注明日期", bundle: .app, locale: .app)
        }
        let when = asset?.creationDate.map(DiaryDates.dayAndTime) ?? DiaryDates.full(DayStamp(photoDate))
        return [when, entry?.placeName].compactMap { $0 }.joined(separator: " · ")
    }

    /// 追加时露出的上一次写的那段（最后一段有字的）。
    private var lastWriting: DiarySegment? {
        guard mode == .append, let entry else { return nil }
        return entry.displaySegments.last { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var placeholder: String {
        mode == .append
            ? String(localized: "过了些日子，再看这张照片…", bundle: .app, locale: .app)
            : String(localized: "写下当时的感受，用 #话题# 加标签", bundle: .app, locale: .app)
    }

    private var sharedWarning: some View {
        Label {
            Text("这张照片在共享图库中，其他成员可能看到这段日记")
        } icon: {
            Image("glyph.people")
        }
        .font(.footnote)
        .foregroundStyle(Color.inkSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 顶栏：✕ / 日期 / ✓

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("取消", glyph: "xmark") {
                if isDirty { confirmDiscard = true } else { close(saved: false) }
            }
            .tint(Color.ink)
            // 确认挂在按钮上：从 ✕ 长出来，不在屏幕中间凭空弹出。
            .confirmationDialog("放弃这次修改？", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("放弃", role: .destructive) { close(saved: false) }
                Button("继续写", role: .cancel) {}
            }
        }
        ToolbarItem(placement: .principal) {
            EditorTitle(day: DayStamp(photoDate), heading: heading)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button {
                // 保存中不用 disabled：按钮会变灰，白色的转圈就看不见了。
                guard !saving else { return }
                if mode == .edit && controller.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    confirmClear = true
                } else {
                    save()
                }
            } label: {
                if saving {
                    InkSpinner(.small, color: .white)
                } else {
                    GlyphIcon("完成", "checkmark", color: canSave ? .white : nil)
                }
            }
            .buttonStyle(.glassProminent)
            .tint(brand)
            .disabled(!canSave)
            .confirmationDialog("清除这张照片的说明？", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("清除说明", role: .destructive) { save() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("日记写在照片说明里，清除后在照片 App 里也看不到了。")
            }
        }
    }

    private var heading: EditorHeading {
        // 新写的一存好就有日记了：表单收起的那一下还是“写日记”，不跳成“补写日记”。
        EditorHeading(mode: mode, hasEntry: entry != nil && !saving && !finished)
    }

    // MARK: 键盘上方：玻璃胶囊工具栏（# 按钮、横向标签联想、收起键盘、字数）

    private var accessory: some View {
        // 正在输入 #… 时联想已有标签；没在输入时放模型建议的标签（前面一枚 Apple Intelligence 标记）。
        let typing = controller.tagQuery != nil
        let suggestions = typing ? tagSuggestions : suggested
        let count = Self.shownCount(for: controller.text)
        return HStack(spacing: 6) {
            Button {
                controller.insertHash()
                tagTaps += 1
            } label: {
                Image("glyph.hashtag")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .frame(width: 40, height: 40)
                    .background(brand.soft(), in: .circle)
            }
            .buttonStyle(.press)
            .accessibilityLabel("插入标签")
            .largeContent(String(localized: "插入标签", bundle: .app, locale: .app), image: "glyph.hashtag")

            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    if !typing, !suggestions.isEmpty {
                        IntelligenceMark()
                            .padding(.leading, 6)
                    }
                    ForEach(suggestions, id: \.self) { tag in
                        Button {
                            if typing {
                                controller.complete(tag)
                            } else {
                                adoptSuggestion(tag)
                            }
                            tagTaps += 1
                        } label: {
                            chipLabel(tag)
                        }
                        .buttonStyle(.press)
                        .accessibilityLabel(Spoken.tag(tag))
                        .accessibilityHint(typing ? Text("补全标签") : Text("加上这个标签"))
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity)
            // 容器自己有名字、里面的每个标签照常能选到（直接给滚动视图加 label 会盖掉每个标签的名字）。
            .accessibilityElement(children: .contain)
            .accessibilityLabel(typing ? Text("用过的标签") : Text("建议的标签"))

            if controller.isEditing {
                Button { controller.dismissKeyboard() } label: {
                    Image("glyph.keyboard.down")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.ink)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.press)
                .accessibilityLabel("收起键盘")
                .largeContent(String(localized: "收起键盘", bundle: .app, locale: .app), image: "glyph.keyboard.down")
            }

            if let count {
                Text(verbatim: "\(count)")
                    .font(.caption.monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                    .fixedSize()
                    .padding(.trailing, 12)
                    .accessibilityLabel(Text("\(count) 个字"))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 50)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .animation(.snappy, value: suggestions)
        .animation(.snappy, value: count == nil)
    }

    /// 工具条最右的字数：写到 30 字才出现，短短一两句不催人数字数。
    static func shownCount(for text: String) -> Int? {
        let count = CaptionFormat.characterCount(in: text)
        return count >= 30 ? count : nil
    }

    private func chipLabel(_ tag: String) -> some View {
        Text(verbatim: "#\(tag)#")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(brand)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(Color.paperCard, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.rim, lineWidth: 0.5))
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
                AccessibilityNotification.Announcement(String(localized: "已写进照片说明", bundle: .app, locale: .app)).post()
                original = controller.text
                close(saved: true)
            } catch {
                if error.isUserCancellation { return }
                errorMessage = String(localized: "写入照片说明失败：\(error.localizedDescription)", bundle: .app, locale: .app)
            }
        }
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

/// 从详情页、回顾页打开的编辑器：表单。从“追加感想”按钮打开时，按钮放大成表单，关闭时收回按钮（系统的 zoom 转场，全程可以拖着中途放回去）。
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
