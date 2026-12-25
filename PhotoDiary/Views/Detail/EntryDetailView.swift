import SealKit
import SwiftUI
import PhotosUI
import AVKit
import Combine
import UniformTypeIdentifiers

/// 日记详情：一张明信片。照片按原比例完整显示，嵌在贴着邮票、盖着邮戳的纸卡里（Postcard）；顺着时间读完这张照片下写过的每一段，段与段之间是隔了多久和那天的日期；
/// 正文之后是地点和标签胶囊；底部分享和“追加感想”。
/// 不显示拍摄参数、相机、文件大小等照片元信息。
struct EntryDetailView: View {
    let id: String
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Intelligence.self) private var intelligence
    @Environment(\.brand) private var brand
    @Environment(\.zoomNamespace) private var namespace
    /// 没有标签的日记：模型建议的标签，点一下写进说明。
    @State private var suggested: [String] = []
    /// 点了几次建议标签，配触感用。
    @State private var adoptedTags = 0
    @Environment(\.dismiss) private var dismiss
    @State private var showViewer = false
    /// 视频放起来了：角上的邮票和邮戳让开，露出播放器的按钮。
    @State private var videoStarted = false
    /// 点了几次“删除照片…”（见 PhotoDeletion）。
    @State private var askDelete = 0
    @State private var errorMessage: String?
    @State private var pastPhoto = false
    @Namespace private var viewerNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 刚追加的一段（序号）和它渗进纸里的进度：在这页上追加感想、保存回来时，新的那段像墨水一样洇出来。
    @State private var freshSegment: Int?
    @State private var inkProgress: Double = 1
    /// 最后一段在正文里的位置和滚动位置。只在追加保存回来时读一次，不随滚动重绘。
    @State private var landing = LandingGeometry()
    /// 今天写的那一段段尾的小印。刚写好回来时先藏着，等字洇完再盖下去（stamp()）；平时打开直接在那儿。
    @State private var sealWaiting = false
    /// 新写的一篇推进来：明信片邮票上的太阳先在山后，落印时升起来。追加的早就写过了，不重升。
    @State private var sunWaiting = false
    /// 盖下去落定的次数：每次配一下中等触感。
    @State private var sealLanded = 0
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if let entry = store.entry(id) {
                content(entry)
            } else {
                EmptyStamp(glyph: "empty.photo", title: "这张照片已经不在了")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.canvas.ignoresSafeArea())
            }
        }
        .zoomDestination(id, in: namespace)
        // 编辑器的纸纹、保存后墨水洇出的着色器先编好。
        .task {
            await ShaderWarmup.paper()
            await ShaderWarmup.ink()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let entry = store.entry(id) {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(DiaryDates.dayTitle(entry.displayDate))
                            .font(.headline.monospacedDigit()).fontDesign(.rounded)
                            .foregroundStyle(Color.ink)
                        Text(DiaryDates.year(entry.displayDate))
                            .font(.caption.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                            .foregroundStyle(Color.meta)
                    }
                    .opacity(pastPhoto ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: pastPhoto)
                    .accessibilityElement(children: .combine)
                    .accessibilityHidden(!pastPhoto)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("编辑", glyph: "edit") {
                        router.editor = EditorRequest(assetID: id, mode: .edit)
                    }
                    PaperMenuButton(items: { [.action("删除照片…", glyph: "trash", destructive: true) { askDelete += 1 }] }) {
                        GlyphIcon("更多选项", "more")
                    }
                    // 确认挂在“更多”上：从按钮长出来，不在屏幕中间凭空弹出。
                    .modifier(PhotoDeletion(id: id, ask: askDelete, onDeleted: { dismiss() }, onFailure: { errorMessage = $0 }))
                }
            }
        }
        .noteDialog("没有完成", isPresented: .constant(errorMessage != nil), message: Text(errorMessage ?? ""),
                    actions: [.stay("好") { errorMessage = nil }])
        .sensoryFeedback(.error, trigger: errorMessage) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: adoptedTags)
    }

    /// 照片的大小只看它自己的比例和窗口（PostcardLayout），正文短时下面留白。
    /// 明信片从导航栏下面开始，按钮不压在照片上。
    private func content(_ entry: DiaryEntry) -> some View {
        GeometryReader { viewport in
            let ratio = entry.pixelWidth > 0 && entry.pixelHeight > 0 ? entry.aspectRatio : 4 / 3
            let layout = PostcardLayout(viewport: viewport.size, ratio: ratio)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Postcard(entry: entry, layout: layout,
                                 carved: SealPlaces.todaySegment(in: entry.displaySegments, today: .today) == nil,
                                 rise: sunWaiting || router.stampOnArrival == id ? 0 : 1, stamped: !videoStarted) {
                            MediaHeader(entry: entry, size: layout.photo, started: $videoStarted)
                                .onTapGesture { if entry.mediaKind != .video { showViewer = true } }
                                // 点照片看大图：VoiceOver 读成按钮，双击就打开。
                                .modifier(ViewerAction(enabled: entry.mediaKind != .video) { showViewer = true })
                                .matchedTransitionSource(id: "viewer", in: viewerNamespace)
                        }
                        .modifier(PostcardPull())
                        .padding(.top, Self.cardTop)
                        // 正面和背面之间一条细线：左边和正文对齐，右边到头。
                        Rectangle()
                            .fill(Color.ink.opacity(0.12))
                            .frame(height: 0.5)
                            .padding(.leading, max(Metrics.reading, (viewport.size.width - Self.articleWidth) / 2))
                            .padding(.top, 24)
                            .accessibilityHidden(true)
                        article(entry)
                            .padding(.bottom, 28)
                    }
                    .coordinateSpace(.named(LandingGeometry.space))
                }
                .onScrollGeometryChange(for: Bool.self) { geo in
                    geo.contentOffset.y + geo.contentInsets.top > Self.cardTop + layout.card.height - 60
                } action: { _, past in
                    pastPhoto = past
                }
                .onScrollGeometryChange(for: LandingGeometry.Viewport.self) { geo in
                    LandingGeometry.Viewport(top: geo.contentOffset.y + geo.contentInsets.top,
                                             bottom: geo.contentOffset.y + geo.containerSize.height - geo.contentInsets.bottom)
                } action: { _, viewport in
                    landing.viewport = viewport
                }
                .onChange(of: router.appendLanding, initial: true) { _, signal in
                    guard let signal, signal.assetID == id else { return }
                    router.appendLanding = nil
                    sealWaiting = true
                    land(entry: entry, proxy: proxy)
                }
            }
        }
        // 新写一篇（或从选图追加）保存后推进来：等推入的转场走完，今天那枚印盖下去。
        .onChange(of: router.stampOnArrival, initial: true) { _, arrival in
            guard arrival == id else { return }
            router.stampOnArrival = nil
            sealWaiting = true
            sunWaiting = true
            stamp(after: .milliseconds(reduceMotion ? 150 : 550))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: sealLanded)
        .background(Color.canvas)
        .safeAreaInset(edge: .bottom) { bottomBar(entry) }
        .fullScreenCover(isPresented: $showViewer) {
            PhotoViewer(id: entry.id)
                .navigationTransition(.zoom(sourceID: "viewer", in: viewerNamespace))
        }
    }

    /// 追加感想保存回来：等表单收回、新的一段排好，新段第一行不在眼前才滚过去，然后洇一次墨。
    /// 减少动态效果时直接定位，字立刻就在。
    private func land(entry: DiaryEntry, proxy: ScrollViewProxy) {
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 80 : 420))
            guard let current = store.entry(id) else { return }
            let last = current.displaySegments.count - 1
            guard last >= 0 else { sealWaiting = false; return }
            let anchor = landing.segment.flatMap { segment in
                AppendScroll.anchor(segmentTop: segment.minY, segmentHeight: segment.height,
                                    visibleTop: landing.viewport.top, visibleBottom: landing.viewport.bottom)
            }
            if let anchor {
                withAnimation(reduceMotion ? nil : .move) { proxy.scrollTo(Self.segmentID(last), anchor: anchor) }
            }
            guard !reduceMotion, last > 0 else { stamp(after: .zero); return }
            freshSegment = last
            inkProgress = 0
            withAnimation(.easeOut(duration: 1.1).delay(anchor == nil ? 0 : 0.3)) { inkProgress = 1 } completion: {
                freshSegment = nil
                stamp(after: .zero)
            }
        }
    }

    /// 今天那枚小印盖下去：从 1.25 倍、透明落到 1 倍，0.16 s，落定时中等触感。减少动态效果时只淡入。
    private func stamp(after delay: Duration) {
        Task {
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard sealWaiting else { return }
            // 没有今天写的段（例如说明被别处改了）就不盖，也不震。
            guard let entry = store.entry(id), SealPlaces.todaySegment(in: entry.displaySegments, today: .today) != nil else {
                sealWaiting = false
                sunWaiting = false
                return
            }
            withAnimation(reduceMotion ? nil : .move) { sunWaiting = false }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeIn(duration: 0.16)) {
                sealWaiting = false
            } completion: {
                sealLanded += 1
            }
        }
    }

    /// 正文最宽多少；宽屏上居中。
    private static let articleWidth: CGFloat = 720
    /// 明信片离导航栏多远。
    private static let cardTop: CGFloat = 8

    private static func segmentID(_ index: Int) -> String { "segment-\(index)" }

    private func article(_ entry: DiaryEntry) -> some View {
        let segments = entry.displaySegments
        let sealed = SealPlaces.todaySegment(in: segments, today: .today)
        return VStack(alignment: .leading, spacing: 0) {
            // 第一段是今天写的、拍和写是同一天（不注明“写于”）：印盖在页头的日期上。
            Text(DiaryDates.fullWithWeekday(entry.displayDate))
                .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .modifier(RidingSeal(seal: sealed == 0 && !Self.notesWrittenDay(segments[0], of: entry) ? todaySeal : nil))
            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                VStack(alignment: .leading, spacing: 0) {
                    if index == 0 {
                        firstSegment(segment, of: entry, sealed: sealed == 0)
                    } else {
                        // 后来又贴了一张：段前一小排齿孔，和月份之间撕开的那排是同一种。
                        PerforationLines(columns: 1, rows: 2)
                            .frame(width: 64, height: 4)
                            .padding(.top, 26)
                            .padding(.bottom, 12)
                        VStack(alignment: .leading, spacing: 10) {
                            if let day = segment.date {
                                let gap = DiaryDates.gap(from: segments[index - 1].date, to: day)
                                SegmentDateLine(primary: gap.relative, secondary: gap.date)
                                    .modifier(RidingSeal(seal: index == sealed ? todaySeal : nil))
                            } else {
                                SegmentDateLine(primary: String(localized: "未注明日期", bundle: .app, locale: .app))
                            }
                            DiaryText(text: segment.text, size: 18.5)
                                .lineSpacing(11)
                                .inkIn(index == freshSegment ? inkProgress : 1, lineHeight: 18.5 * 1.4 + 11)
                        }
                    }
                }
                // 印对旁白隐藏，不多一个要滑过的焦点；标识挂在今天写的这一段上（界面测试找 seal-today）。
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(index == sealed ? "seal-today" : "")
                .id(Self.segmentID(index))
                .modifier(TrackLastSegment(isLast: index == segments.count - 1, landing: landing))
            }
            chips(entry)
            suggestedTags(entry)
        }
        .textSelection(.enabled)
        .frame(maxWidth: Self.articleWidth, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Metrics.reading)
        .padding(.top, 20)
    }

    /// 今天写的那一段落定了：一枚小印跟在这一段的日期行后面（见 RidingSeal）。
    private var todaySeal: AnyView {
        // 通知还没被接过去的那一帧也先藏着，免得闪一下再盖。
        let waiting = sealWaiting || router.stampOnArrival == id || router.appendLanding?.assetID == id
        return AnyView(SealMark(width: RidingSeal.width, style: SealInk.Style(tone: colorScheme == .dark ? .dark : .light))
            .scaleEffect(waiting && !reduceMotion ? 1.25 : 1)
            .opacity(waiting ? 0 : 1))
    }

    /// 第一段注明“写于…”：写的日子和拍的日子不同。
    private static func notesWrittenDay(_ segment: DiarySegment, of entry: DiaryEntry) -> Bool {
        segment.date.map { $0 != entry.day } ?? false
    }

    /// 第一次写的：第一句稍大，余文接着读，不重复第一句。写的日子和拍的日子不同时，才注明写于哪天。
    @ViewBuilder
    private func firstSegment(_ segment: DiarySegment, of entry: DiaryEntry, sealed: Bool) -> some View {
        let split = CaptionFormat.splitTitle(segment.text)
        VStack(alignment: .leading, spacing: 0) {
            if !split.title.isEmpty {
                DiaryText(text: split.title, size: 24, bold: true)
                    .lineSpacing(8)
                    .padding(.top, 10)
                    .accessibilityAddTraits(.isHeader)
            }
            if !split.rest.isEmpty {
                DiaryText(text: split.rest, size: 18.5)
                    .lineSpacing(11)
                    .padding(.top, 12)
            }
            if let written = segment.date, written != entry.day {
                // 第一段是今天写的（拍的是以前的照片）：印盖在这一行上。
                Text("写于 \(DiaryDates.full(written))")
                    .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                    .modifier(RidingSeal(seal: sealed ? todaySeal : nil))
                    .padding(.top, 10)
            }
        }
    }

    /// 地点（纸面底）和标签（主题色浅底）胶囊。
    @ViewBuilder
    private func chips(_ entry: DiaryEntry) -> some View {
        if entry.placeName != nil || !entry.tags.isEmpty {
            FlowLayout(spacing: 8) {
                if let place = entry.placeName {
                    // 点地点看同一地点的其他日记（只有一篇时不跳转）。
                    Button { router.push(.place(place)) } label: {
                        Chip(height: 34, fill: Color.paperCard, border: Color.rim) {
                            Image("glyph.place").font(.footnote.weight(.semibold))
                            Text(place)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ink)
                    }
                    .buttonStyle(.press)
                    .disabled(store.entries(at: place).count < 2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Spoken.place(place))
                    .accessibilityAddTraits(store.entries(at: place).count < 2 ? [] : .isButton)
                }
                ForEach(entry.tags, id: \.self) { tag in
                    Button { router.push(.tag(tag)) } label: {
                        Chip(height: 34, fill: brand.soft(), border: brand.opacity(0.22)) {
                            Text("#\(tag)#")
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(brand)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(Spoken.tag(tag))
                }
            }
            .padding(.top, 32)
        }
    }

    /// 还没有标签时，模型按正文建议几个：浅底胶囊（待确认态），前面一枚 Apple Intelligence 标记。点一下写进说明。
    @ViewBuilder
    private func suggestedTags(_ entry: DiaryEntry) -> some View {
        let wanted = intelligence.isEnabled && entry.tags.isEmpty
        FlowLayout(spacing: 8) {
            if wanted, !suggested.isEmpty {
                IntelligenceMark()
                    .frame(height: 34)
                ForEach(suggested, id: \.self) { tag in
                    Button { accept(tag) } label: {
                        Chip(height: 34, fill: brand.soft(), border: brand.opacity(0.25)) {
                            Text("#\(tag)#")
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(brand)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(Spoken.tag(tag))
                    .accessibilityHint(Text("加上这个标签"))
                }
            }
        }
        .padding(.top, wanted && !suggested.isEmpty ? (entry.placeName == nil ? 32 : 8) : 0)
        .animation(.drawer, value: suggested)
        .task(id: wanted ? entry.caption : "") {
            guard wanted else { suggested = []; return }
            let tags = await intelligence.engine.suggestTags(for: entry.caption, existing: store.allTags)
            guard !Task.isCancelled else { return }
            suggested = tags
        }
    }

    private func accept(_ tag: String) {
        suggested.removeAll { $0 == tag }
        adoptedTags += 1
        Task {
            do {
                try await store.addTag(tag, to: id)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// 左边分享，右边主题色“追加感想”。
    private func bottomBar(_ entry: DiaryEntry) -> some View {
        HStack {
            // 分享一张图：照片和日记排在一起。
            let shared = SharedDiary(entry: entry, brand: brand, store: store)
            ShareLink(item: shared, preview: SharePreview(entry.title, image: shared)) {
                Group {
                    // 图还在排（照片可能要从 iCloud 下载）：转着，不像卡住了。
                    if ShareProgress.shared.isRendering(entry.id) {
                        InkSpinner(.small)
                    } else {
                        Image("glyph.share")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Color.ink)
                    }
                }
                .frame(width: 52, height: 52)
                .contentShape(.circle)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("分享")
            .largeContent(String(localized: "分享", bundle: .app, locale: .app), image: "glyph.share")

            Spacer()

            Button {
                router.editor = EditorRequest(assetID: entry.id, mode: .append, zoomSource: EditorRequest.appendButton(entry.id),
                                              landsInDetail: true)
            } label: {
                // 短册是竖长的：比字大一档，加号才看得清，和字的分量也相称。
                HStack(spacing: 7) {
                    Image("glyph.append")
                        .font(.title2.weight(.semibold))
                        .accessibilityHidden(true)
                    Text("追加感想")
                        .font(.callout.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.leading, 16)
                .padding(.trailing, 24)
                .frame(minHeight: 52)
                .contentShape(.capsule)
            }
            .buttonStyle(.press)
            .glassEffect(.regular.tint(brand).interactive(), in: .capsule)
            .zoomSource(EditorRequest.appendButton(entry.id), in: namespace, cornerRadius: 26)
            .largeContent(String(localized: "追加感想", bundle: .app, locale: .app), image: "glyph.append")
        }
        .padding(.horizontal, Metrics.page)
        .padding(.bottom, 4)
        // 浮在正文上，最多长到辅助功能第一档；再大的长按看大字。
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .background(alignment: .bottom) {
            BottomFade(height: 130).ignoresSafeArea(edges: .bottom)
        }
    }
}

/// 落定的印：一轮小太阳跟在日期那行字的后面，隔一个字距，不压字。不占行高、不挤别的内容。
private struct RidingSeal: ViewModifier {
    let seal: AnyView?
    static let width: CGFloat = 24

    func body(content: Content) -> some View {
        content.overlay(alignment: .trailing) {
            if let seal {
                seal
                    .frame(width: Self.width, height: Self.width)
                    .offset(x: Self.width + 7)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// 照片可以点开看大图：给辅助功能加上按钮的身份和默认操作。
private struct ViewerAction: ViewModifier {
    let enabled: Bool
    let open: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(Text("全屏查看"))
                .accessibilityAction(.default, open)
        } else {
            content
        }
    }
}

// MARK: 照片 / 实况照片 / 视频

private struct MediaHeader: View {
    let entry: DiaryEntry
    /// 照片的大小（PostcardLayout.photo），已经是它自己的比例。
    let size: CGSize
    @Binding var started: Bool
    @State private var player: AVPlayer?

    var body: some View {
        media
            .task(id: entry.id) {
                guard entry.mediaKind == .video, player == nil,
                      let item = await AssetImages.shared.playerItem(for: entry.id) else { return }
                player = AVPlayer(playerItem: item)
            }
            .onReceive(player?.playing ?? Empty().eraseToAnyPublisher()) { if $0 { started = true } }
            // 推入地点、标签页，或者弹出“追加感想”时停下，不让声音在别的页面上继续放。
            .onDisappear { player?.pause() }
            // 照片本身对辅助功能是隐藏的，要在这里自己成为一个元素，否则 VoiceOver 摸不到它、也就点不开大图。
            // 视频保留播放器自己的控件。
            .accessibilityElement(children: entry.mediaKind == .video ? .contain : .ignore)
            .accessibilityLabel(entry.mediaKind == .video ? Text("视频") : Text("照片"))
            .accessibilityAddTraits(.isImage)
    }

    @ViewBuilder
    private var media: some View {
        Group {
            switch entry.mediaKind {
            case .video:
                if let player {
                    VideoPlayer(player: player)
                } else {
                    AssetImage(id: entry.id, allowNetwork: true)
                        .overlay { InkSpinner(.large, color: .white) }
                }
            case .livePhoto:
                LivePhotoView(id: entry.id, size: size)
                    .overlay(alignment: .topLeading) {
                        Label("实况", image: "glyph.live")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .glassEffect(.regular, in: .capsule)
                            // 压在照片上：字是白的，玻璃按深色画，亮的照片上也读得出。
                            .environment(\.colorScheme, .dark)
                            .padding(12)
                    }
            case .photo:
                // 头图有大半屏宽：按 1024 封顶的话放大后发糊。
                AssetImage(id: entry.id, allowNetwork: true, maxPixels: AssetImages.largePixels)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

extension AVPlayer {
    /// 在不在放（卡着等缓冲也算）。系统不保证在哪条线程上通知：先切回主线程，再碰主线程隔离的闭包。
    var playing: AnyPublisher<Bool, Never> {
        publisher(for: \.timeControlStatus).receive(on: DispatchQueue.main).map { $0 != .paused }.eraseToAnyPublisher()
    }
}

/// 记下最后一段在正文里的位置（正文坐标，只在排版变化时更新，滚动时不变）。
private struct TrackLastSegment: ViewModifier {
    let isLast: Bool
    let landing: LandingGeometry

    func body(content: Content) -> some View {
        if isLast {
            content.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(LandingGeometry.space)) }) { landing.segment = $0 }
        } else {
            content
        }
    }
}

/// 追加回来时要用的几何信息。是个普通的类：滚动、排版时只记下来，不让详情页跟着重绘。
final class LandingGeometry {
    static let space = "entry-article"
    struct Viewport: Equatable { var top: CGFloat = 0; var bottom: CGFloat = 0 }
    var viewport = Viewport()
    var segment: CGRect?
}

/// 追加保存回来时要不要滚、滚到哪。
enum AppendScroll {
    /// 新段第一行已经在眼前（导航栏下、底部按钮上）就不动，返回 nil。
    /// 否则长段把段首对到上面，短段放在中间偏上，尽量带上前一段的末尾。
    static func anchor(segmentTop: CGFloat, segmentHeight: CGFloat, visibleTop: CGFloat, visibleBottom: CGFloat,
                       firstLine: CGFloat = 64) -> UnitPoint? {
        let span = visibleBottom - visibleTop
        guard span > 0 else { return nil }
        if segmentTop >= visibleTop, segmentTop + firstLine <= visibleBottom { return nil }
        return segmentHeight > span * 0.6 ? UnitPoint(x: 0.5, y: 0.08) : UnitPoint(x: 0.5, y: 0.42)
    }
}

private struct LivePhotoView: UIViewRepresentable {
    let id: String
    let size: CGSize
    @Environment(\.displayScale) private var scale

    func makeUIView(context: Context) -> PHLivePhotoView {
        let view = PHLivePhotoView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }

    /// 同一张照片、同一个尺寸只要一次；尺寸变了（转屏、拉高）重要一次，旧的请求作废，晚回来的不会盖掉新的。
    func updateUIView(_ view: PHLivePhotoView, context: Context) {
        guard size.width > 0 else { return }
        let px = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let coordinator = context.coordinator
        guard coordinator.requested != px else { return }
        coordinator.requested = px
        coordinator.task?.cancel()
        coordinator.task = Task {
            let photo = await AssetImages.shared.livePhoto(for: id, pixelSize: px)
            guard !Task.isCancelled, coordinator.requested == px else { return }
            view.livePhoto = photo
        }
    }

    static func dismantleUIView(_ view: PHLivePhotoView, coordinator: Coordinator) {
        coordinator.task?.cancel()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var requested: CGSize?
        var task: Task<Void, Never>?
    }
}
