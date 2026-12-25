import SwiftUI

// 搜索页的一段时间：一张定期券。上沿一条水色的带子写是哪一段时间，票面印有效期的起讫，撕线外的票根是篇数，下沿有检票剪过的口。
// “选择日期”是一张还没填、没剪过的空白票。纸是平涂的，没有底纹。

// MARK: 尺寸

nonisolated struct TimePassLayout: Equatable {
    let size: CGSize
    var type: CGFloat = 1
    var blank = false
    /// 矮的一张：空白票，和它并排的那张。
    var low = false
    /// 能填的那张：两个格子高一些放得下年份，票根宽一些是个按得到的键。
    var form = false

    static func height(low: Bool, type: CGFloat) -> CGFloat { (low ? 58 : 82) * type }
    /// 字比这个还大，一行就放不下两张。
    static let pairLimit: CGFloat = 1.2

    /// 能填的那张字放大以后票根和空隙不跟着一直宽下去：地方留给两个格子。
    var stub: CGFloat { form ? min(58 * type, 74) : (low ? 46 : 36) * type }
    var band: CGFloat { 21 * type }
    var face: CGRect { CGRect(x: 0, y: band, width: size.width - stub, height: size.height - band) }

    /// 起讫两个日子加箭头，字号是 1 时最宽占多少；票窄的时候照着收小。
    private static let datesWidth: CGFloat = 122
    var dates: CGFloat { min(type, (face.width - 10) / Self.datesWidth) }

    /// 检票的剪口：下沿一个“凸”字形的小口。
    var punch: Path {
        let x = 17 * type, y = size.height, w = 9 * type, h = 6.5 * type
        return Path { p in
            p.addLines([CGPoint(x: x, y: y + 2), CGPoint(x: x, y: y - h * 0.5), CGPoint(x: x + w * 0.28, y: y - h * 0.5), CGPoint(x: x + w * 0.28, y: y - h),
                        CGPoint(x: x + w * 0.72, y: y - h), CGPoint(x: x + w * 0.72, y: y - h * 0.5), CGPoint(x: x + w, y: y - h * 0.5), CGPoint(x: x + w, y: y + 2)])
            p.closeSubpath()
        }
    }

    /// 空白票上两个等着填的框，中间隔着箭头。
    var boxes: [CGRect] {
        let gap = form ? min(26 * type, 32) : 34 * type, side = form ? min(10 * type, 12) : 12 * type, w = max((face.width - side * 2 - gap) / 2, 1), h = (form ? 42 : 24) * type, y = face.midY - h / 2
        return [CGRect(x: side, y: y, width: w, height: h), CGRect(x: side + w + gap, y: y, width: w, height: h)]
    }
}

// MARK: 画法

struct TimePassDrawing: PaperDrawing, Equatable {
    let layout: TimePassLayout
    let paper: Color, band: Color
    let inks: PaperInks
    let pixel: CGFloat
    /// 按下去：贴着台面，看不见侧面。
    var pressed = false

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        // 右边、下边让出侧面；撕线落在整像素上。
        let cut = (layout.face.width / pixel).rounded() * pixel, width = size.width - pixel, height = size.height - pixel * 2
        func piece(_ w: CGFloat, first: Bool) -> Path {
            TicketPiece.cell(CGSize(width: w, height: height), radius: 6 * layout.type, first: first, last: !first).outline()
        }
        let punch = layout.blank ? Path() : layout.punch
        let body = piece(cut, first: true).subtracting(punch), stub = piece(width - cut, first: false).applying(CGAffineTransform(translationX: cut, y: 0))
        let whole = body.union(stub)
        var out: [TagDrawing.Mark] = []
        if !pressed { out.append(.init(name: "side", path: whole.applying(CGAffineTransform(translationX: pixel, y: pixel * 2)), color: inks.side)) }
        out.append(.init(name: "paper", path: body, color: paper))
        out.append(.init(name: "stub", path: stub, color: inks.stub))
        out.append(.init(name: "band", path: Path(CGRect(x: 0, y: 0, width: size.width, height: layout.band)).intersection(whole), color: band))
        // 纸边一圈，撕线那一道不描。
        out.append(.init(name: "edge", path: whole.strokedPath(StrokeStyle(lineWidth: pixel * 2)).intersection(whole)
            .subtracting(Path(CGRect(x: cut - 1, y: TicketTear.notch + 1, width: 2, height: height - (TicketTear.notch + 1) * 2))), color: inks.edge))
        out.append(.init(name: "tear", path: TicketTear.column(x: cut, height: height), color: inks.tear, line: StrokeStyle(lineWidth: pixel * 2)))
        if layout.blank {
            for box in layout.boxes {
                out.append(.init(name: "box", path: Path(roundedRect: box, cornerRadius: 3 * layout.type), color: inks.tear, line: StrokeStyle(lineWidth: pixel * 3, dash: [3.4, 2.8])))
            }
        }
        return out
    }
}

/// 从哪天到哪天的箭头。
private struct TimePassArrow: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            let y = size.height / 2, w = size.width
            context.stroke(Path { p in
                p.move(to: CGPoint(x: 1, y: y)); p.addLine(to: CGPoint(x: w - 1.5, y: y))
                p.move(to: CGPoint(x: w - 5.5, y: y - 3.6)); p.addLine(to: CGPoint(x: w - 1.5, y: y)); p.addLine(to: CGPoint(x: w - 5.5, y: y + 3.6))
            }, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

// MARK: 一张

struct TimePass: View {
    let title: String
    /// 起讫那两天；同一天只写一次、不写年份（那年今日）。nil 是空白票。
    let days: ClosedRange<DayStamp>?
    /// 0 就不写。
    let count: Int
    /// 矮的一张：空白票，和它并排的那张。
    var low = false
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardPressed) private var pressed
    /// 水色带子上的字，深浅两套都是藏青。
    static let navy = Color(red: 0x14 / 255, green: 0x24 / 255, blue: 0x3A / 255)

    var body: some View {
        let k = CardType.scale(type), inks = stock(), dark = scheme == .dark
        GeometryReader { proxy in
            let layout = TimePassLayout(size: proxy.size, type: k, blank: days == nil, low: low), face = layout.face
            ZStack(alignment: .topLeading) {
                PaperCanvas(drawing: TimePassDrawing(layout: layout, paper: PlaceStamp.paper(inks, dark: dark), band: .glyphTone, inks: inks, pixel: stock.pixel, pressed: pressed)).equatable()
                    .cardShadow(dark: dark, pressed: pressed)
                Text(verbatim: title)
                    .font(.system(size: 12.5 * k, weight: .bold)).foregroundStyle(Self.navy)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: max(face.width - 16 * k, 0), height: layout.band, alignment: .leading)
                    .offset(x: 10 * k)
                if let days {
                    period(days, layout.dates, inks.ink)
                        .frame(width: max(face.width, 0), height: max(face.height - (low ? 0 : 5 * k), 0))
                        .offset(y: face.minY)
                } else {
                    TimePassArrow(color: inks.ink).frame(width: 18 * k, height: 14 * k)
                        .position(x: (layout.boxes[0].maxX + layout.boxes[1].minX) / 2, y: layout.boxes[0].midY)
                }
                stub(k, inks.ink)
                    .frame(width: layout.stub, height: max(face.height, 0))
                    .offset(x: face.maxX, y: face.minY)
            }
        }
        .frame(height: TimePassLayout.height(low: low, type: k))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func period(_ days: ClosedRange<DayStamp>, _ k: CGFloat, _ ink: Color) -> some View {
        HStack(alignment: .bottom, spacing: 4 * k) {
            if days.lowerBound == days.upperBound {
                day(days.lowerBound, k, ink, year: false)
            } else {
                day(days.lowerBound, k, ink)
                TimePassArrow(color: ink).frame(width: 15 * k, height: 20 * k)
                day(days.upperBound, k, ink)
            }
        }
    }

    private func day(_ day: DayStamp, _ k: CGFloat, _ ink: Color, year: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: -1 * k) {
            if year {
                Text(verbatim: DiaryDates.year(day.date)).font(.system(size: 9.5 * k, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(ink.opacity(0.62))
            }
            Text(verbatim: DiaryDates.postmark(day.date)).font(.system(size: 17.5 * k, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(ink)
        }
        .fixedSize()
    }

    /// 票根：篇数，数字在上、单位在下；空白票是一页等着写的日历。
    @ViewBuilder private func stub(_ k: CGFloat, _ ink: Color) -> some View {
        if days == nil {
            Image("glyph.calendar.plus").font(.system(size: 20 * k, weight: .semibold))
                .symbolRenderingMode(.palette).foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
        } else if count > 0 {
            let words = Self.split(String(localized: "\(count) 篇", bundle: .app, locale: .app)), size = low ? k * 0.85 : k
            VStack(spacing: -1 * size) {
                Text(verbatim: words.number).font(.system(size: 20 * size, weight: .bold, design: .rounded).monospacedDigit())
                Text(verbatim: words.unit).font(.system(size: 10 * size, weight: .semibold))
            }
            .foregroundStyle(ink)
            .lineLimit(1).minimumScaleFactor(0.4)
            .padding(.horizontal, 3 * k)
        }
    }

    /// “15 篇”“15 entries”拆成数字和单位，单复数跟着译文走。
    private static func split(_ whole: String) -> (number: String, unit: String) {
        guard let first = whole.firstIndex(where: \.isNumber), let last = whole.lastIndex(where: \.isNumber) else { return (whole, "") }
        let unit = whole[..<first] + whole[whole.index(after: last)...]
        return (String(whole[first...last]), unit.trimmingCharacters(in: .whitespaces))
    }

    /// 最近 30 天，11月25日至12月25日，2 篇
    private var spoken: String {
        guard let days else { return title }
        let period = DiaryDates.range(days.lowerBound, days.upperBound)
        return count > 0 ? String(localized: "\(title)，\(period)，\(count) 篇", bundle: .app, locale: .app)
            : String(localized: "\(title)，\(period)", bundle: .app, locale: .app)
    }
}

// MARK: 能填的空白票

/// 填的是哪一头。
enum DateEnd: String, Identifiable {
    case start, end
    var id: String { rawValue }
}

/// “选择日期”是一张自己填的定期券：左右两格各填一头，只填一头也行；撕线外的票根是检索键。
struct DateForm: View {
    let title: String
    let from: DayStamp?
    let to: DayStamp?
    /// 正在填的那一格描主题色。
    var active: DateEnd? = nil
    let pick: (DateEnd) -> Void
    let search: () -> Void
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme
    @Environment(\.brand) private var brand

    var body: some View {
        let k = CardType.scale(type), inks = stock(), dark = scheme == .dark, ready = from != nil || to != nil
        GeometryReader { proxy in
            let layout = TimePassLayout(size: proxy.size, type: k, blank: true, form: true), face = layout.face, boxes = layout.boxes
            ZStack(alignment: .topLeading) {
                PaperCanvas(drawing: TimePassDrawing(layout: layout, paper: PlaceStamp.paper(inks, dark: dark), band: .glyphTone, inks: inks, pixel: stock.pixel)).equatable()
                    .cardShadow(dark: dark, pressed: false)
                Text(verbatim: title)
                    .font(.system(size: 12.5 * k, weight: .bold)).foregroundStyle(TimePass.navy)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: max(face.width - 16 * k, 0), height: layout.band, alignment: .leading)
                    .offset(x: 10 * k)
                    .accessibilityAddTraits(.isHeader)
                box(.start, from, boxes[0], k, inks.ink)
                TimePassArrow(color: inks.ink).frame(width: 16 * k, height: 14 * k)
                    .position(x: (boxes[0].maxX + boxes[1].minX) / 2, y: boxes[0].midY)
                box(.end, to, boxes[1], k, inks.ink)
                Button(action: search) {
                    ZStack {
                        if ready {
                            RoundedRectangle(cornerRadius: 5 * k, style: .continuous).fill(brand).padding(6 * k)
                            Image("glyph.search").font(.system(size: 21 * k, weight: .semibold)).symbolRenderingMode(.monochrome).foregroundStyle(.white)
                        } else {
                            Image("glyph.search").font(.system(size: 21 * k, weight: .semibold))
                                .symbolRenderingMode(.palette).foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
                        }
                    }
                    .frame(width: layout.stub, height: max(face.height, 0))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .offset(x: face.maxX, y: face.minY)
                .accessibilityLabel(Text("检索"))
            }
        }
        .frame(height: TimePassLayout.height(low: false, type: k))
    }

    private func box(_ end: DateEnd, _ day: DayStamp?, _ rect: CGRect, _ k: CGFloat, _ ink: Color) -> some View {
        let on = active == end, shape = RoundedRectangle(cornerRadius: 3 * k, style: .continuous)
        return Button { pick(end) } label: {
            ZStack {
                if on {
                    shape.fill(Color.canvas)
                    shape.fill(brand.opacity(0.10))
                    shape.strokeBorder(brand, lineWidth: 1.5)
                }
                if let day {
                    VStack(spacing: -1 * k) {
                        Text(verbatim: DiaryDates.year(day.date)).font(.system(size: 9.5 * k, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(ink.opacity(0.62))
                        Text(verbatim: DiaryDates.postmark(day.date)).font(.system(size: 17.5 * k, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(ink)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .frame(width: rect.width, height: rect.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .offset(x: rect.minX, y: rect.minY)
        .accessibilityLabel(end == .start ? Text("开始日期") : Text("结束日期"))
        .accessibilityValue(Text(verbatim: day.map(DiaryDates.full) ?? ""))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
