import SealKit
import SwiftUI

// 回顾页的本周：一条七联的票，一天一联，联与联之间是撕线和上下的缺口。和手表首页的那条是同一件东西，大一号。
// 每联上面一条印着星期的票头，下面是日子：写过的那天盖一轮红日；过去没写的留着印好的空圈；
// 今天那联撕起来一点，票头平涂主题色；还没到的日子是没印过的淡票，只有浅浅的数字。

// MARK: 尺寸

/// 七联票上每样东西在哪。高度只跟字号走，不用先知道宽度。
nonisolated struct WeekTicketsLayout: Equatable {
    static let days = 7
    /// 今天那联抬起多少；上面因此多留这么一截。
    static let lift: CGFloat = 4
    static let radius: CGFloat = 7
    /// 再宽一联就比高还宽了，不像票。
    static let widest: CGFloat = 520

    var width: CGFloat
    /// 跟着系统字号放大的倍数。
    var type: CGFloat = 1
    /// 大字号下从中间撕成两截：四联一排、三联一排。
    var folded = false
    /// 屏幕上的一个像素是几点。
    var pixel: CGFloat = 1 / 3

    private static let foldAt = 4
    var rows: [Range<Int>] { folded ? [0..<Self.foldAt, Self.foldAt..<Self.days] : [0..<Self.days] }

    // MARK: 一联

    /// 票头、日子那一圈、整联的高。
    var head: CGFloat { (TicketPiece.frameInset + 19 * type).rounded() }
    static let largestDisc: CGFloat = 35
    /// 窄屏上圈跟着一联的宽度收小，不碰到印框。
    var disc: CGFloat { min(Self.largestDisc * type, width / CGFloat(rows[0].count) - 10) }
    var cellHeight: CGFloat { (head + (Self.largestDisc + 6 + 9) * type).rounded() }
    private var gap: CGFloat { 10 }

    var size: CGSize {
        let n = CGFloat(rows.count)
        return CGSize(width: width, height: n * (cellHeight + Self.lift + pixel) + (n - 1) * gap)
    }

    /// 平放着时第 i 联在哪。
    func cell(_ i: Int) -> CGRect {
        let row = rows.firstIndex { $0.contains(i) } ?? 0, columns = CGFloat(rows[0].count), column = CGFloat(i - rows[row].lowerBound)
        func snap(_ v: CGFloat) -> CGFloat { (v / pixel).rounded() * pixel }
        let left = snap(column * (width - pixel) / columns), right = snap((column + 1) * (width - pixel) / columns)
        return CGRect(x: left, y: Self.lift + CGFloat(row) * (cellHeight + Self.lift + pixel + gap), width: right - left, height: cellHeight)
    }

    /// 只有整条的头尾是圆角；折开的地方也是撕过的边。
    func piece(_ i: Int) -> TicketPiece {
        var tears: Edge.Set = []
        if i > 0 { tears.insert(.leading) }
        if i < Self.days - 1 { tears.insert(.trailing) }
        return TicketPiece(size: cell(i).size, tears: tears, radius: Self.radius, hasSide: false)
    }

    /// 日子那一圈，和写着星期的那一条，一联自己的坐标。
    func discFrame(_ i: Int) -> CGRect {
        let cell = cell(i), top = head, room = cell.height - top - TicketPiece.frameInset
        return CGRect(x: (cell.width - disc) / 2, y: top + (room - disc) / 2, width: disc, height: disc)
    }
    func headFrame(_ i: Int) -> CGRect { CGRect(x: 0, y: TicketPiece.frameInset, width: cell(i).width, height: head - TicketPiece.frameInset) }

    /// 票与票之间的撕线。一整条是六道；撕成两截时，断开的那一道不画了。
    var tears: [Path] {
        rows.flatMap { row in
            row.dropLast().map { i in
                let cell = cell(i)
                return TicketTear.column(x: cell.maxX, height: cell.height).applying(CGAffineTransform(translationX: 0, y: cell.minY))
            }
        }
    }
}

// MARK: 画法

/// 一联是哪一种。
nonisolated enum WeekTicketKind: Equatable {
    case past, today, coming

    init(_ day: DayStamp, today: DayStamp) { self = day == today ? .today : day < today ? .past : .coming }
}

struct WeekTicketsDrawing: PaperDrawing, Equatable {
    struct Ticket: Equatable { var kind: WeekTicketKind, wrote: Bool }

    let layout: WeekTicketsLayout
    let tickets: [Ticket]
    let inks: PaperInks
    /// 今天的票头：主题色，压到白字看得清。
    let ground: Color
    /// 今天的印框和空圈：界面上的主题色（深色下是提亮过的）。
    let accent: Color
    /// 没印过的票：比印好的纸淡，接近页面。
    let pale: Color

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        // 今天那联最后画，压在两边的联上面。
        let order = tickets.indices.filter { tickets[$0].kind != .today } + tickets.indices.filter { tickets[$0].kind == .today }
        var out = order.flatMap(ticket)
        out += layout.tears.map { .init(name: "tear", path: $0, color: inks.tear, line: StrokeStyle(lineWidth: layout.pixel * 2)) }
        return out
    }

    private func ticket(_ i: Int) -> [TagDrawing.Mark] {
        let ticket = tickets[i], cell = layout.cell(i), piece = layout.piece(i), px = layout.pixel
        let today = ticket.kind == .today, last = i == WeekTicketsLayout.days - 1
        let rest = CGAffineTransform(translationX: cell.minX, y: cell.minY), at = rest.translatedBy(x: 0, y: today ? -WeekTicketsLayout.lift : 0)
        var out: [TagDrawing.Mark] = []
        // 撕起来的那联，底下露出深的一道；平放的只有一像素的侧面。
        out.append(.init(name: "side", path: piece.outline().applying(rest.translatedBy(x: last ? px : 0, y: px)), color: today ? inks.gap : inks.side))
        out.append(.init(name: ticket.kind == .coming ? "blank" : "paper", path: piece.outline().applying(at),
                         color: today ? inks.picked : ticket.kind == .coming ? pale : inks.paper))
        out.append(.init(name: "edge", path: piece.outline(inset: px / 2, open: !today).applying(at), color: today ? inks.side : inks.edge, line: StrokeStyle(lineWidth: px)))
        // 没到的日子还没印：没有票头和印框。
        guard ticket.kind != .coming else { return out }
        let frame = piece.outline(inset: TicketPiece.frameInset + px)
        out.append(.init(name: "head", path: frame.intersection(Path(CGRect(x: 0, y: 0, width: cell.width, height: layout.head))).applying(at), color: today ? ground : inks.stub))
        out.append(.init(name: "frame", path: frame.applying(at), color: today ? accent : inks.frame, line: StrokeStyle(lineWidth: px * (today ? 3 : 2), lineJoin: .round)))
        if !ticket.wrote {
            let disc = layout.discFrame(i)
            out.append(today
                ? .init(name: "ring", path: Path(ellipseIn: disc.insetBy(dx: 1, dy: 1)).applying(at), color: accent, line: StrokeStyle(lineWidth: 2))
                : .init(name: "place", path: Path(ellipseIn: disc.insetBy(dx: 1.5, dy: 1.5)).applying(at), color: inks.frame, line: StrokeStyle(lineWidth: px * 2)))
        }
        return out
    }
}

// MARK: 一条票

struct WeekTickets: View {
    let week: [DiaryStore.WeekDay]
    var today: DayStamp = .today
    /// 每一联读作什么。
    let label: (DiaryStore.WeekDay) -> String
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @Paper private var stock

    var body: some View {
        let folded = typeSize.isAccessibilitySize, k = CardType.scale(type)
        GeometryReader { proxy in
            let layout = WeekTicketsLayout(width: proxy.size.width, type: k, folded: folded, pixel: stock.pixel)
            let names = DiaryDates.weekdaySymbols
            ZStack(alignment: .topLeading) {
                PaperCanvas(drawing: drawing(layout)).equatable()
                ForEach(Array(week.enumerated().prefix(WeekTicketsLayout.days)), id: \.offset) { i, item in
                    let kind = WeekTicketKind(item.day, today: today), cell = layout.cell(i)
                    ticket(item, name: i < names.count ? names[i] : "", kind: kind, at: i, layout: layout)
                        .frame(width: cell.width, height: cell.height, alignment: .topLeading)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(label(item))
                        .offset(x: cell.minX, y: cell.minY - (kind == .today ? WeekTicketsLayout.lift : 0))
                }
            }
        }
        .frame(height: WeekTicketsLayout(width: 0, type: k, folded: folded, pixel: stock.pixel).size.height)
        .frame(maxWidth: WeekTicketsLayout.widest, alignment: .leading)
    }

    private func drawing(_ layout: WeekTicketsLayout) -> WeekTicketsDrawing {
        let inks = stock(), traits = UITraitCollection(userInterfaceStyle: stock.dark ? .dark : .light)
        func fixed(_ color: Color) -> UIColor { UIColor(color).resolvedColor(with: traits) }
        return WeekTicketsDrawing(layout: layout, tickets: week.prefix(WeekTicketsLayout.days).map { .init(kind: WeekTicketKind($0.day, today: today), wrote: $0.wrote) },
                                  inks: inks, ground: Color(TagInks.ground(for: fixed(brand))), accent: Color(fixed(brand)),
                                  pale: Color(fixed(inks.paper).blended(with: fixed(.canvas), 0.62)))
    }

    @ViewBuilder private func ticket(_ item: DiaryStore.WeekDay, name: String, kind: WeekTicketKind, at i: Int, layout: WeekTicketsLayout) -> some View {
        let head = layout.headFrame(i), disc = layout.discFrame(i), ink = stock().ink
        ZStack(alignment: .topLeading) {
            Text(verbatim: name)
                .font(.system(size: 11.5 * layout.type, weight: kind == .today ? .bold : .semibold))
                .foregroundStyle(kind == .today ? .white : ink.opacity(kind == .coming ? 0.4 : 0.72))
                .frame(width: head.width, height: head.height)
                .offset(x: head.minX, y: head.minY)
            Group {
                if item.wrote {
                    // 写了的那天落定了：数字本身做成一枚日期印。
                    DateSeal("\(item.day.day)", width: disc.width, style: SealInk.Style(tone: scheme == .dark ? .dark : .light))
                } else {
                    Text(verbatim: "\(item.day.day)")
                        .font(.system(size: 16 * disc.width / WeekTicketsLayout.largestDisc, weight: kind == .today ? .bold : .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(ink.opacity(kind == .coming ? 0.3 : 1))
                }
            }
            .frame(width: disc.width, height: disc.height)
            .offset(x: disc.minX, y: disc.minY)
        }
    }
}
