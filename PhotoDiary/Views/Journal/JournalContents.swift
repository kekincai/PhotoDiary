import SealKit
import SwiftUI
import Photos
import MapKit

// MARK: 列表

/// 按照片拍摄月份翻阅：每月第一篇是开篇，其余收成一行一行（见 MonthSpread）。
/// 写作统计留在回顾，往年的照片从回顾进入；这里只有日记本身。
struct ListContent: View {
    /// 滚动视图的可见大小：宽度定版面，开篇照片最多占高度的 48%。
    let viewport: CGSize
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.displayScale) private var scale

    private var width: CGFloat { viewport.width }
    private var layout: SpreadLayout { SpreadLayout(width: width, viewportHeight: viewport.height) }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if store.isLimited {
                LimitedAccessBanner().padding(.horizontal, Metrics.page).padding(.top, 12)
            }
            // 第一次读取照片库的整个过程都显示进度；读到的日记接在下面先显示出来。
            if store.isFirstScan && !store.diaries.isEmpty {
                FirstScanView(placeholders: false)
            }
            if store.diaries.isEmpty {
                emptyState
            }
            if width > 0 {
                ForEach(Array(store.months.enumerated()), id: \.element.id) { index, month in
                    MonthSpread(month: month, layout: layout, isFirst: index == 0, onAppear: prefetch(after:))
                }
            }
        }
    }

    /// 一篇出现时，让后面几篇的照片先解好：开篇按它在版面上的实际大小，余篇按缩略图。
    /// 尺寸要和 AssetImage 请求的一模一样，否则命中不了缓存。
    private func prefetch(after entry: DiaryEntry) {
        guard width > 0 else { return }
        let next = store.entries(after: entry.id, count: 6)
        guard !next.isEmpty else { return }
        let leads = Set(store.months.compactMap { $0.entries.first?.id })
        let thumb = AssetImages.pixelSize(points: CGSize(width: SpreadLayout.thumb, height: SpreadLayout.thumb), scale: scale)
        AssetImages.shared.startCaching(ids: next.filter { !leads.contains($0.id) }.map(\.id), pixelSize: thumb)
        for lead in next where leads.contains(lead.id) {
            AssetImages.shared.startCaching(ids: [lead.id], pixelSize: AssetImages.pixelSize(points: layout.leadPhotoSize(for: lead), scale: scale))
        }
    }

    @ViewBuilder private var emptyState: some View {
        if !store.hasSynced && store.diaries.isEmpty {
            FirstScanView()
        } else {
            EmptyStamp(glyph: "journal", title: "还没有写过说明的照片",
                       action: ("从照片开始", { router.showAddFromPhotos = true }))
        }
    }
}

/// 第一次读取照片库时：进度卡片 + 闪动的占位卡片，读到的日记会直接替换掉占位。
struct FirstScanView: View {
    var placeholders = true
    @Environment(DiaryStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            progressCard
                .padding(.horizontal, Metrics.page)
            if placeholders { SpreadPlaceholder() }
        }
        .padding(.top, 16)
    }

    private var progress: (done: Int, total: Int)? {
        if case .scanning(let done, let total) = store.syncState, total > 0 { return (done, total) }
        return nil
    }

    /// 印随读取进度从上到下显出来，直接画在卡片上（透明底）。
    private var progressCard: some View {
        let fraction = progress.map { Double($0.done) / Double(max($0.total, 1)) } ?? 0
        return HStack(alignment: .top, spacing: Metrics.Spacing.l) {
            SealMark(width: 64, style: SealInk.Style(tone: colorScheme == .dark ? .dark : .light), reveal: fraction)
                .animation(.easeOut(duration: 0.6), value: fraction)
                .padding(4)
            VStack(alignment: .leading, spacing: 6) {
                Text("正在读取照片说明")
                    .font(.headline)
                    .foregroundStyle(Color.ink)
                Group {
                    if let progress {
                        Text("已读 \(progress.done) / \(progress.total) 张 · 找到 \(store.diaries.count) 篇")
                    } else {
                        Text("正在打开照片库…")
                    }
                }
                .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .contentTransition(.numericText())
                .animation(.snappy, value: progress?.done)
                ProgressView(value: progress.map { Double($0.done) / Double($0.total) } ?? 0)
                    .tint(Color.ink)
                    .padding(.top, 4)
                    .animation(.snappy, value: progress?.done)
            }
        }
        .padding(Metrics.Spacing.l)
        .galleryCard(cornerRadius: Metrics.Radius.hero)
        .accessibilityElement(children: .combine)
    }
}

/// 月份标题，像书里的章节：衬线粗体月份和年份，中间一条细线拉到右边的篇数。
struct MonthHeading: View {
    let date: Date
    var count: Int? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            // 辅助功能大字号时一行放不下：篇数换到下一行，年份不拆开，不画细线。
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    title
                    countText
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    // 月份名不让给细线：不固定的话，“December”这样长的名字会被挤成两行。
                    title
                        .fixedSize()
                    Rectangle()
                        .fill(Color.hairline)
                        .frame(height: 0.5)
                        .accessibilityHidden(true)
                    countText
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(DiaryDates.monthName(date))
                .font(.diary(24, bold: true, relativeTo: .title2))
                .foregroundStyle(Color.ink)
            Text(DiaryDates.year(date))
                .font(.subheadline.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .fixedSize()
        }
    }

    @ViewBuilder private var countText: some View {
        if let count {
            Text("\(count) 篇")
                .font(.footnote.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .fixedSize()
        }
    }
}

// MARK: 日历

/// 月历的七列怎么排：星期行和格子用同一套，才对得齐。
struct MonthColumns {
    let spacing: CGFloat
    /// 七列左右各留多少。
    let inset: CGFloat

    /// 日记日历的整版邮票：版面的边距加纸边。
    static let sheet = MonthColumns(spacing: 0, inset: Metrics.page + 3)
    /// 选日期的素格子。
    static let plain = MonthColumns(spacing: 2, inset: 4)

    var grid: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: spacing), count: 7) }
}

/// 星期行：吸顶，下方一条细线，所有月份共用。
struct WeekdayHeader: View {
    var columns = MonthColumns.sheet

    var body: some View {
        let names = DiaryDates.weekdaySymbols
        HStack(spacing: columns.spacing) {
            ForEach(Array(names.enumerated()), id: \.offset) { i, name in
                Text(name)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DiaryDates.isWeekend(column: i) ? Color(.tertiaryLabel) : Color.meta)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, columns.inset)
        .padding(.vertical, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(Color.canvas)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.hairline).frame(height: 0.5)
        }
        .accessibilityHidden(true)
    }
}

/// 只列出写过日记的月份（加上本月），写过的日子铺满照片。
/// 点今天（没写）打开“从照片添加”；点过去的空日子，那天有没写的照片才打开，停在那天。
struct CalendarContent: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    /// 点空日子打开了几次“从照片添加”，配触感用。
    @State private var picks = 0
    /// 正在问照片库的那一天：连着点不问两遍。
    @State private var looking: DayStamp?

    var body: some View {
        let today = DayStamp.today
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(store.calendarMonths.enumerated()), id: \.element) { index, first in
                MonthGrid(firstDay: first, today: today) { write(on: $0, today: today) }
                    .padding(.top, index == 0 ? 20 : 30)
            }
        }
        // iPad 上日历不铺满整屏，格子太大反而难看。
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .sensoryFeedback(.selection, trigger: picks)
    }

    private func write(on day: DayStamp, today: DayStamp) {
        if day == today {
            picks += 1
            router.showAddFromPhotos = true
            return
        }
        guard day < today, looking == nil else { return }
        looking = day
        Task {
            let photos = await DayPhotos.unwritten(on: day, store: store)
            looking = nil
            // 等回答的工夫去了别处就算了。
            guard !photos.isEmpty, router.tab == .journal, router.isAtRoot, !router.showAddFromPhotos else { return }
            picks += 1
            router.addFromPhotos(on: day)
        }
    }
}

/// 一个月：标题（有日记时带篇数）+ 七列格子，月初前面空出一周起始日之前的格子。日记的日历和选日期的日历共用。
struct MonthFrame<Cell: View>: View {
    let firstDay: Date
    /// 日记的日历是一整版邮票：纸上打着齿孔，写过的日子各是一枚票。选日期的日历不是。
    var sheet = false
    @ViewBuilder let cell: (DayStamp) -> Cell
    @Environment(DiaryStore.self) private var store

    var body: some View {
        let cal = Calendar.diary
        let leading = cal.leadingBlanks(before: firstDay)
        let count = cal.range(of: .day, in: .month, for: firstDay)?.count ?? 30
        let days = (1...count).map { DayStamp(cal.date(byAdding: .day, value: $0 - 1, to: firstDay)!) }
        let total = days.reduce(0) { $0 + store.entries(on: $1).count }

        VStack(alignment: .leading, spacing: 12) {
            // 月份标题跟刊头“日记”和它下面的细线同一条左右边（文字边距，不是卡片边距）。
            MonthHeading(date: firstDay, count: total == 0 ? nil : total)
                .padding(.horizontal, Metrics.text)
            if sheet {
                LazyVGrid(columns: MonthColumns.sheet.grid, spacing: MonthColumns.sheet.spacing) {
                    ForEach(0..<leading, id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit).accessibilityHidden(true) }
                    ForEach(days, id: \.self) { day in cell(day) }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .overlay { PerforationLines(columns: 7, rows: (leading + count + 6) / 7) }
                .padding([.horizontal, .top], 7)
                .padding(.bottom, 18)
                // 版铭：整版邮票的纸边上印着一行极小的字。
                .overlay(alignment: .bottomLeading) {
                    Text(DiaryDates.year(firstDay))
                        .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.meta)
                        .padding(.leading, 11)
                        .padding(.bottom, 6)
                        .accessibilityHidden(true)
                }
                .background(Color.paperCard, in: StampEdge(radius: 3.5))
                .compositingGroup()
                .shadow(color: Color.ink.opacity(0.08), radius: 6, y: 2)
                .padding(.horizontal, Metrics.page - 4)
            } else {
            LazyVGrid(columns: MonthColumns.plain.grid, spacing: MonthColumns.plain.spacing) {
                ForEach(0..<leading, id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit).accessibilityHidden(true) }
                ForEach(days, id: \.self) { day in cell(day) }
            }
            // 七列的格子不能变宽：日期字号封顶，读不清的靠 VoiceOver 和大字查看。
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, MonthColumns.plain.inset)
            }
        }
    }
}

private struct MonthGrid: View {
    let firstDay: Date
    let today: DayStamp
    /// 点了还没写过的日子。
    let write: (DayStamp) -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand
    @Environment(\.zoomNamespace) private var namespace

    var body: some View {
        MonthFrame(firstDay: firstDay, sheet: true) { day in
            cell(day: day, entries: store.entries(on: day))
        }
    }

    /// 只有一篇时连标题一起读；今天的格子前面加“今天”。
    private func cellLabel(day: DayStamp, entries: [DiaryEntry]) -> String {
        let date = DiaryDates.full(day)
        var label = entries.count == 1 && !entries[0].title.isEmpty
            ? String(localized: "\(date)：\(entries[0].title)", bundle: .app, locale: .app)
            : String(localized: "\(date)，\(entries.count) 篇", bundle: .app, locale: .app)
        if day == today { label = String(localized: "今天，\(label)", bundle: .app, locale: .app) }
        return label
    }

    @ViewBuilder
    private func cell(day: DayStamp, entries: [DiaryEntry]) -> some View {
        if let first = entries.first {
            NavigationLink(value: entries.count == 1 ? Route.entry(first.id) : Route.day(day)) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { AssetImage(id: first.id) }
                    // 左上角压一层暗，白色日期在亮天空上也看得清。
                    .overlay {
                        LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .topLeading, endPoint: .center)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .clipShape(.rect(cornerRadius: 2, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        Text("\(day.day)")
                            .font(.caption.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.55), radius: 4)
                            .padding(.leading, 4)
                            .padding(.top, 4)
                    }
                    .overlay(alignment: .bottomLeading) {
                        if entries.count > 1 { CountDot(count: entries.count).padding(3) }
                    }
                    // 今天写过：右下角盖一枚小日，像邮戳。
                    .overlay(alignment: .bottomTrailing) {
                        if SealPlaces.sealsDate(of: first, today: today) { WrittenSun().padding(3) }
                    }
                    .zoomSource(first.id, in: entries.count == 1 ? namespace : nil, cornerRadius: 2)
                    // 票面四周留一圈纸边，齿孔打在纸边上。
                    .padding(4)
            }
            .buttonStyle(.press)
            .modifier(OptionalEntryMenu(entry: entries.count == 1 ? first : nil))
            .accessibilityLabel(cellLabel(day: day, entries: entries))
        } else if day == today {
            // 和照片格子一样先撑出正方形，再把日期放进去；否则整行没有照片时格子会被压扁，两位数被截成“…”。
            Button { write(day) } label: {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        Text("\(day.day)")
                            .font(.body.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(brand, in: .circle)
                    }
            }
            .buttonStyle(.press)
            .accessibilityLabel("今天，\(DiaryDates.full(day))")
            .accessibilityHint(Text("从照片写日记"))
        } else {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Text("\(day.day)")
                        .font(.body.monospacedDigit()).fontDesign(.rounded)
                        .foregroundStyle(day > today ? Color(.tertiaryLabel) : Color.inkSecondary)
                        .fixedSize()
                }
                .contentShape(.rect)
                // 不做成按钮：那天没有照片时点了没有反应，不能看起来、读起来像能点的。
                .onTapGesture { write(day) }
                .accessibilityElement()
                .accessibilityLabel(DiaryDates.full(day))
        }
    }
}

// MARK: 照片

/// 有日记的照片网格：3 列贴边。
struct MediaGridContent: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.zoomNamespace) private var namespace
    @Environment(\.isWide) private var wide
    /// iPhone 3 列；iPad 按宽度自适应，格子 150pt 左右。
    private var columns: [GridItem] {
        wide ? [GridItem(.adaptive(minimum: MediaGridRows.wideCell), spacing: MediaGridRows.spacing)]
             : Array(repeating: GridItem(.flexible(), spacing: MediaGridRows.spacing), count: 3)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: MediaGridRows.spacing) {
            ForEach(store.diaries) { entry in
                NavigationLink(value: Route.entry(entry.id)) {
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay { AssetImage(id: entry.id) }
                        .clipped()
                        .overlay(alignment: .bottomTrailing) {
                            if entry.segments.count > 1 { ParagraphBadge(count: entry.segments.count, compact: true).padding(6) }
                        }
                        .overlay(alignment: .topTrailing) { MediaBadge(kind: entry.mediaKind).padding(6) }
                        .zoomSource(entry.id, in: namespace, cornerRadius: 0)
                }
                .buttonStyle(.press)
                .entryContextMenu(entry)
                .accessibilityLabel(entry.spokenSummary)
            }
        }
    }
}

// MARK: 地图

/// 按照片自带位置显示有日记的照片。离得近的并成一个点（最新那张 + 篇数），点一下放大分开（见 MapClusters）。
struct MapContent: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoomNamespace) private var namespace
    @State private var position: MapCameraPosition = .automatic
    /// 地图当前看到的范围；还没报上来时按全部日记的范围分。
    @State private var visible: MKMapRect?
    @State private var size = CGSize(width: 390, height: 700)
    /// 知道地图有多大了。
    @State private var measured = false
    /// 点过标注、从“在地图上看”来的：镜头归用户，不再自己框。
    @State private var framed = false
    /// 点了几次标注，配触感用。
    @State private var pinTaps = 0

    var body: some View {
        let located = store.diaries.filter { $0.coordinate != nil }
        let clusters = MapClustering.clusters(located, visible: visible ?? MapClustering.initialRect(located),
                                              columns: max(1, size.width / MapClustering.cellPoints))
        Map(position: $position) {
            MapPaper()
            ForEach(clusters) { cluster in
                Annotation(cluster.lead.title, coordinate: cluster.coordinate, anchor: .bottom) {
                    Button { open(cluster) } label: { MapTicket(cluster: cluster, namespace: namespace) }
                        .buttonStyle(.press)
                        .accessibilityLabel(label(cluster))
                }
                .annotationTitles(.hidden)
            }
        }
        .onMapCameraChange(frequency: .onEnd) { context in visible = context.rect }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
            self.size = size
            measured = size.width > 0 && size.height > 0
            frame(located)
        }
        // 日记还在读进来：没动过地图就跟着重新框。
        .onChange(of: located.count) { frame(located) }
        // 长按菜单的“在地图上看”：居中到那一篇。刚换到地图时直接定位，已经在地图上就移过去。
        .onChange(of: router.mapFocus, initial: true) { _, id in
            guard let id else { return }
            router.mapFocus = nil
            guard let entry = store.entry(id), let rect = MapClustering.focusRect(entry) else { return }
            let arriving = visible == nil
            framed = true
            visible = rect
            withAnimation(arriving || reduceMotion ? nil : .move) { position = .rect(rect) }
        }
        .diaryMapStyle()
        .sensoryFeedback(.selection, trigger: pinTaps)
        // 地图铺满屏幕，浮在上面的按钮留在安全区里。
        .ignoresSafeArea()
        // 有标注跑出屏幕了才出现，回到刚打开地图时的范围。
        .overlay(alignment: .topTrailing) {
            if let visible, MapClustering.isAway(located, visible: visible, viewSize: size) {
                MapHomeButton {
                    withAnimation(reduceMotion ? nil : .move) { position = .rect(MapClustering.homeRect(located, viewSize: size)) }
                }
                .transition(.opacity)
            }
        }
        .overlay {
            if located.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image("glyph.place").accessibilityHidden(true)
                    Text("写过说明的照片里，还没有带位置的")
                        .multilineTextAlignment(.center)
                }
                    .font(.footnote)
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, Metrics.page).padding(.vertical, 12)
                    .glassEffect(.regular, in: .capsule)
            }
        }
    }

    /// 开场范围：全部标注，跨了几个大洲、一屏放不下时先看最新那篇一带。
    /// 不用 `.automatic`：它会把铺满世界的那层纸（MapPaper）也算进去，一打开就是整个地球。
    private func frame(_ located: [DiaryEntry]) {
        guard measured, !framed, !position.positionedByUser, !located.isEmpty else { return }
        let rect = MapClustering.homeRect(located, viewSize: size)
        visible = rect
        position = .rect(rect)
    }

    /// 一篇读这一篇；几篇先说篇数，再读看得到的那张。
    private func label(_ cluster: MapCluster) -> String {
        guard cluster.count > 1 else { return cluster.lead.spokenSummary }
        return Spoken.sentences([String(localized: "\(cluster.count) 篇", bundle: .app, locale: .app), cluster.lead.spokenSummary])
    }

    private func open(_ cluster: MapCluster) {
        pinTaps += 1
        switch cluster.action {
        case .open(let id): router.push(.entry(id))
        case .place(let name): router.push(.place(name))
        case .zoom(let rect):
            framed = true
            withAnimation(reduceMotion ? nil : .move) { position = .rect(rect) }
        }
    }
}

/// 地图上的一个点：一枚小票，照片四周一圈纸边，打着齿孔。几篇并在一起是两枚叠着，后面那枚歪一点，右下角是篇数。
///
/// 放大、拖动时几十个点一起重画：齿孔的轮廓只算一次，投影画在纸的填色里（不另起一层离屏渲染），叠在后面的那枚不取照片。
private struct MapTicket: View {
    let cluster: MapCluster
    let namespace: Namespace.ID?

    private static let photo: CGFloat = 46
    private static let border: CGFloat = 3
    private static let side = photo + border * 2
    private static let paper = StampEdge(radius: 1.6).path(in: CGRect(x: 0, y: 0, width: side, height: side))

    var body: some View {
        ZStack {
            if cluster.count > 1 {
                paper
                    .overlay { Color.tile.padding(Self.border) }
                    .rotationEffect(.degrees(6))
            }
            paper
                .overlay {
                    AssetImage(id: cluster.lead.id, pointSize: CGSize(width: Self.photo, height: Self.photo))
                        .frame(width: Self.photo, height: Self.photo)
                }
                .overlay(alignment: .bottomTrailing) {
                    if cluster.count > 1 { CountDot(count: cluster.count).padding(Self.border + 2) }
                }
                .zoomSource(cluster.lead.id, in: opensEntry ? namespace : nil, cornerRadius: 0)
        }
    }

    private var paper: some View {
        Self.paper
            .fill(Color.paperCard.shadow(.drop(color: .black.opacity(0.22), radius: 3, y: 1.5)))
            .frame(width: Self.side, height: Self.side)
    }

    /// 点了直接进详情的才是 zoom 的来源；放大地图、进地点页的不是。
    private var opensEntry: Bool {
        if case .open = cluster.action { true } else { false }
    }
}

// MARK: 某一天

struct DayEntriesView: View {
    let day: DayStamp
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.zoomNamespace) private var namespace
    /// 那天有还没写的照片：空状态下面给“从照片写”。
    @State private var hasPhotos = false

    var body: some View {
        let entries = store.entries(on: day)
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(entries) { entry in
                    NavigationLink(value: Route.entry(entry.id)) {
                        EntryRow(entry: entry, showsSeparator: entry.id != entries.last?.id, side: .time, namespace: namespace)
                    }
                    .buttonStyle(EntryRow.pressStyle)
                    .entryContextMenu(entry)
                }
            }
            .padding(.vertical, 8)
        }
        .background(Color.canvas.ignoresSafeArea())
        // “打开今天的日记”（小组件、快捷指令）在今天还没写时也会到这里。
        .overlay {
            if entries.isEmpty {
                EmptyStamp(glyph: "calendar", title: "这一天还没写日记",
                           action: hasPhotos ? ("从照片写", { router.addFromPhotos(on: day) }) : nil)
            }
        }
        .task(id: entries.isEmpty) {
            guard entries.isEmpty else { hasPhotos = false; return }
            hasPhotos = await !DayPhotos.unwritten(on: day, store: store).isEmpty
        }
        // 系统画的行内标题用不了圆体数字：自己画一份，系统那份留给返回按钮。
        .navigationTitle(DiaryDates.full(day))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(DiaryDates.full(day))
                    .font(.headline.monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }
}

/// 日历格子只有一篇日记时才挂上下文菜单；多篇时点进去是当天的列表。
private struct OptionalEntryMenu: ViewModifier {
    let entry: DiaryEntry?
    func body(content: Content) -> some View {
        if let entry { content.entryContextMenu(entry) } else { content }
    }
}
