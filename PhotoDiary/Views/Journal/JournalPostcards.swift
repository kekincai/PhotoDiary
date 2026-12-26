import Photos
import SealKit
import NaturalLanguage
import SwiftUI

// 列表里的一篇是一张明信片的收信面：照片贴在卡上，旁边（或下面）是通信栏——
// 邮编小方格里是拍摄地的邮编，右上角一枚小邮票、面值是这天的日子，邮戳压着票的一角，正文写在横格上。
// 每月第一篇照片在上、通信栏在下；其余各篇照片在左。月份标题是版铭。

// MARK: 版面

/// 一张卡上每样东西在哪。先把正文断好行，才知道卡片多高。
struct ReplyCardLayout {
    let size: CGSize
    /// 纸上的照片。
    let photo: CGRect
    /// 照片和通信栏之间那道线的两头。
    let divider: (CGPoint, CGPoint)
    /// 邮票、邮戳、方格一起放大的倍数。
    let k: CGFloat
    let boxes: CGPoint
    let boxCell: CGSize
    let place: CGRect
    let stamp: CGRect
    let mark: CGPoint
    let markScale: CGFloat
    let writing: CGPoint
    let lines: [CardWriting.Line]
    let pitch: CGFloat
    let font: UIFont
    /// 只有标签的一篇：荷札代替正文，不画格线。
    let tagsWidth: CGFloat

    static let margin: CGFloat = 10, leadMargin: CGFloat = 12

    /// 钢印压在邮票上：印心落在邮票的下沿，上半压着票，下半压在卡纸上。
    var sealSide: CGFloat { stamp.width }
    var sealCenter: CGPoint { CGPoint(x: stamp.midX + stamp.width * 0.04, y: stamp.maxY) }

    /// 戳的圆心在票的左下角外面一点：只压着票的一角，票面和齿孔都看得见。
    private static func mark(on stamp: CGRect, k: CGFloat) -> CGPoint { CGPoint(x: stamp.minX - 8 * k, y: stamp.maxY + 5 * k) }

    /// 照片在左，通信栏在右。`photo` 是照片在纸上多大；字多时卡片会比它高，横的照片跟着长高，竖的保持比例。
    /// `height`：宽屏上并排的卡要一样高——卡就是这么高，横格一直画到底，字最多写到倒数第二格。`text`：大卡上字大一号。
    static func wide(entry: DiaryEntry, width: CGFloat, photo base: CGSize, k: CGFloat = 1, type: CGFloat, limit: Int = 3, height fixed: CGFloat? = nil, text: CGFloat = 13.5) -> ReplyCardLayout {
        let m = margin, portrait = PhotoShape(entry) == .portrait
        let left = m + base.width + 17, room = width - left - 13
        let stamp = CGRect(x: width - m - 36 * k, y: m, width: 36 * k, height: 43 * k)
        let mark = mark(on: stamp, k: k), radius = Postmark.diameter / 2 * k
        let cell = PostalBoxes.cell(fitting: stamp.minX - left - 6, tallest: 17 * k)
        let placeHeight = 17 * type, place = CGRect(x: left, y: m + 3 + cell.height + 6, width: mark.x - radius - 6 - left, height: placeHeight)
        let top = max(mark.y + radius - 2, place.maxY + 2), font = CardWriting.font(text), pitch = max(text > 14 ? 25 : 21, font.lineHeight * 1.3)
        let fill = fixed.map { max(2, Int(($0 - m - 1 - top) / pitch)) }
        let lines = CardWriting.lines(entry, limit: fill.map { min($0 - 1, limit + 4) } ?? limit + (portrait ? 1 : 0), font: font) { _ in room }
        // 横格比字多一行；最多的那种卡不再多画，横的卡片高矮都一样。
        let ruled = fill ?? min(lines.count + 1, limit + 1 + (portrait ? 1 : 0))
        let height = max(fixed ?? 0, base.height + m * 2, top + pitch * CGFloat(ruled) + m + 1)
        let size = CGSize(width: width, height: height)
        let photo = CGRect(x: m, y: m, width: base.width, height: portrait ? base.height : height - m * 2)
            .offsetBy(dx: 0, dy: portrait ? (height - m * 2 - base.height) / 2 : 0)
        let x = m + base.width + 8.5
        return ReplyCardLayout(size: size, photo: photo, divider: (CGPoint(x: x, y: m + 2), CGPoint(x: x, y: height - m - 2)), k: k,
                               boxes: CGPoint(x: left, y: m + 3), boxCell: cell, place: place, stamp: stamp, mark: mark, markScale: k,
                               writing: CGPoint(x: left, y: top), lines: CardWriting.ruled(lines, count: ruled) { _ in room }, pitch: pitch, font: font, tagsWidth: room)
    }

    /// 照片在上，通信栏在下，整张卡正好 `height` 高：照片让出字要的地方，剩下的都是它的（裁着贴）。
    static func tall(entry: DiaryEntry, width: CGFloat, height: CGFloat, type: CGFloat, limit: Int = 5) -> ReplyCardLayout {
        let natural = tall(entry: entry, width: width, maxPhotoHeight: height, type: type, stacked: false, limit: limit, crop: true)
        let photo = max(120, natural.photo.height + height - natural.size.height)
        return tall(entry: entry, width: width, maxPhotoHeight: photo, type: type, stacked: false, limit: limit, crop: true, exact: true)
    }

    /// 照片在上，通信栏在下，至少 `least` 高——并排的两张要一样高：矮的那张横格多画几行，不够一行的零头让给照片。
    static func tall(entry: DiaryEntry, width: CGFloat, maxPhotoHeight: CGFloat, type: CGFloat, limit: Int, least: CGFloat) -> ReplyCardLayout {
        func make(_ more: Int, photo: CGFloat? = nil) -> ReplyCardLayout {
            tall(entry: entry, width: width, maxPhotoHeight: photo ?? maxPhotoHeight, type: type, stacked: false, limit: limit, exact: photo != nil, more: more)
        }
        var card = make(0), more = 0
        while more < 12 {
            let next = make(more + 1)
            guard next.size.height <= least + 0.5 else { break }
            (card, more) = (next, more + 1)
        }
        let slack = least - card.size.height
        return slack > 0.5 ? make(more, photo: card.photo.height + slack) : card
    }

    /// 照片在上，通信栏在下。竖的照片右边空出一条，邮票贴在那里；`stacked` 是辅助功能大字号：地名自己占一行。
    /// `crop`：照片不论横竖都占满卡宽；`exact`：照片就是 `maxPhotoHeight` 这么高；`more`：横格多画几行。
    static func tall(entry: DiaryEntry, width: CGFloat, maxPhotoHeight: CGFloat, type: CGFloat, stacked: Bool, limit: Int = 3, crop: Bool = false, exact: Bool = false, more: Int = 0) -> ReplyCardLayout {
        let m = leadMargin, k: CGFloat = stacked ? 1.5 : 1.28, inner = width - m * 2
        let ratio = PhotoShape.ratio(entry), beside = PhotoShape(entry) == .portrait && !stacked && !crop
        let stampSize = CGSize(width: 36 * k, height: 43 * k)
        var photo = CGSize(width: inner, height: exact ? maxPhotoHeight : min(inner / ratio, maxPhotoHeight))
        if crop {
            // 占满卡宽。
        } else if beside {
            let most = inner - stampSize.width - 30 * k
            photo.width = min(most, maxPhotoHeight * ratio)
            photo.height = photo.width / ratio
        } else if PhotoShape(entry) == .portrait {
            photo.width = min(inner, maxPhotoHeight * ratio)
        }
        let bottom = m + photo.height, line = bottom + 11
        let stamp = CGRect(origin: CGPoint(x: width - m - stampSize.width, y: beside ? m : line + 11), size: stampSize)
        let mark = mark(on: stamp, k: k), radius = Postmark.diameter / 2 * k * 0.86
        let cell = CGSize(width: 16 * (stacked ? 1.2 : 1), height: 21 * (stacked ? 1.2 : 1)), row = line + 12
        let boxesWidth = PostalBoxes.width(PostalBoxes.usual, cell: cell), edge = beside ? width - m - 2 : mark.x - radius - 8
        let place = stacked ? CGRect(x: m + 2, y: row + cell.height + 8, width: edge - m - 2, height: 17 * type)
                            : CGRect(x: m + 2 + boxesWidth + 10, y: row, width: edge - m - 12 - boxesWidth, height: cell.height)
        let font = CardWriting.font(16), pitch = max(26, font.lineHeight * 1.32), room = inner - 4
        // 没有地点的一篇不画邮编格，字往上提一行。
        let top = stacked ? max(mark.y + radius, place.maxY) + 2 : entry.placeName == nil ? row + 2 : row + cell.height + 5
        // 戳还在旁边的那几行短一点，绕开它。
        func fits(_ i: Int) -> CGFloat { beside || top + pitch * CGFloat(i) + 4 > mark.y + radius ? room : mark.x - radius - 8 - (m + 2) }
        let lines = CardWriting.lines(entry, limit: limit, font: font, width: fits)
        let ruled = lines.count + 1 + more, end = top + pitch * CGFloat(ruled) + m + 1
        let size = CGSize(width: width, height: beside ? end : max(end, mark.y + radius + m))
        let x = beside ? m : m + (inner - photo.width) / 2
        return ReplyCardLayout(size: size, photo: CGRect(origin: CGPoint(x: x, y: m), size: photo), divider: (CGPoint(x: m, y: line), CGPoint(x: width - m, y: line)), k: k,
                               boxes: CGPoint(x: m + 2, y: row), boxCell: cell, place: place, stamp: stamp, mark: mark, markScale: k * 0.86,
                               writing: CGPoint(x: m + 2, y: top), lines: CardWriting.ruled(lines, count: ruled, width: fits), pitch: pitch, font: font, tagsWidth: fits(0))
    }
}

/// 照片贴在卡上是横着还是竖着。竖的按原来的比例整张贴，横的裁到格子里。
nonisolated enum PhotoShape {
    case landscape, portrait

    init(_ entry: DiaryEntry) { self = entry.aspectRatio < 0.9 ? .portrait : .landscape }

    /// 贴在头条上的比例：长图、全景收一收。
    static func ratio(_ entry: DiaryEntry) -> CGFloat {
        entry.pixelWidth > 0 && entry.pixelHeight > 0 ? min(max(entry.aspectRatio, 0.56), 2.4) : 4 / 3
    }

    /// 余篇的照片多大。
    static func rowSize(_ entry: DiaryEntry) -> CGSize {
        switch PhotoShape(entry) {
        case .landscape: CGSize(width: 168, height: 160)
        case .portrait: CGSize(width: 192 * max(ratio(entry), 0.56), height: 192)
        }
    }
}

// MARK: 正文

/// 写在横格上的正文：自己断行，才能一行一行落在格线上。
struct CardWriting: View {
    struct Line: Equatable {
        var width: CGFloat
        /// 后来写的那段，开头是“3 年后”。
        var lead = ""
        var text = ""
    }

    let lines: [Line]
    let pitch: CGFloat
    let font: UIFont
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Canvas { context, _ in
            for (i, line) in lines.enumerated() {
                let y = pitch * CGFloat(i + 1) - 0.5
                context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: line.width, y: y)) },
                               with: .color(Color.glyphTone.opacity(contrast == .increased ? 1 : 0.6)), lineWidth: 0.7)
                var words = AttributedString(line.lead)
                words.font = Font(Self.bold(font))
                words.foregroundColor = .inkSecondary
                var rest = AttributedString(line.text)
                rest.font = Font(font)
                rest.foregroundColor = .ink
                let drawn = context.resolve(Text(words + rest))
                context.draw(drawn, at: CGPoint(x: 1, y: y - pitch * 0.21 - drawn.firstBaseline(in: CGSize(width: 2000, height: 400))), anchor: .topLeading)
            }
        }
        .frame(width: lines.map(\.width).max() ?? 0, height: pitch * CGFloat(lines.count) + 1)
    }

    static func font(_ size: CGFloat) -> UIFont { DiaryFonts.shared.uiFont(size: size) }
    private static func bold(_ font: UIFont) -> UIFont { .systemFont(ofSize: font.pointSize * 0.92, weight: .semibold) }

    /// 第一次写的（第一句连着余文），写过不止一次的再另起一行接最近那段。
    static func lines(_ entry: DiaryEntry, limit: Int, font: UIFont, width: (Int) -> CGFloat) -> [Line] {
        let excerpt = DiaryExcerpt(entry)
        guard !excerpt.isTagsOnly, !excerpt.title.isEmpty else { return [] }
        guard let later = excerpt.later else {
            // 第一句和余文是从同一段里切开的，接回去；西文句子之间补上空格。
            let gap = excerpt.title.last?.isASCII == true && !excerpt.rest.isEmpty ? " " : ""
            return fold(lead: "", excerpt.title + gap + excerpt.rest, limit: limit, font: font, from: 0, width: width)
        }
        let first = fold(lead: "", excerpt.title, limit: max(1, limit - 2), font: font, from: 0, width: width)
        return first + fold(lead: later.when + "  ", later.text, limit: limit - first.count, font: font, from: first.count, width: width)
    }

    /// 补上没写字的空格线，一共 `count` 行。
    static func ruled(_ lines: [Line], count: Int, width: (Int) -> CGFloat) -> [Line] {
        lines + (lines.count..<max(count, lines.count)).map { Line(width: width($0)) }
    }

    private static func fold(lead: String, _ text: String, limit: Int, font: UIFont, from: Int, width: (Int) -> CGFloat) -> [Line] {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        let whole = NSMutableAttributedString(string: lead, attributes: [.font: bold(font)])
        whole.append(NSAttributedString(string: flat, attributes: [.font: font]))
        let setter = CTTypesetterCreateWithAttributedString(whole), string = whole.string as NSString, head = (lead as NSString).length
        var start = 0, out: [Line] = []
        while start < string.length, out.count < limit {
            let room = width(from + out.count)
            var range = NSRange(location: start, length: max(1, CTTypesetterSuggestLineBreak(setter, start, Double(room - 2))))
            if out.count < limit - 1 { range.length = tidy(range, in: string) - range.location }
            start = range.upperBound
            var line = Line(width: room)
            if range.location < head {
                line.lead = string.substring(with: NSRange(location: range.location, length: min(range.length, head - range.location)))
                range = NSRange(location: min(head, range.upperBound), length: max(0, range.upperBound - head))
            }
            line.text = string.substring(with: range)
            if out.count == limit - 1, start < string.length {
                func measure(_ s: String) -> CGFloat { (line.lead as NSString).size(withAttributes: [.font: bold(font)]).width + (s as NSString).size(withAttributes: [.font: font]).width }
                while !line.text.isEmpty, measure(line.text + "…") > room - 2 { line.text.removeLast() }
                line.text += "…"
            }
            out.append(line)
        }
        return out
    }

    /// 系统给的断行是“排满就换”，这里回头让一两个字下去：不把一个词拆在两行，段末不剩孤零零的一个字。返回这一行该在哪里断。
    /// 只往前挪，最多让三个字，所以行尾会短一点，不会排不下。
    private static func tidy(_ range: NSRange, in string: NSString) -> Int {
        var end = range.upperBound
        guard end < string.length, range.length > 4 else { return end }
        // 词：断在词的中间、而且词头就在这一行的最后两个字里，整个词一起下去。
        let from = max(range.location, end - 8), near = string.substring(with: NSRange(location: from, length: min(string.length, end + 8) - from))
        words.string = near
        let at = String.Index(utf16Offset: end - from, in: near)
        if at < near.endIndex {
            let word = NSRange(words.tokenRange(at: at), in: near)
            let head = from + word.location
            if head < end, end - head <= 2, head > range.location + 2, near[at].isLetter { end = head }
        }
        // 孤字：剩下的不到两个字（标点不算），这一行再让一个字下去。
        let left = string.substring(from: end).filter { !$0.isPunctuation && !$0.isWhitespace }.count
        if left < 2, end == range.upperBound, end - range.location > 2 {
            end = string.rangeOfComposedCharacterSequence(at: end - 1).location
        }
        // 开引号、开括号不留在行尾。
        while end - range.location > 2, let last = string.substring(with: string.rangeOfComposedCharacterSequence(at: end - 1)).first, "“‘「『（《〈【".contains(last) {
            end = string.rangeOfComposedCharacterSequence(at: end - 1).location
        }
        return end
    }

    private static let words = NLTokenizer(unit: .word)
}

// MARK: 邮编

/// 邮编的小方格：日本的 3 格加 4 格，前面一个邮便记号；别处有几位排几格。没有邮编的留着空格子。
struct PostalBoxes: View {
    let postal: PostalCode?
    let cell: CGSize
    @Environment(\.colorSchemeContrast) private var contrast

    static let usual = PostalCode(country: "JP", code: "")
    private static let gap: CGFloat = 1.6, split: CGFloat = 6

    private static func count(_ postal: PostalCode) -> Int { postal.characters.isEmpty ? PostalCode.japaneseLength : postal.characters.count }
    private static func mark(_ cell: CGSize) -> CGFloat { cell.width * 1.1 }
    private static func sign(_ postal: PostalCode) -> Bool { postal.isJapanese }
    /// 中间断开的地方：日本的在第三格后面；没查到的照日本的样子空着。
    private static func breaks(_ postal: PostalCode) -> Bool { postal.isJapanese || postal.characters.isEmpty }

    static func width(_ postal: PostalCode, cell: CGSize) -> CGFloat {
        CGFloat(count(postal)) * (cell.width + gap) - gap + (breaks(postal) ? split : 0) + (sign(postal) ? mark(cell) + 4 : 0)
    }

    /// 日本那种最长的一排（记号加七格）放得进 `room` 的格子。
    static func cell(fitting room: CGFloat, tallest: CGFloat) -> CGSize {
        let width = min((room - gap * 6 - split - 4) / (7 + 1.1), tallest * 0.77)
        return CGSize(width: width, height: width / 0.77)
    }

    var body: some View {
        let postal = postal ?? PostalCode(country: nil, code: nil), signed = Self.sign(postal), letters = postal.characters
        Canvas { context, _ in
            let line = contrast == .increased ? Color.ink : .glyphTone
            var x: CGFloat = 0
            if signed {
                context.stroke(Self.postMark(CGRect(x: 0.7, y: cell.height * 0.16, width: Self.mark(cell) - 1.4, height: cell.height * 0.7)), with: .color(line), style: StrokeStyle(lineWidth: max(1.3, cell.width * 0.13)))
                x = Self.mark(cell) + 4
            }
            for i in 0..<Self.count(postal) {
                if i == 3, Self.breaks(postal) {
                    context.fill(Path(CGRect(x: x + 0.6, y: cell.height / 2 - 0.5, width: Self.split - 2.8, height: 1)), with: .color(line))
                    x += Self.split
                }
                let box = CGRect(x: x + 0.5, y: 0.5, width: cell.width - 1, height: cell.height - 1)
                context.stroke(Path(box), with: .color(line), lineWidth: 1)
                if i < letters.count {
                    context.draw(Text(verbatim: String(letters[i])).font(.system(size: cell.height * 0.74, weight: .semibold, design: .rounded)).foregroundStyle(Color.ink), at: CGPoint(x: box.midX, y: box.midY))
                }
                x += cell.width + Self.gap
            }
        }
        .frame(width: Self.width(postal, cell: cell), height: cell.height)
    }

    /// 邮便记号：两横，下面一横正中一竖。
    private static func postMark(_ box: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: box.minX, y: box.minY)); path.addLine(to: CGPoint(x: box.maxX, y: box.minY))
            let second = box.minY + box.height * 0.36
            path.move(to: CGPoint(x: box.minX, y: second)); path.addLine(to: CGPoint(x: box.maxX, y: second))
            path.move(to: CGPoint(x: box.midX, y: second)); path.addLine(to: CGPoint(x: box.midX, y: box.maxY))
        }
    }
}

// MARK: 邮票和戳

/// 小邮票：齿孔是真缺口，票面印这天的日子，底下几道水纹。盖了日期印的那张不再印数字。
struct DayStampMark: View {
    let day: Int?
    var width: CGFloat = 36
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark, k = width / 36
        Canvas { context, canvas in
            context.fill(StampEdge(radius: 1.75 * k).path(in: CGRect(origin: .zero, size: canvas)), with: .color(dark ? Color(red: 0.86, green: 0.89, blue: 0.92) : .white))
            let face = CGRect(origin: .zero, size: canvas).insetBy(dx: 4.2 * k, dy: 4.2 * k)
            context.fill(Path(face), with: .color(.glyphTone))
            var water = context
            water.clip(to: Path(face))
            for row in 0..<(day == nil ? 7 : 3) {
                var wave = Path()
                for i in 0...40 {
                    let x = face.minX + face.width * CGFloat(i) / 40, y = face.maxY - (3 + CGFloat(row) * 3.6) * k + sin(x / k * 0.75 + CGFloat(row) * 1.6) * 0.9 * k
                    if i == 0 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
                }
                water.stroke(wave, with: .color(.white.opacity(0.75)), lineWidth: 0.9 * k)
            }
            if let day {
                context.draw(Text(verbatim: "\(day)").font(.system(size: 16.5 * k, weight: .heavy, design: .rounded)).foregroundStyle(.white),
                             at: CGPoint(x: face.midX, y: face.minY + 11.5 * k))
            }
        }
        .frame(width: width, height: width * 43 / 36)
        .shadow(color: Color.ink.opacity(dark ? 0 : 0.55), radius: 0.9, y: 0.5)
    }
}

// MARK: 一张卡

struct ReplyCard<Photo: View>: View {
    let entry: DiaryEntry
    let layout: ReplyCardLayout
    var today = DayStamp.today
    var namespace: Namespace.ID? = nil
    @ViewBuilder let photo: Photo
    @ScaledMetric(relativeTo: .footnote) private var type: CGFloat = 1
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardPressed) private var pressed

    var body: some View {
        let inks = stock(), dark = scheme == .dark, sealed = SealPlaces.sealsDate(of: entry, today: today)
        ZStack(alignment: .topLeading) {
            // 钢印只压它碰到的两样：卡纸（一色的，只有明暗）和邮票。字和格子不进着色器。
            SteelSealLight(side: layout.sealSide).position(layout.sealCenter)
            photo
                .frame(width: layout.photo.width, height: layout.photo.height)
                .clipped()
                .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5).allowsHitTesting(false) }
                .overlay(alignment: .bottomLeading) { MediaBadge(kind: entry.mediaKind).padding(7) }
                .zoomSource(entry.id, in: namespace, cornerRadius: 1)
                .offset(x: layout.photo.minX, y: layout.photo.minY)
            Path { $0.move(to: layout.divider.0); $0.addLine(to: layout.divider.1) }.stroke(Color.glyphTone, lineWidth: 1)
            if let place = entry.placeName {
                PostalBoxes(postal: entry.postalCode.map(PostalCode.init(stored:)), cell: layout.boxCell).offset(x: layout.boxes.x, y: layout.boxes.y)
                Text(verbatim: place)
                    .font(.system(size: 12 * type * (layout.k > 1 ? 1.1 : 1), weight: .semibold))
                    .foregroundStyle(Color.inkSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: max(0, layout.place.width), height: layout.place.height, alignment: .leading)
                    .offset(x: layout.place.minX, y: layout.place.minY)
            }
            DayStampMark(day: sealed ? nil : entry.day.day, width: layout.stamp.width)
                .steelSeal(at: CGPoint(x: layout.sealCenter.x - layout.stamp.minX, y: layout.sealCenter.y - layout.stamp.minY), side: layout.sealSide)
                .offset(x: layout.stamp.minX, y: layout.stamp.minY)
            if sealed {
                DateSeal(String(entry.day.day), width: 48 * layout.markScale, style: SealInk.Style(tone: dark ? .dark : .light)).position(layout.mark)
            } else {
                mark(ink: inks.ink)
            }
            if entry.displaySegments.isEmpty, !entry.tags.isEmpty {
                FlowLayout(spacing: 6) { ForEach(entry.tags, id: \.self) { TagLabel(name: $0, size: .small) } }
                    .frame(width: layout.tagsWidth, height: layout.size.height - layout.writing.y - 8, alignment: .topLeading)
                    .clipped()
                    .offset(x: layout.writing.x, y: layout.writing.y + 4)
            } else {
                CardWriting(lines: layout.lines, pitch: layout.pitch, font: layout.font).offset(x: layout.writing.x, y: layout.writing.y)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .postcardPaper(pressed: pressed)
    }

    /// 戳在纸上和在票上是两种墨：深色下纸是暗的，票还是白的。
    private func mark(ink: Color) -> some View {
        ZStack(alignment: .topLeading) {
            Postmark.Ink.onPaper(ink)
            Group { Color.black.blendMode(.destinationOut); Postmark.Ink.onStamp(night: false) }
                .frame(width: layout.stamp.width, height: layout.stamp.height)
                .offset(x: layout.stamp.minX, y: layout.stamp.minY)
        }
        .compositingGroup()
        .mask {
            Postmark(place: Postmark.legend(for: entry), date: DiaryDates.postmark(entry.displayDate), year: DiaryDates.year(entry.displayDate), scale: layout.markScale)
                .position(layout.mark)
        }
        .allowsHitTesting(false)
    }
}

// MARK: 版铭

/// 月份标题：大号月份、年份，跟着一枚小票根写着几篇。底下不画线也不打孔，月份之间靠留白分开。
/// 列表和照片视图用同一块。
struct MonthPlate: View {
    let date: Date
    let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // 辅助功能大字号时一行放不下：票根换到下一行。
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 12))
        Group {
            layout {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(DiaryDates.monthName(date))
                        .font(.diary(30, bold: true, relativeTo: .title))
                        .foregroundStyle(Color.ink)
                    Text(DiaryDates.year(date))
                        .font(.subheadline.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                        .foregroundStyle(Color.meta)
                        .fixedSize()
                }
                CountStub(count: count)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(DiaryDates.yearMonth(date))，\(count) 篇", bundle: .app, locale: .app))
        .accessibilityAddTraits(.isHeader)
    }
}

/// “2 篇”的小票根：左边是撕开的一边，数字像面值一样大。
struct CountStub: View {
    let count: Int
    @ScaledMetric(relativeTo: .footnote) private var type: CGFloat = 1
    @Paper private var stock

    var body: some View {
        Text(FaceValue.text(String(localized: "\(count) 篇", bundle: .app, locale: .app), large: 16 * type, small: 10 * type))
            .foregroundStyle(Color.ink)
            .padding(.leading, 11).padding(.trailing, 9)
            .padding(.vertical, 3)
            .background { PaperCanvas(drawing: CountStubDrawing(inks: stock(), pixel: stock.pixel)).equatable() }
            .fixedSize()
    }
}

struct CountStubDrawing: PaperDrawing, Equatable {
    let inks: PaperInks
    let pixel: CGFloat

    func marks(in size: CGSize) -> [TagDrawing.Mark] {
        let paper = CGSize(width: size.width - pixel, height: size.height - pixel)
        let cut = TicketPiece.cell(paper, radius: 3, first: false)
        return [.init(name: "side", path: cut.outline().applying(CGAffineTransform(translationX: pixel, y: pixel)), color: inks.side),
                .init(name: "paper", path: cut.outline(), color: inks.stub),
                .init(name: "edge", path: cut.outline(inset: pixel / 2, open: true), color: inks.edge, line: StrokeStyle(lineWidth: pixel)),
                .init(name: "tear", path: TicketTear.column(x: pixel, height: paper.height), color: inks.tear, line: StrokeStyle(lineWidth: pixel * 2))]
    }
}
