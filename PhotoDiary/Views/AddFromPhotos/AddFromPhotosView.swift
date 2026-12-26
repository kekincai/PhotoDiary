import SwiftUI
import Photos
import PhotosUI
import UIKit
import Synchronization
import os

/// 从照片添加：每次只看一组候选。
/// 半屏时是一条横着滑的最近照片和三个入口（拍照、相册、展开）；展开到大档换成按日期分组的照片墙，横条收起来。
/// 两档共用同一个筛选结果，各自记得看到了哪里。默认只列出还没写日记的照片，提醒补记当时的感受。
struct AddFromPhotosView: View {
    enum Filter: CaseIterable {
        case unwritten, all
        var title: String {
            switch self {
            case .unwritten: String(localized: "还没写", bundle: .app, locale: .app)
            case .all: String(localized: "全部", bundle: .app, locale: .app)
            }
        }
    }

    /// 后台取好的一张照片：id、拍摄时间、横竖比（夹在 0.78…1.42，横条里不会出现过窄过宽的卡片）。
    private struct PhotoItem: Sendable, Identifiable {
        let id: String
        let date: Date?
        let ratio: CGFloat
    }

    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// iPad：一张大些的表单，直接是照片墙；点了照片，编辑器铺满一屏盖上来（表单里推入的话还是屏幕中间一小块）。
    @Environment(\.isWide) private var wide
    @Namespace private var zoom
    /// iPad 上正在写的那一张。
    @State private var writing: Writing?
    @State private var filter: Filter = .unwritten
    @State private var photos: [PhotoItem] = []
    /// 按当前筛选留下的照片（横条和数量用）。
    @State private var filteredPhotos: [PhotoItem] = []
    /// 拍摄时间，读给 VoiceOver：一格格照片只说“还没写日记的照片”分不出是哪张。
    @State private var dates: [String: Date] = [:]
    @State private var loaded = false
    /// 分组结果缓存：照片多时每次刷新都重新分组会卡。
    @State private var sections: [Section] = []
    @State private var path: [String] = []
    @State private var detent: PresentationDetent = .height(430)
    /// 现在看的是照片墙（大档）还是横条（半屏）。跟着用户拖动的档位走；进编辑器时不变，取消回来还是原来那一档。
    @State private var expanded = false
    /// 进编辑器前的档位：取消回来放回去。
    @State private var returnDetent: PresentationDetent = .height(430)
    /// 横条最左边那张（滚动位置），收起回来还在原处。
    @State private var stripAnchor: String?
    /// 照片墙上看得见的照片，和收起前最上面那张：再展开时回到那里。
    @State private var visibleGrid: Set<String> = []
    @State private var gridAnchor: String?
    @State private var failure: Failure?
    /// 编辑器推进来了：这以后档位锁在大档，编辑器不能被拖回半屏。
    @State private var editorSettled = false
    @State private var showCamera = false
    @State private var showSystemPicker = false
    /// 点了几次拍照、相册、展开收起，配触感用。
    @State private var tileTaps = 0

    private struct Writing: Identifiable { let id: String }

    /// 拍照、相册没能接着写的原因：在原处说清楚，不静默消失、不进空编辑器。
    enum Failure: Identifiable {
        case noCamera, saveFailed, unavailable
        var id: Self { self }
        var message: String {
            switch self {
            case .noCamera: String(localized: "当前设备不支持拍照", bundle: .app, locale: .app)
            case .saveFailed: String(localized: "照片没能存进照片库，再拍一次试试", bundle: .app, locale: .app)
            case .unavailable: String(localized: "打不开这张照片：照片日记可能没有访问它的权限", bundle: .app, locale: .app)
            }
        }
    }

    /// 打开就停在这一天的照片上（日历里点空日子、某一天页的“从照片写”）：直接给照片墙，滚到那天。
    private let day: DayStamp?
    /// 那天的第一张，照片墙滚到它。
    @State private var dayTarget: String?

    init(day: DayStamp? = nil) {
        self.day = day
        guard day != nil else { return }
        _detent = State(initialValue: .large)
        _returnDetent = State(initialValue: .large)
        _expanded = State(initialValue: true)
    }

    nonisolated static let limit = 6000
    private static let halfDetent = PresentationDetent.height(430)
    private static let stripHeight: CGFloat = 152

    private var columns: [GridItem] {
        sizeClass == .regular || wide
            ? [GridItem(.adaptive(minimum: 128), spacing: 4)]
            : Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)
    }

    /// 横屏手机、iPad 的表单没有半屏：直接给照片墙，也不放“收起”。
    private var onlyLarge: Bool { wide || sizeClass == .regular || verticalSizeClass == .compact }
    private var showsGrid: Bool { expanded || onlyLarge }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    filterBar
                        .id(Self.topID)

                    if store.isLimited {
                        LimitedAccessBanner()
                            .padding(.horizontal, Metrics.page)
                            .padding(.bottom, 12)
                    }

                    if showsGrid {
                        // iPad 上拍照、相册在顶栏。
                        if !wide { quickActions }
                        if !sections.isEmpty {
                            grid
                        } else if loaded {
                            emptyHint
                        }
                    } else {
                        if !filteredPhotos.isEmpty {
                            strip
                        } else if loaded {
                            emptyHint
                        }
                        quickActions
                    }
                }
                .padding(.bottom, 24)
            }
            .onChange(of: showsGrid) { _, grid in
                guard grid else {
                    // 收起：记下照片墙最上面那张，下次展开回到那里。
                    gridAnchor = filteredPhotos.first { visibleGrid.contains($0.id) }?.id
                    return
                }
                // 展开：回到上次看到的地方；第一次展开对齐横条最左边那张。
                guard let target = gridAnchor ?? stripAnchor else { return }
                Task { proxy.scrollTo("grid:\(target)", anchor: .top) }
            }
            .onChange(of: dayTarget) { _, target in
                guard let target, let section = sections.first(where: { $0.items.contains(target) }) else { return }
                Task {
                    // 照片墙是懒加载的：先到那一组，里面的格子排出来了再对到那一张。
                    proxy.scrollTo(section.title, anchor: .top)
                    try? await Task.sleep(for: .milliseconds(60))
                    proxy.scrollTo("grid:\(target)", anchor: .top)
                }
            }
            .onChange(of: filter) {
                // 主动换筛选：两档都回到这一组的开头。
                stripAnchor = nil
                gridAnchor = nil
                proxy.scrollTo(Self.topID, anchor: .top)
            }
            }
            .background(Color.canvas)
            .containerBackground(Color.canvas, for: .navigation)
            .overlay { if !loaded { InkSpinner(.large) } }
            .navigationTitle("从照片添加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PaperToolbarItem(placement: .cancellationAction) {
                    Button("关闭", glyph: "xmark") { dismiss() }
                }
                if wide {
                    PaperToolbarItem(placement: .topBarTrailing) {
                        Button("拍照", glyph: "camera") { if startCamera() { tileTaps += 1 } }
                    }
                    PaperToolbarItem(placement: .topBarTrailing) {
                        Button("相册", glyph: "album") {
                            showSystemPicker = true
                            tileTaps += 1
                        }
                    }
                }
            }
            .navigationDestination(for: String.self) { id in
                EditorView(assetID: id, mode: store.writeMode(for: id),
                           existingCaption: store.entry(id)?.caption) { saved in
                    if saved {
                        dismiss()
                        router.showNewEntry(id)
                    } else {
                        _ = path.popLast()
                    }
                }
            }
        }
        .presentationDetents(!editorSettled && !onlyLarge ? [Self.halfDetent, .large] : [.large], selection: $detent)
        .onChange(of: detent) { _, new in
            // 编辑器推入时档位是程序改的，照片墙、横条不跟着换（不先闪一帧照片墙）。
            guard path.isEmpty else { return }
            if (new == .large) != expanded { withAnimation(.snappy) { expanded = new == .large } }
        }
        .onChange(of: path.isEmpty) { _, back in
            // 从编辑器退回（取消或返回手势）：回到进来前的那一档，照片墙、横条还停在原处。
            // 先把半屏那一档放回来，下一轮再收，表单才是缩回去的。
            guard back else { return }
            editorSettled = false
            Task { if path.isEmpty { detent = returnDetent } }
        }
        .onAppear {
            if onlyLarge { detent = .large }
            openRequestedStart()
        }
        .presentationSizing(.page)
        .fullScreenCover(item: $writing) { item in
            NavigationStack {
                EditorView(assetID: item.id, mode: store.writeMode(for: item.id),
                           existingCaption: store.entry(item.id)?.caption) { saved in
                    writing = nil
                    guard saved else { return }
                    dismiss()
                    router.showNewEntry(item.id)
                }
            }
            .navigationTransition(.zoom(sourceID: item.id, in: zoom))
        }
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(Color.canvas)
        .fullScreenCover(isPresented: $showCamera) {
            CameraCaptureSheet { image in
                showCamera = false
                if let image { savePhoto(image) }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showSystemPicker) {
            SystemPhotoLibraryPicker { result in
                showSystemPicker = false
                switch result {
                case .cancelled: break
                case .picked(let id): openPicked(id)
                case .noIdentifier: failure = .unavailable
                }
            }
            .ignoresSafeArea()
        }
        .noteDialog(Text(verbatim: failure?.message ?? ""), isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
                    actions: (failure == .unavailable && store.isLimited ? [.plain("选择更多") { LimitedLibrary.present(store: store) }] : []) + [.stay("好")])
        .sensoryFeedback(.selection, trigger: tileTaps)
        .sensoryFeedback(.error, trigger: failure) { _, new in new != nil }
        .task {
            let day = day
            await reload(including: day)
            loaded = true
            if let day {
                let range = DayPhotos.range(of: day)
                dayTarget = filteredPhotos.first { $0.date.map(range.contains) ?? false }?.id
            }
        }
        .onChange(of: filter) { rebuildSections() }
        .onChange(of: store.diaries.count) { rebuildSections() }
    }

    /// 没有相机时提示，返回 false。
    @discardableResult private func startCamera() -> Bool {
        guard router.hasCamera else {
            failure = .noCamera
            return false
        }
        showCamera = true
        return true
    }

    /// 长按“+”选了拍照、相册：表单升上来后直接接着打开（同时弹会被吞掉）。
    private func openRequestedStart() {
        guard let start = router.addFromPhotosStart else { return }
        router.addFromPhotosStart = nil
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            switch start {
            case .camera: startCamera()
            case .album: showSystemPicker = true
            }
        }
    }

    /// 表单长到全屏，编辑器从右边推入。不用系统的 zoom 转场：在表单里推入时它会把整张表单藏起来近一秒，
    /// 露出底下的日记，再让编辑器整页跳出来。
    private func openEditor(for id: String) {
        guard !wide else {
            writing = Writing(id: id)
            return
        }
        returnDetent = detent
        detent = .large
        path.append(id)
        Task {
            // 等推入开始了再锁：同一刻锁，表单是跳上去的；晚这一点，它和推入一起长上去。
            try? await Task.sleep(for: .milliseconds(50))
            if !path.isEmpty { editorSettled = true }
        }
    }

    private static let topID = "add-top"

    @ViewBuilder private var emptyHint: some View {
        if filter == .unwritten {
            EmptyStamp(glyph: "checkmark", title: "最近的照片都写过了", stamped: true)
        } else {
            EmptyStamp(glyph: "empty.photo", title: "照片库是空的")
        }
    }

    // MARK: 筛选

    private var filterBar: some View {
        HStack(alignment: .center) {
            TicketSegmented(options: Filter.allCases, selection: $filter.animation(.snappy), title: \.title)
            Spacer()
            if loaded {
                Text("\(filteredPhotos.count) 张")
                    .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
            }
        }
        .padding(.horizontal, Metrics.page)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    // MARK: 横条：最近的照片，按原比例

    private var strip: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
                ForEach(Array(filteredPhotos.prefix(24))) { item in
                    stripCard(item)
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $stripAnchor, anchor: .leading)
        .contentMargins(.horizontal, Metrics.page, for: .scrollContent)
        .scrollIndicators(.hidden)
        .frame(height: 156)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("最近照片"))
    }

    private func stripCard(_ item: PhotoItem) -> some View {
        let hasDiary = store.entry(item.id) != nil
        let height = Self.stripHeight
        let width = (height * item.ratio).rounded()
        return Button { openEditor(for: item.id) } label: {
            Color.tile
                .overlay {
                    AssetImage(id: item.id, pointSize: CGSize(width: width, height: height))
                }
                .frame(width: width, height: height)
                .overlay(alignment: .topLeading) {
                    if let date = item.date {
                        stripDate(date)
                            .font(.caption2.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(.black.opacity(0.34), in: .capsule)
                            .padding(7)
                            .accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if hasDiary { diaryBadge.padding(7) }
                }
                .editorialPhotoFrame(cornerRadius: Metrics.Radius.photo, shadow: true)
        }
        .buttonStyle(.press)
        .accessibilityLabel(cellLabel(item.id, hasDiary: hasDiary))
    }

    private func stripDate(_ date: Date) -> Text {
        if Calendar.diary.isDateInToday(date) { return Text("今天") }
        if Calendar.diary.isDateInYesterday(date) { return Text("昨天") }
        return Text(verbatim: DiaryDates.short(DayStamp(date)))
    }

    /// 写过的照片盖一枚小日，和日历一致。
    private var diaryBadge: some View { WrittenSun() }

    // MARK: 快捷入口：拍照 · 相册 · 展开 / 收起

    private var quickActions: some View {
        HStack(spacing: 10) {
            actionTile(String(localized: "拍照", bundle: .app, locale: .app), image: "glyph.camera") {
                // 没有相机时只有弹窗那一下 error，不叠两次。
                if startCamera() { tileTaps += 1 }
            }
            actionTile(String(localized: "相册", bundle: .app, locale: .app), image: "glyph.album") {
                showSystemPicker = true
                tileTaps += 1
            }
            if !onlyLarge {
                actionTile(expanded ? String(localized: "收起", bundle: .app, locale: .app) : String(localized: "展开", bundle: .app, locale: .app),
                           image: expanded ? "glyph.collapse" : "glyph.photos") {
                    withAnimation(.drawer) { detent = expanded ? Self.halfDetent : .large }
                    tileTaps += 1
                }
            }
        }
        .padding(.horizontal, Metrics.page)
        .padding(.top, 14)
        .padding(.bottom, 18)
    }

    private func actionTile(_ title: String, image: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(image)
                    .font(.system(size: 26, weight: .medium))
                    .glyphTones()
                    .frame(height: 32)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .galleryCard(cornerRadius: 16)
        }
        .buttonStyle(.press)
    }

    // MARK: 照片墙：按日期分组

    private var grid: some View {
        ForEach(sections, id: \.title) { section in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(section.title)
                    .font(.diary(17, bold: true, relativeTo: .headline))
                    .foregroundStyle(Color.ink)
                Text("\(section.items.count) 张")
                    .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
            }
            .padding(.horizontal, Metrics.page)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(section.items, id: \.self) { id in
                    cell(id)
                }
            }
            .padding(.horizontal, Metrics.page)
            .padding(.bottom, 24)
        }
    }

    private func cell(_ id: String) -> some View {
        let hasDiary = store.entry(id) != nil
        return Button { openEditor(for: id) } label: {
            Color.tile
                .aspectRatio(1, contentMode: .fit)
                .overlay { AssetImage(id: id) }
                .overlay(alignment: .bottomLeading) {
                    if hasDiary { diaryBadge.padding(5) }
                }
                .editorialPhotoFrame(cornerRadius: Metrics.Radius.photo, shadow: false)
        }
        .buttonStyle(.press)
        .matchedTransitionSource(id: id, in: zoom)
        .accessibilityLabel(cellLabel(id, hasDiary: hasDiary))
        .id("grid:\(id)")
        .onScrollVisibilityChange(threshold: 0.5) { visible in
            if visible { visibleGrid.insert(id) } else { visibleGrid.remove(id) }
        }
    }

    private func cellLabel(_ id: String, hasDiary: Bool) -> Text {
        guard let date = dates[id] else { return hasDiary ? Text("已写日记的照片") : Text("还没写日记的照片") }
        let when = DiaryDates.dayAndTime(date)
        return hasDiary ? Text("已写日记的照片，\(when)") : Text("还没写日记的照片，\(when)")
    }

    // MARK: 拍照、相册

    /// 拍好的照片先存进照片库（日记写在照片说明里，照片得在库里），再打开编辑器。
    private func savePhoto(_ image: UIImage) {
        Task {
            do {
                guard let newID = try await Self.saveCapturedPhoto(image) else {
                    failure = .saveFailed
                    return
                }
                AssetImages.shared.warm(ids: [newID])
                await reload()
                openEditor(for: newID)
            } catch {
                Log.images.error("保存拍摄的照片失败：\(error, privacy: .public)")
                failure = .saveFailed
            }
        }
    }

    /// 照片库在自己的队列上跑 changeBlock：闭包是 @Sendable，不碰任何主线程上的状态。
    @concurrent
    nonisolated static func saveCapturedPhoto(_ image: UIImage) async throws -> String? {
        let created = Mutex<String?>(nil)
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
            let id = request.placeholderForCreatedAsset?.localIdentifier
            created.withLock { $0 = id }
        }
        return created.withLock { $0 }
    }

    private func openPicked(_ id: String) {
        Task {
            // 有限访问时系统相册里能选到照片日记看不到的照片：拿不到就说清楚，不进空编辑器。
            let found = await Task.detached(priority: .userInitiated) { Self.creationDate(of: id) }.value
            guard let found else {
                failure = .unavailable
                return
            }
            if let date = found { dates[id] = date }
            AssetImages.shared.warm(ids: [id])
            openEditor(for: id)
        }
    }

    /// 照片日记看得到这张照片时回传它的拍摄日期（可能没有）；看不到回传 nil。
    nonisolated private static func creationDate(of id: String) -> Date?? {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = LibraryScanner.sourceTypes
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: options).firstObject else { return nil }
        return .some(asset.creationDate)
    }

    // MARK: 读照片（后台）

    /// `day`：照片多到最近的 6000 张够不着那天时，把那天的补在后面。
    private func reload(including day: DayStamp? = nil) async {
        let fetched = await Task.detached(priority: .userInitiated) {
            var photos = Self.fetchPhotos(limit: Self.limit)
            if let day, photos.count >= Self.limit, let last = photos.last?.date, last >= DayPhotos.range(of: day).upperBound {
                photos += Self.fetchPhotos(limit: Self.limit, on: day)
            }
            return photos
        }.value
        photos = fetched
        dates = Dictionary(fetched.compactMap { p in p.date.map { (p.id, $0) } }, uniquingKeysWith: { a, _ in a })
        rebuildSections()
        AssetImages.shared.warm(ids: Array(fetched.prefix(60).map(\.id)))
    }

    /// 最近的照片，给了 `day` 就只取那一天的。新的在前。
    nonisolated private static func fetchPhotos(limit: Int, on day: DayStamp? = nil) -> [PhotoItem] {
        let options = PHFetchOptions()
        if let day {
            let range = DayPhotos.range(of: day)
            options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@", range.lowerBound as NSDate, range.upperBound as NSDate)
        }
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.includeAssetSourceTypes = LibraryScanner.sourceTypes
        options.fetchLimit = limit
        let result = PHAsset.fetchAssets(with: options)
        var out: [PhotoItem] = []
        out.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            let raw = asset.pixelHeight > 0 ? CGFloat(asset.pixelWidth) / CGFloat(asset.pixelHeight) : 1.0
            out.append(PhotoItem(id: asset.localIdentifier, date: asset.creationDate, ratio: min(max(raw, 0.78), 1.42)))
        }
        return out
    }

    // MARK: 分组：今天 / 昨天 / 本周早些时候 / 本月早些时候 / 按月

    private struct Section {
        var title: String
        var items: [String]
    }

    private func rebuildSections() {
        let visible = filter == .unwritten ? photos.filter { store.entry($0.id) == nil } : photos
        filteredPhotos = visible

        let cal = Calendar.diary
        let now = Date.now
        let startOfToday = cal.startOfDay(for: now)
        let startOfYesterday = cal.date(byAdding: .day, value: -1, to: startOfToday)!
        let startOfWeek = cal.dateInterval(of: .weekOfYear, for: now)!.start
        let startOfMonth = cal.dateInterval(of: .month, for: now)!.start

        let thisYear = cal.component(.year, from: now)

        var out: [Section] = []
        // 分组键先用数字，换组时才格式化标题，避免每张照片都跑一次日期格式化。
        var lastKey = -1
        func add(_ key: Int, _ id: String, _ title: () -> String) {
            if key == lastKey { out[out.count - 1].items.append(id); return }
            out.append(Section(title: title(), items: [id]))
            lastKey = key
        }
        for photo in visible {
            guard let date = photo.date else {
                add(1, photo.id) { String(localized: "没有日期", bundle: .app, locale: .app) }
                continue
            }
            if date >= startOfToday { add(2, photo.id) { String(localized: "今天", bundle: .app, locale: .app) } }
            else if date >= startOfYesterday { add(3, photo.id) { String(localized: "昨天", bundle: .app, locale: .app) } }
            else if date >= startOfWeek { add(4, photo.id) { String(localized: "本周早些时候", bundle: .app, locale: .app) } }
            else if date >= startOfMonth { add(5, photo.id) { String(localized: "本月早些时候", bundle: .app, locale: .app) } }
            else {
                let c = cal.dateComponents([.year, .month], from: date)
                let year = c.year ?? 0
                add(100 + year * 12 + (c.month ?? 0), photo.id) {
                    year == thisYear ? DiaryDates.monthName(date) : DiaryDates.yearMonth(date)
                }
            }
        }
        sections = out
    }
}

// MARK: - 系统相机

/// 系统相机（UIImagePickerController 的 .camera 只能全屏弹出）。拍完回传照片，取消回传 nil。
private struct CameraCaptureSheet: UIViewControllerRepresentable {
    let onFinish: @MainActor (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    nonisolated final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate, @unchecked Sendable {
        private let onFinish: @MainActor (UIImage?) -> Void
        init(onFinish: @escaping @MainActor (UIImage?) -> Void) { self.onFinish = onFinish }

        // 代理回调不保证在主线程：nonisolated，拿到照片后再回主线程。
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage
            Task { @MainActor in self.onFinish(image) }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            Task { @MainActor in self.onFinish(nil) }
        }
    }
}

// MARK: - 系统相册选择器

/// 系统照片选择器，选一张，回传它在照片库里的 id。取消和“选了但拿不到 id”分开：后者要告诉用户。
private struct SystemPhotoLibraryPicker: UIViewControllerRepresentable {
    enum Result: Sendable { case cancelled, picked(String), noIdentifier }
    let onFinish: @MainActor (Result) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = 1
        config.filter = .any(of: [.images, .livePhotos, .videos])
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: PHPickerViewController, context: Context) {}

    nonisolated final class Coordinator: NSObject, PHPickerViewControllerDelegate, @unchecked Sendable {
        private let onFinish: @MainActor (Result) -> Void
        init(onFinish: @escaping @MainActor (Result) -> Void) { self.onFinish = onFinish }

        // 代理回调在 XPC 队列上：整个类 nonisolated，取出 id 后再回主线程。
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            let result: Result = results.isEmpty ? .cancelled : results.first?.assetIdentifier.map { .picked($0) } ?? .noIdentifier
            Task { @MainActor in self.onFinish(result) }
        }
    }
}
