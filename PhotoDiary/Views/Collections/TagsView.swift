import SwiftUI
import Photos

/// 所有标签，相簿式两列封面；“选择”后可批量改名、合并。
struct TagsView: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand
    @State private var selecting = false
    @State private var selection = Set<String>()
    @State private var renaming: Set<String>?
    @State private var newName = ""
    /// 正在改名、合并：要改几张照片的说明。
    @State private var working: Int?
    /// 改完几次，配触感和封面闪一下用。
    @State private var renamed = 0
    /// 刚改成的名字，和正闪着描边的那张封面。
    @State private var renamedTo: String?
    @State private var flashing: String?
    @State private var errorMessage: String?

    @Environment(\.isWide) private var wide
    @Environment(\.zoomNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var columns: [GridItem] {
        wide ? [GridItem(.adaptive(minimum: 200), spacing: 16)] : Array(repeating: GridItem(.flexible(), spacing: 16), count: 2)
    }

    var body: some View {
        ScrollView {
            if store.tagCounts.isEmpty {
                EmptyStamp(glyph: "tag", title: "还没有标签")
            }
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(store.tagCounts, id: \.name) { tag in
                    cover(tag)
                }
            }
            .padding(.horizontal, Metrics.page)
            .padding(.top, 12)
            .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("标签")
        .navigationSubtitle(subtitle)
        .toolbarTitleDisplayMode(.large)
        .toolbar {
            if !store.tagCounts.isEmpty { LargeHeading(subtitle: Text(subtitle)) }
            if !store.tagCounts.isEmpty {
                PaperToolbarItem(placement: .topBarTrailing, primary: selecting) {
                    // 和设置、选日期的“完成”一样用图标；读屏照样读“选择”“完成”。
                    // “选择”跟返回按钮一样是纸色；选择中的“完成”才涂主题色。
                    Button(selecting ? "完成" : "选择", glyph: selecting ? "checkmark" : "check.circle", color: selecting ? .white : .ink) {
                        withAnimation(.snappy) {
                            selecting.toggle()
                            selection.removeAll()
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if selecting { bottomSlip.transition(.move(edge: .bottom).combined(with: .opacity)) } }
        .overlay { if let working { progress(working) } }
        .noteDialog(renameTitle, isPresented: .constant(renaming != nil), message: Text("会修改所有相关照片的说明，并同步照片关键词。"),
                    field: NoteField(prompt: "标签名", text: $newName),
                    actions: [.stay("取消") { renaming = nil }, .primary("确定") { commitRename() }])
        .noteDialog("没有完成", isPresented: .constant(errorMessage != nil), message: Text(errorMessage ?? ""),
                    actions: [.stay("好") { errorMessage = nil }])
        .sensoryFeedback(.success, trigger: renamed)
        .sensoryFeedback(.error, trigger: errorMessage) { _, new in new != nil }
        // 改好的那张封面闪一下，告诉眼睛它去了哪。
        .task(id: renamed) {
            guard renamed > 0, !reduceMotion else { return }
            withAnimation(.snappy) { flashing = renamedTo }
            try? await Task.sleep(for: TagCover.flash)
            withAnimation(.snappy) { flashing = nil }
        }
    }

    /// 选择时底下的一张单子：选一个是改名，选几个是合并。
    private var bottomSlip: some View {
        let merging = selection.count > 1
        return Button { startRename(selection) } label: {
            HStack(spacing: 6) {
                Image(merging ? "glyph.tag" : "glyph.pencil").accessibilityHidden(true)
                Text(merging ? "合并 \(selection.count) 个标签" : "改名")
            }
            .font(.headline)
            .padding(.horizontal, 20)
        }
        .buttonStyle(PaperSlipStyle(height: 50))
        .disabled(selection.isEmpty)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) { BottomFade(height: 130).ignoresSafeArea(edges: .bottom) }
    }

    private func progress(_ count: Int) -> some View {
        WorkingChip(count: count).padding(.horizontal, Metrics.page)
    }

    private var subtitle: String {
        let n = store.tagCounts.count
        return n == 0 ? "" : String(localized: "\(n) 个标签", bundle: .app, locale: .app)
    }

    @ViewBuilder
    private func cover(_ tag: DiaryStore.TagCount) -> some View {
        let detail = coverDetail(tag)
        if selecting {
            let selected = selection.contains(tag.name)
            Button {
                if selected { selection.remove(tag.name) } else { selection.insert(tag.name) }
            } label: {
                TagCover(name: tag.name, detail: detail, selected: selected, dimmed: !selection.isEmpty && !selected)
                    .overlay(alignment: .topTrailing) {
                        // 图标只有一层，两种颜色要自己垫：选中是主题色的圆，勾从底下的白里露出来；没选是白圈，圈里压一点暗。
                        Image(selected ? "glyph.check.circle.fill" : "glyph.circle")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundStyle(selected ? brand : .white)
                            .background { Circle().fill(selected ? .white : .black.opacity(0.15)).padding(4) }
                            .shadow(color: .black.opacity(0.25), radius: 2)
                            // 对齐前面那张照片的右上角（上面露出 5pt 的是后面那张衬纸）。
                            .padding(.top, 15)
                            .padding(.trailing, 10)
                    }
            }
            .buttonStyle(.press)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .sensoryFeedback(.selection, trigger: selected)
        } else {
            NavigationLink(value: Route.tag(tag.name, zooms: true)) {
                TagCover(name: tag.name, detail: detail, namespace: namespace, flashing: flashing == tag.name)
            }
            .buttonStyle(.press)
            .paperContextMenu {
                [.action("改名", glyph: "pencil") { startRename([tag.name]) }]
            } preview: { size in
                // 封面自己，垫一张纸。封面里要查这个标签最近的照片，菜单那层窗口里没有环境，自己带上。
                TagCover(name: tag.name, detail: detail)
                    .frame(width: size.width)
                    .padding(Metrics.Spacing.m)
                    // 票条压着下沿，字让开。
                    .padding(.bottom, 10)
                    .background(Color.paperCard)
                    .environment(store)
            }
            .accessibilityAction(named: Text("改名")) { startRename([tag.name]) }
        }
    }

    /// 8 篇 · 最近 10月24日；只有一篇时直接写日期。
    private func coverDetail(_ tag: DiaryStore.TagCount) -> String {
        guard let latest = store.entries(tagged: tag.name).first else { return String(localized: "\(tag.count) 篇", bundle: .app, locale: .app) }
        let date = DiaryDates.short(latest.day)
        return tag.count == 1 ? String(localized: "\(tag.count) 篇 · \(date)", bundle: .app, locale: .app) : String(localized: "\(tag.count) 篇 · 最近 \(date)", bundle: .app, locale: .app)
    }

    private var renameTitle: Text {
        (renaming?.count ?? 0) > 1 ? Text("合并为") : Text("改名为")
    }

    private func startRename(_ tags: Set<String>) {
        newName = store.tagCounts.first(where: { tags.contains($0.name) })?.name ?? ""
        renaming = tags
    }

    private func commitRename() {
        guard let olds = renaming else { return }
        renaming = nil
        let name = newName.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#＃"))
        guard CaptionFormat.isValidTagName(name) else {
            errorMessage = String(localized: "标签不能为空、不能包含 # 或换行，最多 \(CaptionFormat.maxTagLength) 个字。", bundle: .app, locale: .app)
            return
        }
        working = store.diaries.count { !olds.isDisjoint(with: $0.tags) }
        Task {
            defer { working = nil }
            do {
                try await store.renameTags(olds, to: name)
                selecting = false
                selection.removeAll()
                renamedTo = name
                renamed += 1
            } catch {
                if !error.isUserCancellation { errorMessage = error.localizedDescription }
            }
        }
    }
}

/// 标签封面：像一叠照片，最近一篇的照片压在一张衬纸上，下沿挂着写了标签名的荷札，孔里透出照片；再下面是篇数。
struct TagCover: View {
    let name: String
    let detail: String
    /// 给了就从照片放大进标签详情。
    var namespace: Namespace.ID? = nil
    /// 刚改完名：照片描一圈主题色。
    var flashing = false
    /// 选择模式里选中的：荷札也涂上主题色。
    var selected = false
    /// 选了别的、没选这张：照片退后一层；荷札是纸，不跟着变透明。
    var dimmed = false
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand

    /// 描边亮多久。
    static let flash: Duration = .milliseconds(600)
    static func zoomID(_ name: String) -> String { "tag:\(name)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .top) {
                // 后面那张衬纸，从照片上沿露出 5pt。
                RoundedRectangle(cornerRadius: Metrics.Radius.card - 2, style: .continuous)
                    .fill(Color.paperCard)
                    .overlay {
                        RoundedRectangle(cornerRadius: Metrics.Radius.card - 2, style: .continuous)
                            .strokeBorder(Color.rim, lineWidth: 0.5)
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .padding(.horizontal, 10)
                    .offset(y: -5)
                Color.tile
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let id = store.entries(tagged: name).first?.id {
                            AssetImage(id: id)
                        }
                    }
                    .editorialPhotoFrame(cornerRadius: Metrics.Radius.card, shadow: true)
                    .overlay {
                        RoundedRectangle(cornerRadius: Metrics.Radius.card, style: .continuous)
                            .strokeBorder(brand, lineWidth: 3)
                            .opacity(flashing ? 1 : 0)
                    }
                    .zoomSource(Self.zoomID(name), in: namespace, cornerRadius: Metrics.Radius.card)
            }
            .padding(.top, 5)
            .opacity(dimmed ? 0.7 : 1)
            TagLabel(name: name, size: .large, selected: selected, onPhoto: true)
                .padding(.leading, 2)
                .padding(.trailing, Metrics.Spacing.s)
                // 孔和线都落在照片上，下沿伸出来一截。
                .padding(.top, -34)
                .padding(.bottom, 4)
            Text(detail)
                .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .lineLimit(1)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Spoken.tag(name))，\(detail)")
    }
}

/// 某个标签下的日记：和首页一样的大照片卡片。
struct TagEntriesView: View {
    let tag: String
    /// 从标签页的封面放大进来的（见 Route.tag）。
    var zooms = false
    /// 正在返回上一页：先收起自己画的标题（见 LargeHeading）。
    @State private var leaving = false
    /// 顶栏和大标题在同一行（见 LargeHeading）。
    @State private var shared = false
    @Environment(DiaryStore.self) private var store
    @Environment(\.zoomNamespace) private var namespace

    var body: some View {
        let entries = store.entries(tagged: tag)
        ScrollView {
            EntryCardGrid(entries: entries)
                .padding(.top, Metrics.Spacing.m)
                .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .overlay {
            if entries.isEmpty { EmptyStamp(glyph: "tag", title: "这个标签下没有日记了") }
        }
        .navigationTitle(Text(verbatim: tag))
        .navigationSubtitle(Text("\(entries.count) 篇"))
        .toolbarTitleDisplayMode(.large)
        .toolbar { LargeHeading(tag: tag, subtitle: Text("\(entries.count) 篇"), leaving: leaving, shared: shared) }
        .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.trailing > 20 } action: { shared = $0 }
        .background { PopObserver(leaving: $leaving) }
        .zoomDestination(zooms ? TagCover.zoomID(tag) : nil, in: namespace)
    }
}

/// 某个地点的日记：从详情页的地点胶囊进来。
struct PlaceEntriesView: View {
    let place: String
    @Environment(DiaryStore.self) private var store

    var body: some View {
        let entries = store.entries(at: place)
        ScrollView {
            EntryCardGrid(entries: entries)
                .padding(.top, Metrics.Spacing.m)
                .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .overlay {
            if entries.isEmpty { EmptyStamp(glyph: "place", title: "这个地点没有日记了") }
        }
        .navigationTitle(place)
        .navigationSubtitle(Text("\(entries.count) 篇"))
        .toolbarTitleDisplayMode(.large)
        .toolbar { LargeHeading(subtitle: Text("\(entries.count) 篇")) }
    }
}

/// 大照片卡片的网格：iPhone 一栏，iPad 自适应多栏。日记列表的每个月、标签、地点都用。
struct EntryCardGrid: View {
    let entries: [DiaryEntry]
    /// 一张卡片出现时（日记列表用来预取后面几张的照片）。
    var onAppear: ((DiaryEntry) -> Void)? = nil
    @Environment(\.zoomNamespace) private var namespace
    @Environment(\.isWide) private var wide

    private var columns: [GridItem] {
        wide ? [GridItem(.adaptive(minimum: 340, maximum: 520), spacing: Metrics.Spacing.xl, alignment: .top)]
             : [GridItem(.flexible())]
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Metrics.Spacing.xxl) {
            ForEach(entries) { entry in
                NavigationLink(value: Route.entry(entry.id)) {
                    EntryCard(entry: entry, namespace: namespace)
                }
                .buttonStyle(.press)
                .entryContextMenu(entry)
                .onAppear { onAppear?(entry) }
            }
        }
        .padding(.horizontal, Metrics.page)
    }
}

/// 展开时大标题下面的篇数，数字用圆体。`tag` 是标签详情的大标题：名字前一枚主题色的荷札，系统的标题放不了图标，所以自己画。
/// 往上滚收起后仍是系统的行内标题（`navigationTitle`、`navigationSubtitle` 照写）。
private struct LargeHeading: ToolbarContent {
    var tag: String? = nil
    let subtitle: Text
    /// 返回上一页时，系统会把自己画的标题留在上一页的导航栏里，跟那页的标题叠字半秒：一开始返回就让它先走。
    var leaving = false
    /// iPhone Duo 右边窄一条，按钮和大标题排在同一行：有自己画的大标题，返回钮就会被系统收进“…”，所以那里用系统的标题，没有荷札。
    var shared = false

    var body: some ToolbarContent {
        if let tag, !shared {
            ToolbarItem(placement: .largeTitle) {
                TagHeading(tag: tag)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // 自己画的标题系统按字高排，会顶到返回按钮：上面补上系统大标题的那段留白。
                    .padding(.top, 16)
                    .opacity(leaving ? 0 : 1)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        ToolbarItem(placement: .largeSubtitle) {
            subtitle
                .font(.footnote.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 主题色的小荷札和墨色的名字。
private struct TagHeading: View {
    let tag: String
    @Environment(\.brand) private var brand

    var body: some View {
        HStack(spacing: 8) {
            Image.bridged("tag", beside: .largeTitle)
                .renderingMode(.template)
                .foregroundStyle(brand)
                .accessibilityHidden(true)
            Text(verbatim: tag)
                .foregroundStyle(Color.ink)
        }
        .font(.largeTitle.bold())
        .lineLimit(1)
    }
}

/// 这一页开始被弹出时 `leaving` 变 true，返回手势取消了再变回来。SwiftUI 的 onDisappear 要等转场走完才来。
private struct PopObserver: UIViewControllerRepresentable {
    @Binding var leaving: Bool

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.changed = { leaving = $0 } }

    final class Controller: UIViewController {
        var changed: (Bool) -> Void = { _ in }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            changed(false)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            var page: UIViewController = self
            while let parent = page.parent, !(parent is UINavigationController) { page = parent }
            // SwiftUI 的导航栈弹出时 isMovingFromParent 是假的；这时这一页已经不在栈里了。推入下一页、切走标签时还在。
            if let stack = page.navigationController, !stack.viewControllers.contains(page) { changed(true) }
        }
    }
}

/// 正在改标签：浮在封面上的一张小纸条。
struct WorkingChip: View {
    let count: Int

    var body: some View {
        HStack(spacing: Metrics.Spacing.m) {
            InkSpinner(.medium).accessibilityHidden(true)
            Text("正在改 \(count) 张照片的说明")
                .font(.subheadline.weight(.medium).monospacedDigit())
                .multilineTextAlignment(.leading)
        }
        .padding(.leading, Metrics.Spacing.l).padding(.trailing, Metrics.Spacing.xl)
        .padding(.vertical, 14)
        .paperChip(radius: 8, framed: true)
        .accessibilityElement(children: .combine)
    }
}
