import SwiftUI

/// 一年回顾：全屏、左右翻的一叠卡片。封面（年份、篇数）→ 写得最多的月份 → 标签 → 地点 → 挑出来的几篇 → 分享图。
///
/// 这是 App 里唯一“有表演”的地方：每张照片第一次翻到时像拍立得一样显影（DevelopingPhoto）。
/// 翻页是分页滚动视图，全程跟手、可以中途抓回来；点右边下一张、点左边上一张，都不等显影；按住不放，显影停在那一刻；
/// 往下拉，整张跟着手缩小，拉过头松手关掉。
/// “减少动态效果”时不滑动、不显影，卡片之间淡入淡出。
struct YearReviewView: View {
    let review: YearInReview

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: YearCard?
    /// “减少动态效果”时的当前页。
    @State private var index = 0
    @State private var hold = HoldStill()
    @State private var pull = PullDown()
    /// 一页多大：点左边三分之一上一张，其余下一张；卡片上的东西也按它定大小。
    @State private var pageSize = YearPage().size

    private var cards: [YearCard] { YearCard.cards(for: review) }
    private var current: Int {
        reduceMotion ? index : (position.flatMap(cards.firstIndex(of:)) ?? 0)
    }

    var body: some View {
        let cards = cards
        ZStack {
            Color.black.ignoresSafeArea()
            backdrop(cards[min(current, cards.count - 1)])
            if reduceMotion {
                fading(cards)
            } else {
                paging(cards)
            }
        }
        .environment(\.holdsStill, hold.isHeld)
        .gesture(HoldGesture { held in held ? hold.press() : hold.release(at: .now) })
        .overlay(alignment: .top) { dots(count: cards.count) }
        .overlay(alignment: .topTrailing) { closeButton }
        .environment(\.colorScheme, .dark)
        // 圆角按整屏裁：直接 clipShape 只到安全区，四边会露出底下的页面。
        .mask { RoundedRectangle(cornerRadius: pull.distance > 0 ? 36 : 0, style: .continuous).ignoresSafeArea() }
        // 减少动态效果：不跟着缩小、不挪动，只淡一点。
        .scaleEffect(reduceMotion ? 1 : pull.scale, anchor: .top)
        .offset(y: reduceMotion ? 0 : pull.offset)
        .opacity(reduceMotion ? pull.scale : 1)
        .gesture(PullDownGesture(onChange: { pull.distance = $0 }, onEnd: endPull))
        // 系统的 zoom 转场自带的下拉、右滑关闭不用：在封面上往右滑也会把它关掉，松手的界线也不由这里定。
        .interactiveDismissDisabled()
        .presentationBackground(.clear)
        .statusBarHidden()
        .sensoryFeedback(.selection, trigger: current)
        // VoiceOver 的“返回”手势（两指画 Z）关闭。
        .accessibilityAction(.escape) { dismiss() }
    }

    /// 松手：拉过头就关掉，没到就弹回去。
    private func endPull(_ distance: CGFloat) {
        pull.distance = distance
        if pull.closes { dismiss() } else { withAnimation(.drawer) { pull.distance = 0 } }
    }

    // MARK: 翻页

    private func paging(_ cards: [YearCard]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(cards, id: \.self) { card in
                    page(card, active: card == (position ?? cards.first))
                        .containerRelativeFrame(.horizontal)
                        // 翻到一半时略微缩小、变暗，松手后落定。
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(1 - abs(phase.value) * 0.06)
                                .opacity(1 - abs(phase.value) * 0.35)
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $position)
        .scrollIndicators(.hidden)
        .ignoresSafeArea()
    }

    private func fading(_ cards: [YearCard]) -> some View {
        page(cards[index], active: true)
            .id(cards[index])
            .transition(.opacity)
            .gesture(DragGesture(minimumDistance: 24).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if value.translation.width < -40 { go(by: 1) } else if value.translation.width > 40 { go(by: -1) }
            })
            // 没有滚动视图时，VoiceOver（三指轻扫）和切换控制靠这个翻页，不然只能停在封面上。
            .accessibilityScrollAction { edge in
                switch edge {
                case .trailing, .bottom: go(by: 1)
                case .leading, .top: go(by: -1)
                }
            }
    }

    private func page(_ card: YearCard, active: Bool) -> some View {
        YearCardView(card: card, review: review, active: active, page: YearPage(size: pageSize))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { pageSize = $0 }
            .padding(.top, 64)
            .padding(.bottom, 32)
            .contentShape(.rect)
            // 点右边三分之二下一张，左边三分之一上一张（和“快拍”一样）。卡片里的按钮先拿到点按。
            .onTapGesture(coordinateSpace: .local) { location in
                // 按住看了一会儿再松手，不算点。
                guard !hold.swallowsTap(at: .now) else { return }
                go(by: location.x < pageSize.width / 3 ? -1 : 1)
            }
            .accessibilityElement(children: .contain)
    }

    private func go(by step: Int) {
        let cards = cards
        let target = min(max(current + step, 0), cards.count - 1)
        guard target != current else { return }
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.25)) { index = target }
        } else {
            withAnimation(.move) { position = cards[target] }
        }
    }

    // MARK: 顶部：走过几张、关闭

    /// 走过的是日，没走到的是还空着的一点。和卡片一样按整屏居中（iPhone Duo 的安全区右边窄一条）。
    private func dots(count: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Circle()
                    .fill(i <= current ? Color.sun : .white.opacity(0.3))
                    .frame(width: 5, height: 5)
            }
        }
        .animation(.snappy, value: current)
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .padding(.top, 8)
        .ignoresSafeArea(edges: .horizontal)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image("glyph.xmark")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Color.ink)
        }
        // 背后是压暗的照片：纸钮按深色画。
        .buttonStyle(.paperDisc)
        .environment(\.colorScheme, .dark)
        .accessibilityLabel("关闭")
        .accessibilityIdentifier("yearReviewClose")
        .largeContent(String(localized: "关闭", bundle: .app, locale: .app), image: "glyph.xmark")
        .padding(.trailing, Metrics.page)
        .padding(.top, 8)
    }

    /// 背后铺一层这张卡片的照片，虚化压暗：颜色交给照片。
    private func backdrop(_ card: YearCard) -> some View {
        Group {
            if let id = card.photo(in: review) {
                AssetImage(id: id, pointSize: CGSize(width: 48, height: 48))
                    .blur(radius: 40)
                    .overlay(Color.black.opacity(0.5))
                    .id(id)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: card)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 回顾里的一张卡片。
enum YearCard: Hashable {
    case cover, months, tags, places
    case entry(String)
    case share

    /// 有内容的卡片才出现：只写过一个月就不讲“哪个月最多”，没有标签、地点就跳过。
    static func cards(for review: YearInReview) -> [YearCard] {
        var cards: [YearCard] = [.cover]
        if review.activeMonths > 1 { cards.append(.months) }
        if !review.tags.isEmpty { cards.append(.tags) }
        if !review.places.isEmpty { cards.append(.places) }
        cards += review.highlights.map { .entry($0.id) }
        cards.append(.share)
        return cards
    }

    /// 这张卡片的主照片（背景也用它）。
    func photo(in review: YearInReview) -> String? {
        switch self {
        case .cover: review.cover
        case .months: review.highlights.first { $0.day.month == review.busiestMonth }?.id ?? review.cover
        case .tags: review.tags.first?.cover
        case .places: review.places.first?.cover
        case .entry(let id): id
        case .share: review.cover
        }
    }
}

// MARK: 卡片

/// 一页上的东西多大、怎么排：手机上是原样；屏幕大了跟着大，横着的大屏上照片在左、字在右。
nonisolated struct YearPage: Equatable {
    /// 一页里能排东西的地方（已经去掉上面的页点和下面的留白）。
    var size = CGSize(width: 390, height: 700)

    /// 横着的大屏。
    var wide: Bool { size.width > size.height && size.width >= 900 }
    /// 手机上是 1。竖着按宽和高里紧的那边放大，到一倍半为止；横着的大屏高度有限，照片和字并排，可以再大一些。
    var k: CGFloat {
        wide ? min(max(size.height / 420, 1), 1.8) : min(max(min(size.width / 390, size.height / 720), 1), 1.5)
    }
    /// 字跟着大一档。
    var large: Bool { k >= 1.3 }
    /// 封面那枚票、拍立得多宽。
    var stamp: CGFloat { (260 * min(k, 1.6)).rounded() }
    var polaroid: CGFloat { (200 * k).rounded() }
    /// 字那一栏最宽多少；并排时照片和字隔多远。
    var column: CGFloat { (360 * min(k, 1.25)).rounded() }
    var gutter: CGFloat { (40 * k).rounded() }

    var title: Font { large ? .largeTitle.weight(.semibold) : .title2.weight(.semibold) }
    var row: Font { large ? .title3.weight(.semibold) : .headline }
    var count: Font { large ? .body.monospacedDigit() : .subheadline.monospacedDigit() }
}

private struct YearCardView: View {
    let card: YearCard
    let review: YearInReview
    let active: Bool
    let page: YearPage

    var body: some View {
        switch card {
        case .cover:
            // 和回顾页那枚是同一枚票：年份、篇数都印在它自己的纸边上。
            YearStamp(review: review, width: page.stamp) { id, size in DevelopingPhoto(id: id, active: active, pointSize: size) }
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                .rotationEffect(.degrees(-4))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("yearReviewCover")
        case .months:
            MonthsCard(review: review, active: active, page: page)
        case .tags:
            RankedCard(title: String(localized: "标签", bundle: .app, locale: .app), items: review.tags,
                       isTag: true, active: active, page: page)
        case .places:
            RankedCard(title: String(localized: "地点", bundle: .app, locale: .app), items: review.places,
                       isTag: false, active: active, page: page)
        case .entry(let id):
            if let entry = review.highlights.first(where: { $0.id == id }) {
                EntryCardPage(entry: entry, active: active)
            }
        case .share:
            ShareCardPage(review: review, page: page)
        }
    }
}

/// 照片和字：平时上下叠着，横着的大屏上左右并排，都在页面正中。
private struct YearSpread<Photo: View, Words: View>: View {
    let page: YearPage
    var spacing: CGFloat = 32
    @ViewBuilder let photo: Photo
    @ViewBuilder let words: Words

    var body: some View {
        Group {
            if page.wide {
                HStack(spacing: page.gutter * 2) { photo; words }
            } else {
                VStack(spacing: spacing) { photo; words }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 拍立得：白框、正方形照片、下面宽一点的白边。整张微微倾斜。
private struct Polaroid: View {
    let id: String
    let active: Bool
    var width: CGFloat
    var tilt: Double = 0

    var body: some View {
        let border = width * 0.06
        let photo = width - border * 2
        DevelopingPhoto(id: id, active: active, pointSize: CGSize(width: photo, height: photo))
            .frame(width: photo, height: photo)
            .clipShape(.rect(cornerRadius: 3, style: .continuous))
            .padding([.top, .horizontal], border)
            .padding(.bottom, border * 0.5 + width * 0.22)
            .background(Color.white, in: .rect(cornerRadius: 6, style: .continuous))
            // 投影跟着整张走，不落在自己的白边上。
            .compositingGroup()
            .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
            .rotationEffect(.degrees(tilt))
    }
}

/// 写得最多的月份：两行十二个圆，写得越多越大，那个月是朱红的日。
private struct MonthsCard: View {
    let review: YearInReview
    let active: Bool
    let page: YearPage

    var body: some View {
        let month = Calendar.diary.date(from: DateComponents(year: review.year, month: review.busiestMonth, day: 1)) ?? .now
        let monthName = DiaryDates.monthName(month)
        YearSpread(page: page) {
            if let id = YearCard.months.photo(in: review) {
                Polaroid(id: id, active: active, width: page.polaroid, tilt: 3)
            }
        } words: {
            VStack(spacing: 32) {
                Text("\(monthName)写得最多")
                    .font(page.title)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                circles
                    .padding(.horizontal, page.wide ? 0 : 32)
            }
        }
    }

    /// 最大的那个圆：屏幕大了跟着大。
    private var largest: CGFloat { (40 * min(page.k, 1.4)).rounded() }

    private var circles: some View {
        let largest = largest
        let sizes = MonthCircles.diameters(review.monthCounts, largest: largest)
        let symbols = Self.monthSymbols
        return Grid(horizontalSpacing: 6, verticalSpacing: page.large ? 18 : 12) {
            ForEach(0..<2, id: \.self) { row in
                GridRow {
                    ForEach(row * 6..<(row + 1) * 6, id: \.self) { i in
                        VStack(spacing: 6) {
                            Circle()
                                // 一个月一篇都没写：只留一点淡淡的水色。
                                .fill(i + 1 == review.busiestMonth ? Color.sun : Color.glyphTone.opacity(review.monthCounts[i] > 0 ? 1 : 0.45))
                                .frame(width: sizes[i], height: sizes[i])
                                .frame(height: largest)
                            Text(verbatim: symbols[i])
                                .font((page.large ? Font.footnote : .caption2).weight(.medium).monospacedDigit()).fontDesign(.rounded)
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .frame(maxWidth: (360 * min(page.k, 1.4)).rounded())
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spokenCounts(review))
    }

    /// 圆下面的月份：J F M… / 1 2 3…（太长的就用数字）。
    private static var monthSymbols: [String] {
        let symbols = DiaryDates.veryShortMonthSymbols
        if symbols.count == 12, symbols.allSatisfy({ $0.count <= 2 }) { return symbols }
        return (1...12).map(String.init)
    }

    /// 读屏：“1月，2 篇、3月，1 篇和……”（只读写过的月份，按界面语言连起来）。
    private static func spokenCounts(_ review: YearInReview) -> String {
        review.monthCounts.enumerated().filter { $0.element > 0 }.map { i, count in
            let date = Calendar.diary.date(from: DateComponents(year: review.year, month: i + 1, day: 1)) ?? .now
            return String(localized: "\(DiaryDates.monthName(date))，\(count) 篇", bundle: .app, locale: .app)
        }.formatted(.list(type: .and).locale(.app))
    }
}

/// 十二个圆各多大：面积跟篇数走（眼睛比的是面积），写得最多的那个月顶满；没写的月份是一个小点。
nonisolated enum MonthCircles {
    static let dot: CGFloat = 4
    /// 写过一篇的也要明显比没写的大。
    static let smallest: CGFloat = 9

    static func diameters(_ counts: [Int], largest: CGFloat) -> [CGFloat] {
        let top = counts.max() ?? 0
        return counts.map { count in
            count > 0 ? max(smallest, largest * (CGFloat(count) / CGFloat(top)).squareRoot()) : dot
        }
    }
}

/// 标签、地点：封面拍立得 + 前几名和篇数。
private struct RankedCard: View {
    let title: String
    let items: [YearInReview.Ranked]
    let isTag: Bool
    let active: Bool
    let page: YearPage

    var body: some View {
        YearSpread(page: page, spacing: 28) {
            if let cover = items.first?.cover {
                Polaroid(id: cover, active: active, width: page.polaroid, tilt: isTag ? -3 : 2)
            }
        } words: {
            VStack(alignment: .leading, spacing: page.large ? 18 : 14) {
                Text(title)
                    .font(page.title)
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                ForEach(items, id: \.name) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(isTag ? "glyph.tag" : "glyph.place")
                            .font(page.row)
                            .foregroundStyle(.white)
                            .accessibilityHidden(true)
                        Text(verbatim: item.name)
                            .font(page.row)
                            // 底色跟着照片走，主题色压在上面常常看不清（湖蓝压在紫上）：这里的字一律白，标签靠前面的荷札认。
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer(minLength: 12)
                        Text("\(item.count) 篇")
                            .font(page.count).fontDesign(.rounded)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: page.column)
            .padding(.horizontal, page.wide ? 0 : 40)
        }
    }
}

/// 挑出来的一篇：照片铺满，底部压日期和第一行（日记字体）。
private struct EntryCardPage: View {
    let entry: DiaryEntry
    let active: Bool

    var body: some View {
        GeometryReader { proxy in
            DevelopingPhoto(id: entry.id, active: active, pointSize: proxy.size)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipShape(.rect(cornerRadius: Metrics.Radius.hero, style: .continuous))
                .overlay(alignment: .bottom) {
                    PhotoScrim(edge: .bottom, strength: 0.7)
                        .frame(height: min(320, proxy.size.height * 0.55))
                        .clipShape(.rect(cornerRadius: Metrics.Radius.hero, style: .continuous))
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text([DiaryDates.dayTitle(entry.displayDate), entry.placeName].compactMap { $0 }.joined(separator: " · "))
                            .font(.footnote.weight(.semibold))
                            .opacity(0.85)
                        Text(entry.title)
                            .font(.diary(26, bold: true, relativeTo: .title))
                            .lineSpacing(8)
                            .lineLimit(4)
                    }
                    .foregroundStyle(.white)
                    .padding(24)
                    .padding(.bottom, 8)
                }
        }
        .padding(.horizontal, Metrics.page)
        .accessibilityElement(children: .combine)
    }
}

/// 最后一张：分享图的预览和分享按钮。
private struct ShareCardPage: View {
    let review: YearInReview
    let page: YearPage
    @Environment(\.brand) private var brand

    var body: some View {
        // 屏幕大了相纸跟着大，到原大为止：再大就比导出的那张还大了。
        let grow = min(page.k, 1.25)
        VStack(spacing: 28) {
            Spacer(minLength: 0)
            // 按自己的高度排（和导出的那张一样）：跟着下面 470 的框压矮的话，照片墙会缩成一小块、右边空一条。
            YearShareCard(review: review) { id in AssetImage(id: id) }
                .frame(width: SharePaper.width)
                .fixedSize(horizontal: false, vertical: true)
                .clipShape(.rect(cornerRadius: 6, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                .scaleEffect(0.78 * grow)
                .frame(height: 470 * grow)
                .accessibilityHidden(true)
            let shared = SharedYear(review: review, brand: brand)
            ShareLink(item: shared, preview: SharePreview(String(review.year), image: shared)) {
                Label("分享", image: "glyph.share")
                    .font(.headline)
                    .padding(.horizontal, 28)
                    .frame(minHeight: 52)
            }
            // 背后是压暗的照片：一张白纸，按浅色画。
            .buttonStyle(PaperPrimaryStyle(filled: false))
            .environment(\.colorScheme, .light)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: 按住

/// 按住了没有。松手的那一下不算点按。
struct HoldStill {
    private(set) var isHeld = false
    private var releasedAt: Date?

    mutating func press() { isHeld = true }

    mutating func release(at now: Date) {
        guard isHeld else { return }
        isHeld = false
        releasedAt = now
    }

    func swallowsTap(at now: Date) -> Bool {
        isHeld || releasedAt.map { now.timeIntervalSince($0) < 0.3 } ?? false
    }
}

/// 按住四分之一秒算按住，松手算完。和滑动、点按同时认，谁也不挡谁：SwiftUI 自己的长按手势会让滚动视图滑不动。
private struct HoldGesture: UIGestureRecognizerRepresentable {
    let onChange: (Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.25
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: onChange(true)
        case .ended, .cancelled, .failed: onChange(false)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

// MARK: 下拉关闭

/// 往下拉了多远，画面跟着缩多少，松手关不关。
struct PullDown: Equatable {
    static let threshold: CGFloat = 120

    /// 手往下走了多远（点）；往回推过起点算 0。
    var distance: CGFloat = 0 { didSet { distance = max(0, distance) } }

    /// 拉到界线正好缩到 0.85，再往下越缩越慢，不会缩没了。
    var scale: CGFloat { 1 - 0.3 * distance / (distance + Self.threshold) }
    /// 顶边跟着手走。
    var offset: CGFloat { distance }
    var closes: Bool { distance > Self.threshold }

    /// 起手往哪边走：往下、而且以纵向为主才算下拉，斜着的、横着的都留给翻页。
    static func begins(velocity: CGPoint) -> Bool { velocity.y > 0 && velocity.y > abs(velocity.x) * 1.2 }
}

/// 只认往下的拖动：方向一不对立刻放弃，翻页的滚动视图等它这一句话再动，两边不会一起动。
private struct PullDownGesture: UIGestureRecognizerRepresentable {
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        // 按窗口量：画面自己在缩、在挪，按它量会抖。
        let distance = recognizer.translation(in: nil).y
        switch recognizer.state {
        case .began, .changed: onChange(distance)
        case .ended: onEnd(distance)
        case .cancelled, .failed: onEnd(0)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            return PullDown.begins(velocity: pan.velocity(in: nil))
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }
}
