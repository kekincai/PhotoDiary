import SwiftUI

/// 日记列表里的一个月：版铭（年月和篇数），下面一篇一张明信片的收信面。第一篇照片在上、通信栏在下，
/// 其余各篇照片在左。纸件的画法在 JournalPostcards。
///
/// 横着的 iPad 上一个月是一个版面：头条占左半边，右半边竖着叠后面几篇，加起来和头条一样高；再往后的两栏排，一行一样高。
/// 竖着的 iPad 上头条横贯一整行；只有一篇的月份是半张宽的一张（和 iPhone 的头条一样，照片在上），连着两个这样的月并排（`LoneMonth`）。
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
            SpreadCards(entries: month.entries, layout: layout, onAppear: onAppear)
        }
    }
}

/// 并排的两个月里的一个：版铭在上，那一篇在下，占半边。
struct LoneMonth: View {
    let month: DiaryStore.MonthGroup
    let layout: SpreadLayout
    /// 并排的两张一样高。
    var least: CGFloat = 0
    /// 这一篇是哪种卡：列表上是只有一篇的月份那种；找出来的日记在竖着的 iPad 上还是照片在左的那种，和同一页别的卡一样。
    var slot = SpreadLayout.Slot.lead(alone: true)
    var onAppear: (DiaryEntry) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MonthPlate(date: month.start, count: month.entries.count)
                .padding(.horizontal, Metrics.text - SpreadLayout.cardInset)
                .padding(.bottom, 16)
            if let entry = month.entries.first {
                PostcardLink(entry: entry, layout: layout, slot: slot, least: least).onAppear { onAppear(entry) }
            }
        }
        .frame(width: layout.rowWidth, alignment: .leading)
    }
}

/// 连着两个只有一篇的月并排，两张卡一样高。
struct LoneMonthPair: View {
    let months: [DiaryStore.MonthGroup]
    let layout: SpreadLayout
    var onAppear: (DiaryEntry) -> Void = { _ in }
    @ScaledMetric(relativeTo: .footnote) private var type: CGFloat = 1

    var body: some View {
        let least = layout.pairHeight(months.compactMap(\.entries.first), type: type)
        HStack(alignment: .top, spacing: MonthSpread.gap) {
            ForEach(months) { LoneMonth(month: $0, layout: layout, least: least, onAppear: onAppear) }
        }
        .padding(.horizontal, SpreadLayout.cardInset)
    }
}

/// 一组日记排成一个版面：头一篇是头条，横着的 iPad 上右边叠后面几篇，再往后的排成行。
struct SpreadCards: View {
    let entries: [DiaryEntry]
    let layout: SpreadLayout
    var onAppear: (DiaryEntry) -> Void = { _ in }
    @ScaledMetric(relativeTo: .footnote) private var type: CGFloat = 1

    var body: some View {
        let beside = layout.sideCount(of: entries.count), pair = layout.pairs(entries.count)
        VStack(alignment: .leading, spacing: MonthSpread.gap) {
            if pair {
                // 竖着的 iPad 上两篇的月份：并排的两张，一样高。
                let least = layout.pairHeight(entries, type: type)
                HStack(alignment: .top, spacing: MonthSpread.gap) {
                    ForEach(entries) { entry in
                        PostcardLink(entry: entry, layout: layout, slot: .lead(alone: true), least: least).onAppear { onAppear(entry) }
                    }
                }
            } else if let lead = entries.first {
                if beside > 0 {
                    HStack(alignment: .top, spacing: MonthSpread.gap) {
                        card(lead, .lead(alone: false))
                        VStack(spacing: MonthSpread.gap) {
                            ForEach(entries[1...beside]) { card($0, .side(of: beside)) }
                        }
                    }
                } else {
                    card(lead, .lead(alone: entries.count == 1))
                }
            }
            if !pair, entries.count > beside + 1 {
                LazyVGrid(columns: layout.rowColumns, alignment: .leading, spacing: MonthSpread.gap) {
                    ForEach(entries.dropFirst(beside + 1)) { card($0, .row) }
                }
            }
        }
        .padding(.horizontal, SpreadLayout.cardInset)
    }

    private func card(_ entry: DiaryEntry, _ slot: SpreadLayout.Slot) -> some View {
        PostcardLink(entry: entry, layout: layout, slot: slot).onAppear { onAppear(entry) }
    }
}

/// 找出来的日记（搜索结果、标签页、地点页、某一天）：和日记列表是同一种明信片，每一篇都是照片在左的那种；
/// 按拍摄的月份分开，版铭也和列表一样。放在滚动视图里用，宽度自己量。
/// 给了 `viewportHeight`（标签页、地点页、某一天）：横着的 iPad 上和日记列表一样一个月排一个版面，头条在左、后面几篇叠在右。
struct PostcardList: View {
    let entries: [DiaryEntry]
    /// 整页都是同一天时不要版铭。
    var plates = true
    /// 滚动视图多高。给了，够宽时排版面。
    var viewportHeight: CGFloat? = nil
    @Environment(DiaryStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = viewportHeight.map { SpreadLayout(width: width, viewportHeight: $0, stacked: stacked) } ?? SpreadLayout(width: width, stacked: stacked)
        LazyVStack(alignment: .leading, spacing: 0) {
            if width > 0 {
                if plates, spreads(layout) || layout.pairsLoneMonths {
                    // 只有一篇的月份只占左半边（横着的版面上，竖着的 iPad 的两列里）：连着两个这样的月并排，右边不空着。
                    let months = DiaryStore.MonthGroup.groups(of: entries)
                    ForEach(Array(SpreadLayout.monthRows(counts: months.map(\.entries.count)).enumerated()), id: \.offset) { index, row in
                        VStack(alignment: .leading, spacing: 0) {
                            if row.count == 2 {
                                HStack(alignment: .top, spacing: MonthSpread.gap) {
                                    ForEach(row, id: \.self) {
                                        LoneMonth(month: months[$0], layout: layout, slot: spreads(layout) ? .lead(alone: true) : .row) { store.needsPostalCode($0) }
                                    }
                                }
                                .padding(.horizontal, SpreadLayout.cardInset)
                            } else if let month = row.first.map({ months[$0] }) {
                                plate(month).padding(.horizontal, Metrics.text)
                                stack(month.entries, layout)
                            }
                        }
                        .padding(.top, index == 0 ? 0 : 36)
                    }
                } else if plates {
                    ForEach(Array(DiaryStore.MonthGroup.groups(of: entries).enumerated()), id: \.element.id) { index, month in
                        plate(month)
                            .padding(.horizontal, Metrics.text)
                            .padding(.top, index == 0 ? 0 : 36)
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

    private func spreads(_ layout: SpreadLayout) -> Bool { viewportHeight != nil && layout.spread }

    private func plate(_ month: DiaryStore.MonthGroup) -> some View {
        MonthPlate(date: month.start, count: month.entries.count).padding(.bottom, 16)
    }

    @ViewBuilder private func stack(_ entries: [DiaryEntry], _ layout: SpreadLayout) -> some View {
        if spreads(layout) {
            SpreadCards(entries: entries, layout: layout) { store.needsPostalCode($0) }
        } else {
            LazyVGrid(columns: layout.rowColumns, alignment: .leading, spacing: MonthSpread.gap) {
                ForEach(entries) { entry in
                    // 还没有邮编的旧条目，看到了再去补（和列表一样）。
                    PostcardLink(entry: entry, layout: layout).onAppear { store.needsPostalCode(entry) }
                }
            }
            .padding(.horizontal, SpreadLayout.cardInset)
        }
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
    /// 更宽（横着的 iPad）：一个月是一个版面，头条只占左半边，右半边叠后面几篇。
    var spread: Bool { width >= Self.spreadWidth && !stacked }
    /// 从多宽起算“横着的 iPad”：列表排版面，日历一行两个月。
    nonisolated static let spreadWidth: CGFloat = 1000

    /// 一篇在它那个月的版面上排在哪。
    enum Slot: Hashable {
        /// 每月第一篇；`alone`：这个月只有它一篇。
        case lead(alone: Bool)
        /// 版面上头条右边那一叠里的一篇，这一叠一共几篇。
        case side(of: Int)
        case row
    }

    /// 版面右半边叠几行：屏幕矮的两行。
    private var sideRows: Int { viewportHeight >= 720 ? 3 : 2 }
    /// 只有一篇的月份占半边、连着两个并排：竖着的 iPad。横着的日记列表还是一个月一行。
    var pairsLoneMonths: Bool { wide && !spread && !stacked }
    /// 竖着的 iPad 上只有一篇的月份，照片最高多高：和半张卡差不多宽，并排的一横一竖高矮差得不多。
    private var lonePhotoHeight: CGFloat { min(leadMaxHeight, (rowWidth * 0.92).rounded()) }

    /// 竖着的 iPad 上两篇的月份不分头条和余篇：并排的两张半宽的卡。
    func pairs(_ count: Int) -> Bool { pairsLoneMonths && count == 2 }
    /// 并排的两张半宽的卡多高：高的那张说了算。
    func pairHeight(_ entries: [DiaryEntry], type: CGFloat) -> CGFloat {
        entries.map { card(for: $0, slot: .lead(alone: true), type: type).size.height }.max() ?? 0
    }

    /// 一个月 `count` 篇，头条右边叠几篇。不是版面就一篇也不叠。
    func sideCount(of count: Int) -> Int { spread ? max(0, min(sideRows, count - 1)) : 0 }

    /// 找出来的日记排版面时一行放哪几个月（下标）：只有一篇的月份和紧跟着的另一个只有一篇的月份并排，别的一个月一行。
    static func monthRows(counts: [Int]) -> [[Int]] {
        var rows: [[Int]] = [], index = 0
        while index < counts.count {
            if counts[index] == 1, index + 1 < counts.count, counts[index + 1] == 1 {
                rows.append([index, index + 1])
                index += 2
            } else {
                rows.append([index])
                index += 1
            }
        }
        return rows
    }

    func slot(at index: Int, of count: Int) -> Slot {
        if index == 0 || pairs(count) { return .lead(alone: count == 1 || pairs(count)) }
        let beside = sideCount(of: count)
        return index <= beside ? .side(of: beside) : .row
    }

    /// 两栏排的卡一样高：照片 180 高，横格四五行。字号大了跟着长。
    func rowHeight(type: CGFloat) -> CGFloat { (200 * max(1, type)).rounded() }
    /// 版面多高：右边叠满时每张正好是一张两栏卡那么高。
    func spreadHeight(type: CGFloat) -> CGFloat { rowHeight(type: type) * CGFloat(sideRows) + MonthSpread.gap * CGFloat(sideRows - 1) }
    private func sideHeight(of count: Int, type: CGFloat) -> CGFloat { (spreadHeight(type: type) - MonthSpread.gap * CGFloat(count - 1)) / CGFloat(count) }

    /// 高度定了的横卡上照片多大：竖的按比例，横的最多占半张卡宽。
    private func rowPhoto(_ entry: DiaryEntry, height: CGFloat) -> CGSize {
        let tall = height - ReplyCardLayout.margin * 2
        switch PhotoShape(entry) {
        case .portrait: return CGSize(width: (tall * max(PhotoShape.ratio(entry), 0.56)).rounded(), height: tall)
        case .landscape: return CGSize(width: min(tall * 1.25, rowWidth * 0.5).rounded(), height: tall)
        }
    }

    /// 版面上的头条（和右边只有一篇时的那一篇）：横的照片在上，竖的照片在左、最多占六成宽。
    private func spreadPhoto(_ entry: DiaryEntry, height: CGFloat) -> CGSize {
        let tall = height - ReplyCardLayout.margin * 2
        return CGSize(width: min(tall * PhotoShape.ratio(entry), rowWidth * 0.6).rounded(), height: tall)
    }

    private func spreadCard(_ entry: DiaryEntry, height: CGFloat, type: CGFloat) -> ReplyCardLayout {
        PhotoShape(entry) == .portrait
            ? .wide(entry: entry, width: rowWidth, photo: spreadPhoto(entry, height: height), k: 1.28, type: type, limit: 5, height: height, text: 15)
            : .tall(entry: entry, width: rowWidth, height: height, type: type)
    }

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
        card(for: entry, slot: isLead ? .lead(alone: false) : .row, type: type)
    }

    /// `least`：并排的两张半宽的卡要一样高，至少这么高。
    func card(for entry: DiaryEntry, slot: Slot, type: CGFloat, least: CGFloat = 0) -> ReplyCardLayout {
        let isLead = slot != .row
        if stacked { return .tall(entry: entry, width: isLead ? cardWidth : rowWidth, maxPhotoHeight: leadMaxHeight, type: type, stacked: true, limit: 5) }
        switch slot {
        case .row:
            guard wide else { return .wide(entry: entry, width: rowWidth, photo: PhotoShape.rowSize(entry), type: type) }
            let height = rowHeight(type: type)
            return .wide(entry: entry, width: rowWidth, photo: rowPhoto(entry, height: height), type: type, height: height)
        case .side(let count):
            let height = sideHeight(of: count, type: type)
            if count == 1 { return spreadCard(entry, height: height, type: type) }
            return .wide(entry: entry, width: rowWidth, photo: rowPhoto(entry, height: height), k: count == 2 ? 1.14 : 1, type: type, limit: count == 2 ? 5 : 3, height: height)
        case .lead(let alone):
            if spread {
                // 只有一篇的月份没有东西要对齐：横的照片按原来的比例贴，竖的矮一档。
                if !alone { return spreadCard(entry, height: spreadHeight(type: type), type: type) }
                if PhotoShape(entry) == .portrait { return spreadCard(entry, height: sideHeight(of: 2, type: type) + rowHeight(type: type) / 2, type: type) }
                return .tall(entry: entry, width: rowWidth, maxPhotoHeight: leadMaxHeight, type: type, stacked: false, limit: 5)
            }
            if wide {
                // 竖着的 iPad 上只有一篇的月份：半张宽，和 iPhone 的头条一样照片在上。横贯一整行的话右边十行空格。
                if alone { return .tall(entry: entry, width: rowWidth, maxPhotoHeight: lonePhotoHeight, type: type, limit: 5, least: least) }
                // 竖着的 iPad：头条横贯一整行，照片在左；横格画到底，右边不留一大片白。
                let photo = photoSize(for: entry, slot: slot)
                return .wide(entry: entry, width: cardWidth, photo: photo, k: 1.28, type: type, limit: 5, height: photo.height + ReplyCardLayout.margin * 2, text: 15)
            }
            return .tall(entry: entry, width: cardWidth, maxPhotoHeight: leadMaxHeight, type: type, stacked: false)
        }
    }

    /// 照片按多大去取：字号变了卡片会长高一点，取图的尺寸不跟着变，列表提前解的图才用得上。
    func photoSize(for entry: DiaryEntry, isLead: Bool) -> CGSize {
        photoSize(for: entry, slot: isLead ? .lead(alone: false) : .row)
    }

    func photoSize(for entry: DiaryEntry, slot: Slot) -> CGSize {
        if !stacked, wide {
            // 取图只看大概多大，不用和贴上去的分毫不差。
            let inner = rowWidth - ReplyCardLayout.leadMargin * 2, full = spreadHeight(type: 1)
            func big(_ height: CGFloat) -> CGSize {
                PhotoShape(entry) == .portrait ? spreadPhoto(entry, height: height) : CGSize(width: inner, height: (height * 0.7).rounded())
            }
            switch slot {
            case .row: return rowPhoto(entry, height: rowHeight(type: 1))
            case .side(let count): return count == 1 ? big(full) : rowPhoto(entry, height: sideHeight(of: count, type: 1))
            case .lead(let alone) where spread:
                if !alone { return big(full) }
                if PhotoShape(entry) == .portrait { return big(sideHeight(of: 2, type: 1) + rowHeight(type: 1) / 2) }
                return CGSize(width: inner, height: min(inner / PhotoShape.ratio(entry), leadMaxHeight).rounded())
            case .lead(let alone):
                guard alone else { break }
                let width = min(inner, lonePhotoHeight * PhotoShape.ratio(entry))
                return CGSize(width: width.rounded(), height: min(width / PhotoShape.ratio(entry), lonePhotoHeight).rounded())
            }
        }
        guard slot != .row || stacked else { return PhotoShape.rowSize(entry) }
        let ratio = PhotoShape.ratio(entry), most = wide ? cardWidth * 0.55 : cardWidth - ReplyCardLayout.leadMargin * 2
        // 竖着的 iPad 上头条矮一些：一屏里除了它还看得到下面两行。
        let width = min(most, (wide && !stacked ? min(leadMaxHeight, cardWidth * 0.45) : leadMaxHeight) * ratio)
        return CGSize(width: width.rounded(), height: (width / ratio).rounded())
    }
}

/// 一篇：一张点得进详情的明信片（版面、照片、长按菜单、旁白）。列表里所有地方的一篇都是它。
struct PostcardLink: View {
    let entry: DiaryEntry
    let layout: SpreadLayout
    var slot = SpreadLayout.Slot.row
    /// 并排的两张半宽的卡一样高。
    var least: CGFloat = 0
    @Environment(\.zoomNamespace) private var namespace
    @ScaledMetric(relativeTo: .footnote) private var type: CGFloat = 1

    var body: some View {
        NavigationLink(value: Route.entry(entry.id)) { card(namespace).contentShape(.rect) }
        .buttonStyle(.card)
        // 横着的 iPad 上长按，抬起来的就是这张卡自己：它比另浮的预览还大。
        .entryContextMenu(entry) { AnyView(card(nil)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.spokenSummary)
        .accessibilityAddTraits(.isButton)
    }
}

extension PostcardLink {
    fileprivate func card(_ namespace: Namespace.ID?) -> some View {
        ReplyCard(entry: entry, layout: layout.card(for: entry, slot: slot, type: type, least: least), namespace: namespace) {
            AssetImage(id: entry.id, allowNetwork: slot != .row, pointSize: layout.photoSize(for: entry, slot: slot))
        }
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
