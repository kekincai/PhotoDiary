import SwiftUI

/// 日记列表里的一个月：版铭（年月和篇数），下面一篇一张明信片的收信面。第一篇照片在上、通信栏在下，
/// 其余各篇照片在左。纸件的画法在 JournalPostcards。
///
/// 月份按照片拍摄的月份算（entry.day）：今天给三年前的照片追加，照片还在三年前那个月。
struct MonthSpread: View {
    let month: DiaryStore.MonthGroup
    let layout: SpreadLayout
    var isFirst = false
    var onAppear: (DiaryEntry) -> Void = { _ in }

    /// 头一个月的版铭离顶上多远：和右边的纸钮齐平。
    static let firstTop: CGFloat = 8
    /// 卡和卡之间，头条和后面的也一样。
    static let gap: CGFloat = 14

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MonthPlate(date: month.start, count: month.entries.count)
                .padding(.horizontal, Metrics.text)
                .padding(.top, isFirst ? Self.firstTop : 36)
                .padding(.bottom, 16)
            VStack(spacing: Self.gap) {
                if let lead = month.entries.first { card(lead, isLead: true) }
                LazyVGrid(columns: layout.rowColumns, alignment: .leading, spacing: Self.gap) {
                    ForEach(month.entries.dropFirst()) { card($0, isLead: false) }
                }
            }
            .padding(.horizontal, SpreadLayout.cardInset)
        }
    }

    private func card(_ entry: DiaryEntry, isLead: Bool) -> some View {
        PostcardLink(entry: entry, layout: layout, isLead: isLead).onAppear { onAppear(entry) }
    }
}

/// 找出来的日记（搜索结果、标签页、地点页、某一天）：和日记列表是同一种明信片，每一篇都是照片在左的那种；
/// 按拍摄的月份分开，版铭也和列表一样。放在滚动视图里用，宽度自己量。
struct PostcardList: View {
    let entries: [DiaryEntry]
    /// 整页都是同一天时不要版铭。
    var plates = true
    @Environment(DiaryStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    var body: some View {
        let layout = SpreadLayout(width: width, stacked: typeSize.isAccessibilitySize)
        LazyVStack(alignment: .leading, spacing: 0) {
            if width > 0 {
                if plates {
                    ForEach(Array(DiaryStore.MonthGroup.groups(of: entries).enumerated()), id: \.element.id) { index, month in
                        MonthPlate(date: month.start, count: month.entries.count)
                            .padding(.horizontal, Metrics.text)
                            .padding(.top, index == 0 ? 0 : 36)
                            .padding(.bottom, 16)
                        stack(month.entries, layout)
                    }
                } else {
                    stack(entries, layout)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
    }

    private func stack(_ entries: [DiaryEntry], _ layout: SpreadLayout) -> some View {
        LazyVGrid(columns: layout.rowColumns, alignment: .leading, spacing: MonthSpread.gap) {
            ForEach(entries) { entry in
                // 还没有邮编的旧条目，看到了再去补（和列表一样）。
                PostcardLink(entry: entry, layout: layout).onAppear { store.needsPostalCode(entry) }
            }
        }
        .padding(.horizontal, SpreadLayout.cardInset)
    }
}

/// 列表的版面：可用宽度和视口高度决定照片多大、余篇排一列还是两列。
struct SpreadLayout: Equatable {
    var width: CGFloat
    var viewportHeight: CGFloat
    /// 辅助功能大字号：左右摆不下，每一篇都是照片在上、通信栏在下。
    var stacked = false

    /// 够宽时（iPad 全屏、横屏）头条的照片也在左边，余篇两列；分屏变窄就退回一列。
    var wide: Bool { width >= 700 }

    init(width: CGFloat, viewportHeight: CGFloat, stacked: Bool = false) {
        self.width = width
        self.viewportHeight = viewportHeight
        self.stacked = stacked
    }

    /// 不是日记列表的地方没有头条，视口多高只在大字号（照片在上）时用得到：按两倍宽算，照片最高和卡差不多宽。
    init(width: CGFloat, stacked: Bool) {
        self.init(width: width, viewportHeight: width * 2, stacked: stacked)
    }

    /// 头条的照片最多占可用视口的 48%，底栏上方还能看到下一张卡。
    var leadMaxHeight: CGFloat { max(220, viewportHeight * 0.48) }

    /// 和详情页的明信片一样的左右边距：点进去时纸边不跳。
    static let cardInset = Metrics.page - 4

    var cardWidth: CGFloat { width - Self.cardInset * 2 }
    var rowWidth: CGFloat { wide && !stacked ? (cardWidth - MonthSpread.gap) / 2 : cardWidth }

    var rowColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: MonthSpread.gap, alignment: .top), count: wide && !stacked ? 2 : 1)
    }

    func card(for entry: DiaryEntry, isLead: Bool, type: CGFloat) -> ReplyCardLayout {
        if stacked { return .tall(entry: entry, width: isLead ? cardWidth : rowWidth, maxPhotoHeight: leadMaxHeight, type: type, stacked: true, limit: 5) }
        if !isLead { return .wide(entry: entry, width: rowWidth, photo: PhotoShape.rowSize(entry), type: type) }
        if wide { return .wide(entry: entry, width: cardWidth, photo: photoSize(for: entry, isLead: true), k: 1.28, type: type, limit: 5) }
        return .tall(entry: entry, width: cardWidth, maxPhotoHeight: leadMaxHeight, type: type, stacked: false)
    }

    /// 照片按多大去取：字号变了卡片会长高一点，取图的尺寸不跟着变，列表提前解的图才用得上。
    func photoSize(for entry: DiaryEntry, isLead: Bool) -> CGSize {
        guard isLead || stacked else { return PhotoShape.rowSize(entry) }
        let ratio = PhotoShape.ratio(entry), most = wide ? cardWidth * 0.55 : cardWidth - ReplyCardLayout.leadMargin * 2
        let width = min(most, leadMaxHeight * ratio)
        return CGSize(width: width, height: width / ratio)
    }
}

/// 一篇：一张点得进详情的明信片（版面、照片、长按菜单、旁白）。列表里所有地方的一篇都是它。
struct PostcardLink: View {
    let entry: DiaryEntry
    let layout: SpreadLayout
    var isLead = false
    @Environment(\.zoomNamespace) private var namespace
    @ScaledMetric(relativeTo: .footnote) private var type: CGFloat = 1

    var body: some View {
        NavigationLink(value: Route.entry(entry.id)) {
            ReplyCard(entry: entry, layout: layout.card(for: entry, isLead: isLead, type: type), namespace: namespace) {
                AssetImage(id: entry.id, allowNetwork: isLead, pointSize: layout.photoSize(for: entry, isLead: isLead))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.card)
        .entryContextMenu(entry)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.spokenSummary)
        .accessibilityAddTraits(.isButton)
    }
}

/// 第一次读取照片库时的占位：和头条、余篇一样的形状，读到的日记会直接替换掉占位。
struct SpreadPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MonthSpread.gap) {
            Capsule().frame(width: 150, height: 24).padding(.horizontal, Metrics.text - SpreadLayout.cardInset)
            RoundedRectangle(cornerRadius: 3).frame(height: 390)
            ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: 3).frame(height: 180) }
        }
        .padding(.horizontal, SpreadLayout.cardInset)
        .foregroundStyle(Color.tile)
        .shimmer()
        .accessibilityHidden(true)
    }
}
