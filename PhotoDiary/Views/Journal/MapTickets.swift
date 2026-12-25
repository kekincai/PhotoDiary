import MapKit
import SwiftUI

// 地图视图底下的行程连票：写过的每一处是连票上的一联，按最近写的排。滑到哪一联，那一联抬起来，地图跟着飞过去。

/// 写过日记的一处。
nonisolated struct MapPlace: Identifiable, Sendable {
    let id: String
    /// 地名还没查到时没有。
    let name: String?
    /// 最近的一篇：照片、日期、图上的位置都用它的。
    let lead: DiaryEntry
    let point: MKMapPoint
    var members: Set<String>
    var count: Int { members.count }

    /// 有地名的按地名，没有的按百来米见方；最近写过的在前。
    static func all(_ entries: [DiaryEntry]) -> [MapPlace] {
        var out: [MapPlace] = [], index: [String: Int] = [:]
        for entry in entries.sorted(by: { $0.sortDate > $1.sortDate }) {
            guard let coordinate = entry.coordinate, CLLocationCoordinate2DIsValid(coordinate) else { continue }
            let id = entry.placeName ?? String(format: "%.2f,%.2f", coordinate.latitude, coordinate.longitude)
            if let i = index[id] { out[i].members.insert(entry.id); continue }
            index[id] = out.count
            out.append(MapPlace(id: id, name: entry.placeName, lead: entry, point: MKMapPoint(coordinate), members: [entry.id]))
        }
        return out
    }
}

nonisolated struct MapTicketsLayout: Equatable {
    var type: CGFloat = 1
    static let largest: CGFloat = 1.45
    /// 选中的一联抬起多少。
    static let lift: CGFloat = 5
    /// 没选中时第一联离屏幕左边多远，和图名票一样。
    static let margin: CGFloat = 16
    /// 票底让给侧面的一线。
    static let side: CGFloat = 2
    var cell: CGSize { CGSize(width: 206 * type, height: 74 * type) }
    /// 右端的票根，和定期券的一样宽；上沿的色带是它那条的一小截。
    var stub: CGFloat { 36 * type }
    var band: CGFloat { 5 * type }

    init(type: CGFloat = 1) { self.type = min(max(type, 1), Self.largest) }
}

/// 一联票：票面、撕线、票根，上沿一条水色带。联与联共用一道撕线，整条是一张纸；抬起来的那联两头是撕开的纸边。
struct MapTicketDrawing: PaperDrawing, Equatable {
    /// `under` 是垫在原位的那一层，一联抬起来才露出来。
    enum Layer: Equatable { case under, face(raised: Bool, band: Color) }
    let layer: Layer
    let layout: MapTicketsLayout
    let first: Bool, last: Bool
    let inks: PaperInks
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        // 撕线落在整像素上；下边让出侧面，最后一联的右边也让出一线。
        let height = size.height - MapTicketsLayout.side, width = size.width - (last ? pixel : 0), cut = ((width - layout.stub) / pixel).rounded() * pixel
        func piece(_ w: CGFloat, first: Bool, last: Bool) -> Path {
            TicketPiece.cell(CGSize(width: w, height: height), radius: 6 * layout.type, first: first, last: last).outline()
        }
        let body = piece(cut, first: first, last: false), stub = piece(width - cut, first: false, last: last).applying(CGAffineTransform(translationX: cut, y: 0))
        let whole = body.union(stub)
        func side(_ y: CGFloat, _ color: Color) -> TagDrawing.Mark {
            .init(name: "side", path: whole.applying(CGAffineTransform(translationX: last ? pixel : 0, y: y)), color: color)
        }
        guard case .face(let raised, let band) = layer else { return [side(pixel * 2, inks.side), .init(name: "gap", path: whole, color: inks.edge)] }
        // 连着的两边不描纸边，只有点划的撕线。
        let joints = [first ? nil : 0, last ? nil : width].compactMap { $0 as CGFloat? }, tears = [cut] + (raised ? [] : joints), reach = TicketTear.notch + 1
        var out = [side(raised ? 1.5 : pixel * 2, inks.side),
                   .init(name: "paper", path: body, color: inks.paper),
                   .init(name: "stub", path: stub, color: inks.stub),
                   .init(name: "band", path: Path(CGRect(x: 0, y: 0, width: size.width, height: layout.band)).intersection(whole), color: band)]
        let open = Path { p in for x in tears { p.addRect(CGRect(x: x - 1, y: reach, width: 2, height: height - reach * 2)) } }
        out.append(.init(name: "edge", path: whole.strokedPath(StrokeStyle(lineWidth: pixel * 2)).intersection(whole).subtracting(open), color: inks.edge))
        for x in tears {
            out.append(.init(name: "tear", path: TicketTear.column(x: x, height: height), color: inks.tear, line: StrokeStyle(lineWidth: pixel * 2)))
        }
        return out
    }
}

struct MapTickets: View {
    let places: [MapPlace]
    /// 抬起来的是哪一联。
    let raised: String?
    let layout: MapTicketsLayout
    /// 滑到这一联停下了。
    let stop: (MapPlace) -> Void
    let tap: (MapPlace) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition()
    @State private var width: CGFloat = 0
    /// 手指划过：停下来才算选了一联，自己滚过去的不算。
    @State private var dragged = false
    /// 第一次对齐之前不露面，免得看见它跳一下。
    @State private var aligned = false

    /// 第一联居中时左边空多少。前面垫这么宽，第 i 联居中就正好滚到 i 个票宽。
    private var center: CGFloat { max(0, (width - layout.cell.width) / 2) }
    /// 停在哪里：选中的一联居中；一联都没选时第一联靠左，和图名票的左边对齐。
    private var rest: CGFloat {
        if let i = places.firstIndex(where: { $0.id == raised }) { return CGFloat(i) * layout.cell.width }
        return max(0, center - MapTicketsLayout.margin)
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(places.enumerated()), id: \.element.id) { i, place in
                    Button { tap(place) } label: {
                        MapTicket(place: place, first: i == 0, last: i == places.count - 1, raised: place.id == raised, layout: layout)
                    }
                    .buttonStyle(.card)
                    .zIndex(place.id == raised ? 1 : 0)
                }
            }
            .padding(.leading, center)
            // 票少的时候也要滚得到靠左的位置。
            .padding(.trailing, max(center, width - MapTicketsLayout.margin - CGFloat(places.count) * layout.cell.width))
        }
        .scrollTargetBehavior(TicketSnap(cell: layout.cell.width, count: places.count, rest: rest))
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .frame(height: layout.cell.height)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .onScrollPhaseChange { _, phase, context in
            // 快快一划会直接从静止跳到减速，没有按着的那一段；自己滚过去的是 .animating。
            if phase == .interacting || phase == .decelerating { dragged = true }
            guard phase == .idle, dragged else { return }
            dragged = false
            let x = context.geometry.contentOffset.x + context.geometry.contentInsets.leading, i = Int((x / layout.cell.width).rounded())
            if places.indices.contains(i) { stop(places[i]) }
        }
        .onChange(of: raised) { withAnimation(reduceMotion ? nil : .move) { position.scrollTo(x: rest) } }
        // 刚打开、日记读进来、转屏、换字号：等内容排好了再对齐，早了滚不到。
        .onScrollGeometryChange(for: CGSize.self, of: { CGSize(width: $0.contentSize.width.rounded(), height: $0.containerSize.width.rounded()) }) { _, _ in
            Task {
                if !dragged { position.scrollTo(x: rest) }
                if width > 0 { aligned = true }
            }
        }
        .opacity(aligned ? 1 : 0)
        .accessibilityIdentifier("map-tickets")
    }
}

/// 松手后停在一联上：拖过五分之一就去下一联，划得很快才一次过两联，别的都一次一联。
private nonisolated struct TicketSnap: ScrollTargetBehavior {
    let cell: CGFloat
    let count: Int
    /// 自己滚过去的位置：没选中时靠左的那一处不在格子上，别吸走。
    let rest: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard cell > 0, count > 0, abs(target.rect.minX - rest) > 0.5 else { return }
        let from = context.originalTarget.rect.minX, moved = (target.rect.minX - from) / cell
        target.anchor = .topLeading
        guard abs(moved) > 0.2 else {
            target.rect.origin.x = abs(from - rest) < 1 ? rest : (from / cell).rounded() * cell
            return
        }
        let steps: CGFloat = abs(context.velocity.dx) > 1.2 && abs(moved) > 1.5 ? 2 : 1
        target.rect.origin.x = min(max((from / cell).rounded() + (moved > 0 ? steps : -steps), 0), CGFloat(count - 1)) * cell
    }
}

private struct MapTicket: View {
    let place: MapPlace
    let first: Bool, last: Bool, raised: Bool
    let layout: MapTicketsLayout
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme
    @Environment(\.brand) private var brand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let inks = stock(), k = layout.type, dark = scheme == .dark, lit = brand.lit(dark: dark)
        HStack(spacing: 0) {
            StuckStamp(id: place.lead.id, type: k)
                .padding(.leading, 9 * k).padding(.trailing, 10 * k)
            VStack(alignment: .leading, spacing: 2 * k) {
                if let name = place.name {
                    ZStack(alignment: .leading) {
                        // 墨色和主题色两层交叉着换，不跳。
                        Text(verbatim: name).foregroundStyle(inks.ink).opacity(raised ? 0 : 1)
                        Text(verbatim: name).foregroundStyle(lit).opacity(raised ? 1 : 0)
                    }
                    .font(.system(size: 17 * k, weight: .bold)).minimumScaleFactor(0.65)
                }
                Text(verbatim: date).font(.system(size: 12 * k, weight: .semibold, design: .rounded).monospacedDigit()).minimumScaleFactor(0.75)
                    .foregroundStyle(inks.ink.opacity(0.62))
            }
            .lineLimit(1)
            Spacer(minLength: 4 * k)
            stub(k, inks.ink).frame(width: layout.stub)
        }
        .padding(.top, layout.band).padding(.bottom, MapTicketsLayout.side)
        .frame(width: layout.cell.width, height: layout.cell.height)
        .background {
            ZStack {
                // 平常的那张一直在底下：两张都半透明的话会透出后面那层。
                paper(.face(raised: false, band: .glyphTone), inks)
                paper(.face(raised: true, band: lit), inks)
                    .shadow(color: .black.opacity(raised ? dark ? 0.6 : 0.3 : 0), radius: 6, y: 5)
                    .opacity(raised ? 1 : 0)
            }
        }
        .offset(y: raised ? -MapTicketsLayout.lift : 0)
        .background {
            ground(dark)
            paper(.under, inks)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .ticket, value: raised)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Spoken.sentences([place.name, count, date].compactMap { $0 })))
        .accessibilityAddTraits(raised ? .isSelected : [])
    }

    private func paper(_ layer: MapTicketDrawing.Layer, _ inks: PaperInks) -> some View {
        PaperCanvas(drawing: MapTicketDrawing(layer: layer, layout: layout, first: first, last: last, inks: inks, pixel: stock.pixel)).equatable()
    }

    /// 整条纸落在地图上的影子：连着的两边接着画过去再裁齐，联与联之间不断开。藏在纸后面，缺口里看不见它。
    private func ground(_ dark: Bool) -> some View {
        let reach: CGFloat = 14
        return RoundedRectangle(cornerRadius: 5)
            .fill(.black)
            .padding(.vertical, 4)
            .padding(.leading, first ? 1 : -reach).padding(.trailing, last ? 1 : -reach)
            .shadow(color: .black.opacity(dark ? 0.6 : 0.26), radius: 5, y: 4)
            .mask {
                Rectangle().padding(.vertical, -reach * 1.5).padding(.leading, first ? -reach : 0).padding(.trailing, last ? -reach : 0)
            }
            .allowsHitTesting(false)
    }

    /// 票根：篇数，数字在上、单位在下，和定期券的一样。
    private func stub(_ k: CGFloat, _ ink: Color) -> some View {
        let words = Self.split(count)
        return VStack(spacing: -1 * k) {
            Text(verbatim: words.number).font(.system(size: 21 * k, weight: .bold, design: .rounded).monospacedDigit())
            Text(verbatim: words.unit).font(.system(size: 10 * k, weight: .semibold))
        }
        .foregroundStyle(ink)
        .lineLimit(1).minimumScaleFactor(0.4)
        .padding(.horizontal, 3 * k)
    }

    /// “15 篇”“15 entries”拆成数字和单位，单复数跟着译文走。
    private static func split(_ whole: String) -> (number: String, unit: String) {
        guard let first = whole.firstIndex(where: \.isNumber), let last = whole.lastIndex(where: \.isNumber) else { return (whole, "") }
        return (String(whole[first...last]), (whole[..<first] + whole[whole.index(after: last)...]).trimmingCharacters(in: .whitespaces))
    }

    private var count: String { String(localized: "\(place.count) 篇", bundle: .app, locale: .app) }
    /// 不在今年的写上年份。
    private var date: String { place.lead.day.year == DayStamp.today.year ? DiaryDates.short(place.lead.day) : DiaryDates.full(place.lead.day) }
}

extension Color {
    /// 夜里主题色和陆地、墨纸差不多深：选中的一处提亮一截，才比没选中的醒目。
    func lit(dark: Bool) -> Color {
        guard dark else { return self }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0
        UIColor(self).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getHue(&h, saturation: &s, brightness: &b, alpha: nil)
        return Color(hue: h, saturation: min(s, 0.48), brightness: min(b + 0.25, 1))
    }
}
