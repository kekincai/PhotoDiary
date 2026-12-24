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
    /// 改完几次，配触感用。
    @State private var renamed = 0
    @State private var errorMessage: String?

    @Environment(\.isWide) private var wide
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
            ToolbarItem(placement: .topBarTrailing) {
                if !store.tagCounts.isEmpty {
                    // 和设置、选日期的“完成”一样用图标；读屏照样读“选择”“完成”。
                    Button(selecting ? "完成" : "选择", glyph: selecting ? "checkmark" : "check.circle") {
                        withAnimation(.snappy) {
                            selecting.toggle()
                            selection.removeAll()
                        }
                    }
                    // “选择”跟返回按钮一样是墨色；选择中的“完成”才用主题色。
                    .tint(selecting ? brand : Color.ink)
                }
            }
            if selecting {
                ToolbarItem(placement: .bottomBar) {
                    Button(selection.count > 1 ? "合并 \(selection.count) 个标签" : "改名") {
                        startRename(selection)
                    }
                    .disabled(selection.isEmpty)
                }
            }
        }
        .overlay { if let working { progress(working) } }
        .alert(renameTitle, isPresented: .constant(renaming != nil)) {
            TextField("标签名", text: $newName)
            Button("取消", role: .cancel) { renaming = nil }
            Button("确定") { commitRename() }
        } message: {
            Text("会修改所有相关照片的说明，并同步照片关键词。")
        }
        .alert("没有完成", isPresented: .constant(errorMessage != nil)) {
            Button("好") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .sensoryFeedback(.success, trigger: renamed)
        .sensoryFeedback(.error, trigger: errorMessage) { _, new in new != nil }
    }

    /// 浮在封面上：垫一层玻璃，压在照片上也看得清。
    private func progress(_ count: Int) -> some View {
        VStack(spacing: Metrics.Spacing.m) {
            InkSpinner(.large).accessibilityHidden(true)
            Text("正在改 \(count) 张照片的说明")
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.center)
        }
        .padding(Metrics.Spacing.xl)
        .glassEffect(.regular, in: .rect(cornerRadius: Metrics.Radius.hero, style: .continuous))
        .padding(.horizontal, Metrics.page)
        .accessibilityElement(children: .combine)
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
                TagCover(name: tag.name, detail: detail)
                    .overlay(alignment: .topTrailing) {
                        Image(selected ? "glyph.check.circle.fill" : "glyph.circle")
                            .font(.system(size: 24, weight: .medium))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.white, selected ? brand : Color.black.opacity(0.15))
                            .shadow(color: .black.opacity(0.25), radius: 2)
                            // 对齐前面那张照片的右上角（上面露出 5pt 的是后面那张衬纸）。
                            .padding(.top, 15)
                            .padding(.trailing, 10)
                    }
                    .opacity(selection.isEmpty || selected ? 1 : 0.7)
            }
            .buttonStyle(.press)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .sensoryFeedback(.selection, trigger: selected)
        } else {
            NavigationLink(value: Route.tag(tag.name)) {
                TagCover(name: tag.name, detail: detail)
            }
            .buttonStyle(.press)
            .contextMenu {
                Button("改名", menuGlyph: "pencil") { startRename([tag.name]) }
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
                renamed += 1
            } catch {
                if !error.isUserCancellation { errorMessage = error.localizedDescription }
            }
        }
    }
}

/// 标签封面：像一叠照片，最近一篇的照片压在一张衬纸上；下方衬线标签名和篇数。
struct TagCover: View {
    let name: String
    let detail: String
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand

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
            }
            .padding(.top, 5)
            .padding(.bottom, 6)
            Text(title)
                .font(.diary(16, bold: true, relativeTo: .subheadline))
                .lineLimit(1)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Color.meta)
                .lineLimit(1)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Spoken.tag(name))，\(detail)")
    }

    /// 两个 # 用主题色，标签名用墨色。
    private var title: AttributedString {
        var mark = AttributedString("#")
        mark.foregroundColor = brand
        var text = AttributedString(name)
        text.foregroundColor = Color.ink
        return mark + text + mark
    }
}

/// 某个标签下的日记：和首页一样的大照片卡片。
struct TagEntriesView: View {
    let tag: String
    @Environment(DiaryStore.self) private var store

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
        .navigationTitle(Text(verbatim: "#\(tag)#"))
        .navigationSubtitle(Text("\(entries.count) 篇"))
        .toolbarTitleDisplayMode(.large)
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
