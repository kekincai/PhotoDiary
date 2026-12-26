import MapKit
import SwiftUI

// 地图上选中一处时底下出的那张票：票面、撕线、票根，上沿一条水色带。平时底下什么都没有，整屏是地图；
// 点图上哪枚票，出哪一处的票，再点这张票进去。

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

nonisolated struct MapTicketLayout: Equatable {
    static let largest: CGFloat = 1.45
    /// 票离屏幕边多远，和左上角那枚纸钮一样。
    static let margin: CGFloat = 16
    /// 票底让给侧面的一线。
    static let side: CGFloat = 2

    let type: CGFloat
    /// 宽屏上是定宽的一张；手机上横贯一屏。
    let wide: Bool
    /// 横着的 iPad：票在左下一角，标签栏在它右边。竖着的 iPad 上票居中，立在标签栏上面，和手机一样。
    let corner: Bool
    let width: CGFloat
    var height: CGFloat { 74 * type }
    /// 右端的票根，和定期券的一样宽；上沿的色带是它那条的一小截。
    var stub: CGFloat { 36 * type }
    var band: CGFloat { 5 * type }

    /// `room`：地图有多宽。
    init(type: CGFloat = 1, room: CGFloat) {
        self.type = min(max(type, 1), Self.largest)
        wide = room >= 700
        corner = room >= SpreadLayout.spreadWidth
        width = wide ? 300 * self.type : max(room - Self.margin * 2, 120)
    }
}

/// 一张票：票面、撕线、票根，上沿一条水色带。
struct MapTicketDrawing: PaperDrawing, Equatable {
    let layout: MapTicketLayout
    let inks: PaperInks
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        // 撕线落在整像素上；下边、右边让出侧面的一线。
        let height = size.height - MapTicketLayout.side, width = size.width - pixel, cut = ((width - layout.stub) / pixel).rounded() * pixel
        func piece(_ w: CGFloat, first: Bool, last: Bool) -> Path {
            TicketPiece.cell(CGSize(width: w, height: height), radius: 6 * layout.type, first: first, last: last).outline()
        }
        let body = piece(cut, first: true, last: false), stub = piece(width - cut, first: false, last: true).applying(CGAffineTransform(translationX: cut, y: 0))
        let whole = body.union(stub), reach = TicketTear.notch + 1
        // 票面和票根之间不描纸边，只有点划的撕线。
        let open = Path(CGRect(x: cut - 1, y: reach, width: 2, height: height - reach * 2))
        let water = Color.glyphTone
        return [.init(name: "side", path: whole.applying(CGAffineTransform(translationX: pixel, y: pixel * 2)), color: inks.side),
                .init(name: "paper", path: body, color: inks.paper),
                .init(name: "stub", path: stub, color: inks.stub),
                .init(name: "band", path: Path(CGRect(x: 0, y: 0, width: size.width, height: layout.band)).intersection(whole), color: water),
                .init(name: "edge", path: whole.strokedPath(StrokeStyle(lineWidth: pixel * 2)).intersection(whole).subtracting(open), color: inks.edge),
                .init(name: "tear", path: TicketTear.column(x: cut, height: height), color: inks.tear, line: StrokeStyle(lineWidth: pixel * 2))]
    }
}

struct MapTicket: View {
    let place: MapPlace
    let layout: MapTicketLayout
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let inks = stock(), k = layout.type, dark = scheme == .dark
        HStack(spacing: 0) {
            StuckStamp(id: place.lead.id, type: k)
                .padding(.leading, 9 * k).padding(.trailing, 10 * k)
            VStack(alignment: .leading, spacing: 2 * k) {
                if let name = place.name {
                    Text(verbatim: name).font(.system(size: 17 * k, weight: .bold)).minimumScaleFactor(0.65)
                        .foregroundStyle(inks.ink)
                }
                Text(verbatim: date).font(.system(size: 12 * k, weight: .semibold, design: .rounded).monospacedDigit()).minimumScaleFactor(0.75)
                    .foregroundStyle(inks.ink.opacity(0.62))
            }
            .lineLimit(1)
            Spacer(minLength: 4 * k)
            stub(k, inks.ink).frame(width: layout.stub)
        }
        .padding(.top, layout.band).padding(.bottom, MapTicketLayout.side)
        .frame(width: layout.width, height: layout.height)
        .background {
            // 纸落在地图上的影子，藏在纸后面，缺口里看不见它。
            RoundedRectangle(cornerRadius: 5)
                .fill(.black)
                .padding(.vertical, 4).padding(.horizontal, 1)
                .shadow(color: .black.opacity(dark ? 0.6 : 0.26), radius: 5, y: 4)
            PaperCanvas(drawing: MapTicketDrawing(layout: layout, inks: inks, pixel: stock.pixel)).equatable()
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Spoken.sentences([place.name, count, date].compactMap { $0 })))
        .accessibilityIdentifier("map-ticket")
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
