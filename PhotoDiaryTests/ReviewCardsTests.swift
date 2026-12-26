import SealKit
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 回顾页那幅画以下的几样：七联票、那年今日的明信片、一年的封面、空白的明信片。
@Suite(.serialized)
@MainActor
struct ReviewCardsTests {
    private static let brand = Color(hex: "#2F6690")
    /// 四周多垫一圈绿：没有纸的地方就是绿的。
    private static let pad: CGFloat = 10
    private let today = DayStamp(date(2026, 12, 25))

    private struct Picture {
        let bytes: [UInt8], width: Int, height: Int
        func rgb(_ x: CGFloat, _ y: CGFloat) -> (r: Int, g: Int, b: Int) {
            let i = (Int((y + ReviewCardsTests.pad) * 3) * width + Int((x + ReviewCardsTests.pad) * 3)) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
        func empty(_ x: CGFloat, _ y: CGFloat) -> Bool { let c = rgb(x, y); return c.g > c.r + 90 && c.g > c.b + 90 }
        /// 这一块里符合条件的像素占几成。
        func share(_ rect: CGRect, where match: (Int, Int, Int) -> Bool) -> Double {
            var all = 0, found = 0
            for y in stride(from: rect.minY, to: rect.maxY, by: 1 / 3) {
                for x in stride(from: rect.minX, to: rect.maxX, by: 1 / 3) {
                    let c = rgb(x, y)
                    all += 1
                    if match(c.r, c.g, c.b) { found += 1 }
                }
            }
            return Double(found) / Double(max(all, 1))
        }
        /// 最深和最浅差多少：字和纸的反差。
        func contrast(_ rect: CGRect) -> Int {
            var low = 765, high = 0
            _ = share(rect) { r, g, b in low = min(low, r + g + b); high = max(high, r + g + b); return false }
            return high - low
        }
    }

    private func draw(_ view: some View, dark: Bool = false) throws -> Picture {
        let renderer = ImageRenderer(content: view.padding(Self.pad).background(Color(red: 0, green: 0.8, blue: 0))
            .environment(\.brand, Self.brand).environment(\.colorScheme, dark ? .dark : .light).environment(\.stampScheme, dark ? .dark : .light)
            .environment(\.displayScale, 3).environment(\.locale, AppLanguage.current.locale))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width, height: image.height)
    }

    /// 照片用洋红：纸上、墨里、垫底的绿里都没有。
    private static let photo = Color(red: 1, green: 0, blue: 1)
    private static let isPhoto: (Int, Int, Int) -> Bool = { r, g, b in r > 200 && b > 200 && g < 90 }
    private static let isVermilion: (Int, Int, Int) -> Bool = { r, g, b in r > 180 && g < 130 && b < 110 }
    private static func inks(dark: Bool = false) -> PaperInks { PaperInks(brand: brand, dark: dark, high: false) }

    // MARK: 七联票

    /// 2026-12-21（周一）到 27 日。
    private func week(_ wrote: Set<Int>) -> [DiaryStore.WeekDay] {
        (21...27).map { .init(day: DayStamp(date(2026, 12, $0)), wrote: wrote.contains($0)) }
    }
    private func tickets(_ wrote: Set<Int>) -> some View { WeekTickets(week: week(wrote), today: today) { _ in "" }.frame(width: 358) }
    private let layout = WeekTicketsLayout(width: 358)

    /// 七枚首尾相接，中间六道撕线；只有整条的两头是圆角。
    @Test func sevenTicketsWithSixTears() {
        #expect(layout.rows == [0..<7] && layout.tears.count == 6)
        for i in 0..<6 {
            #expect(abs(layout.cell(i).maxX - layout.cell(i + 1).minX) < 0.01, "第 \(i) 联和下一联断开了")
            #expect(abs(layout.tears[i].boundingRect.midX - layout.cell(i).maxX) < 0.5, "撕线不在两联中间")
        }
        #expect(layout.piece(0).tears == .trailing && layout.piece(3).tears == [.leading, .trailing] && layout.piece(6).tears == .leading)
        #expect(layout.cell(6).maxX <= 358)
    }

    /// 大字号撕成两截，四联加三联，五道撕线，每一圈都在自己那联里。
    @Test(arguments: [CGFloat(288), 358, 520]) func largeTypeFoldsInTwo(width: CGFloat) {
        let folded = WeekTicketsLayout(width: width, type: CardType.largest, folded: true)
        #expect(folded.rows == [0..<4, 4..<7] && folded.tears.count == 5)
        #expect(folded.cell(4).minY - WeekTicketsLayout.lift >= folded.cell(0).maxY, "两排叠在一起了")
        for layout in [folded, WeekTicketsLayout(width: width)] {
            for i in 0..<WeekTicketsLayout.days {
                let disc = layout.discFrame(i), cell = layout.cell(i)
                #expect(disc.minX >= 3 && disc.maxX <= cell.width - 3 && disc.minY >= layout.head && disc.maxY <= cell.height - TicketPiece.frameInset, "\(width)：第 \(i) 联的圈出格了")
                #expect(cell.maxY <= layout.size.height && cell.maxX <= width)
            }
        }
    }

    /// 写过的是一轮红日；没写的没有朱红。
    @Test(arguments: [false, true]) func writtenDaysAreRedSuns(dark: Bool) throws {
        let picture = try draw(tickets([21, 23, 25]), dark: dark)
        for i in 0..<WeekTicketsLayout.days {
            let cell = layout.cell(i), lift = i == 4 ? WeekTicketsLayout.lift : 0, disc = layout.discFrame(i).offsetBy(dx: cell.minX, dy: cell.minY - lift)
            let red = picture.share(disc, where: Self.isVermilion)
            if [0, 2, 4].contains(i) { #expect(red > 0.4, "第 \(i) 联没有红日：\(red)") } else { #expect(red == 0, "第 \(i) 联不该有朱红") }
        }
    }

    /// 没到的日子是淡票：没有票头和印框，数字也比过去的淡得多。
    @Test(arguments: [false, true]) func comingDaysAreFainter(dark: Bool) throws {
        let picture = try draw(tickets([]), dark: dark)
        func contrast(_ i: Int) -> Int { picture.contrast(layout.discFrame(i).insetBy(dx: 7, dy: 9).offsetBy(dx: layout.cell(i).minX, dy: layout.cell(i).minY)) }
        #expect(contrast(5) > 40, "淡到看不见了")
        #expect(contrast(5) * 3 < contrast(1) * 2, "未来 \(contrast(5))，过去 \(contrast(1))")

        let marks = drawing([]).marks(in: layout.size)
        #expect(marks.filter { $0.name == "blank" }.count == 2 && marks.filter { $0.name == "paper" }.count == 5)
        #expect(marks.filter { $0.name == "head" }.count == 5 && marks.filter { $0.name == "tear" }.count == 6)
        #expect(marks.filter { $0.name == "place" }.count == 4 && marks.filter { $0.name == "ring" }.count == 1)
    }

    private func drawing(_ wrote: Set<Int>) -> WeekTicketsDrawing {
        WeekTicketsDrawing(layout: layout, tickets: week(wrote).map { .init(kind: WeekTicketKind($0.day, today: today), wrote: $0.wrote) }, inks: Self.inks(), ground: .blue, accent: .blue, pale: .white)
    }

    /// 今天那联抬起一截，票头是主题色；写了以后圈换成红日，票照样抬着。
    @Test func todayStandsOut() throws {
        for wrote in [Set<Int>(), [25]] {
            let picture = try draw(tickets(wrote)), y = WeekTicketsLayout.lift / 2
            #expect(!picture.empty(layout.cell(4).midX, y), "今天没有抬起来")
            for i in [0, 1, 2, 3, 5, 6] { #expect(picture.empty(layout.cell(i).midX, y), "第 \(i) 联不该抬起") }
            let head = CGRect(x: layout.cell(4).minX + 8, y: 5, width: 8, height: 8)
            #expect(picture.share(head) { r, _, b in b > r + 50 } > 0.9, "今天的票头不是主题色")
            #expect(drawing(wrote).marks(in: layout.size).contains { $0.name == "ring" } == wrote.isEmpty)
        }
    }

    // MARK: 那年今日

    private func entry(_ caption: String, year: Int = 2023) -> DiaryEntry {
        DiaryEntry(id: "x", caption: caption, keywords: [], creationDate: date(year, 12, 25), latitude: nil, longitude: nil,
                   mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: "藤泽市")
    }

    /// 邮戳在照片的右上角，圈压着邮票的左边，年份让开邮票。
    @Test(arguments: [CGFloat(288), 338, 358, 520]) func postmarkSitsOnTheTopRightCorner(width: CGFloat) {
        let card = MemoryCardLayout(width: width), stamp = CGRect(x: card.stampCenter.x - 23 * card.scale, y: card.stampCenter.y - 28 * card.scale, width: 46 * card.scale, height: 56 * card.scale)
        #expect(card.mark.minX > width / 2 && card.mark.midY < card.picture.midY, "戳不在右上")
        #expect(card.mark.maxX > stamp.minX && card.markCenter.x < stamp.minX, "圈没有压着邮票，或正中压在邮票上")
        #expect(stamp.maxX <= width && stamp.minY >= 0 && card.mark.minY >= 0)
        let spot = card.markOnPicture
        #expect(spot.minX > 0.5 && spot.maxX <= 1 && spot.minY >= 0 && spot.maxY < 0.5)
    }

    /// 钢印和详情页一样压在邮票上：印心在邮票的下沿，上半压着票，下半压进照片。
    @Test(arguments: [CGFloat(288), 338, 358, 520]) func steelSealSitsOnTheStampsLowerEdge(width: CGFloat) {
        let card = MemoryCardLayout(width: width), k = card.scale
        let stamp = CGRect(x: card.stampCenter.x - 23 * k, y: card.stampCenter.y - 28 * k, width: 46 * k, height: 56 * k)
        let seal = CGRect(x: card.sealCenter.x - card.sealSide / 2, y: card.sealCenter.y - card.sealSide / 2, width: card.sealSide, height: card.sealSide)
        #expect(abs(card.sealCenter.y - stamp.maxY) < 0.01 && stamp.minX < card.sealCenter.x && card.sealCenter.x < stamp.maxX, "印心不在邮票的下沿")
        #expect(abs(card.sealSide - stamp.width) < 0.01 && seal.minY > stamp.minY && seal.maxX <= width)
        #expect(card.picture.contains(CGPoint(x: card.sealCenter.x, y: seal.maxY - 2)), "下半没有压进照片")
    }

    /// 照片暗戳用白，照片亮用墨；左上角对称的地方没有戳。写一句和写很长的，卡片一样高。
    @Test func postmarkReadsOnAnyPhoto() throws {
        let card = MemoryCardLayout(width: 358), mark = card.mark.insetBy(dx: 6, dy: 6)
        let place = CGRect(x: mark.minX, y: mark.minY, width: card.stampCenter.x - 30 - mark.minX, height: mark.height), mirrored = place.offsetBy(dx: 14 - place.minX, dy: 6)
        for (color, bright, isMark) in [(Color.black, false, { r, _, _ in r > 150 }), (Color.white, true, { r, _, _ in r < 150 })] as [(Color, Bool, (Int, Int, Int) -> Bool)] {
            let picture = try draw(MemoryCard(entry: entry("海边\n— 2023.12.25"), meta: "3 年前的今天", bright: bright) { color }.frame(width: 358))
            #expect(picture.share(place, where: isMark) > 0.06, "照片角上没有戳")
            #expect(picture.share(mirrored, where: isMark) == 0)
        }
        let short = try draw(MemoryCard(entry: entry("海边\n— 2023.12.25"), meta: "3 年前的今天") { Self.photo }.frame(width: 358))
        let long = try draw(MemoryCard(entry: entry(String(repeating: "风大得站不稳，等了一会儿。", count: 12) + "\n— 2023.12.25"), meta: "3 年前的今天") { Self.photo }.frame(width: 358))
        #expect(short.height == long.height)
        // 白边：照片四周都是纸。
        #expect(short.share(card.picture.insetBy(dx: 2, dy: 2), where: Self.isPhoto) > 0.8)
        #expect(short.share(CGRect(x: 1, y: 20, width: 8, height: 200), where: Self.isPhoto) == 0)
    }

    // MARK: 一年的封面

    /// 齿孔是缺口，不描边；侧面只在下沿。十二个月十二个圆，只有写得最多的是红日，都在纸边上。
    @Test func yearCoverIsCutNotOutlined() throws {
        let counts = [0, 0, 1, 2, 5, 0, 1, 1, 0, 1, 2, 1], cover = YearStampLayout()
        let marks = YearStampDrawing(layout: cover, months: counts, busiest: 5, paper: .white, inks: Self.inks(), pixel: 1 / 3).marks(in: cover.size)
        #expect(marks.filter { $0.line != nil }.map(\.name) == ["frame"])
        #expect((marks.first { $0.name == "side" }?.path.boundingRect.minY ?? 0) >= cover.size.height - 0.01)
        #expect(marks.filter { $0.name == "month.empty" }.count == 4 && marks.filter { $0.name == "month" }.count == 7 && marks.filter { $0.name == "month.busiest" }.count == 1)
        let dots = cover.months(counts)
        #expect(dots.allSatisfy { cover.foot.contains($0) } && dots[4].width > dots[3].width && dots[3].width > dots[2].width && dots[2].width > dots[0].width)
        #expect(zip(dots, dots.dropFirst()).allSatisfy { $0.maxX < $1.minX }, "圆碰到一起了")
        // 一篇都没有也不除以零。
        #expect(cover.months(Array(repeating: 0, count: 12)).allSatisfy { $0.width > 0 && $0.width.isFinite })
    }

    /// 沿着票边走，纸和底一格一格交替。
    @Test func yearCoverIsPerforated() throws {
        let entries = (1...3).map { DiaryEntry(id: "\($0)", caption: "第 \($0) 篇", keywords: [], creationDate: date(2025, $0, 3), latitude: nil, longitude: nil, mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: nil) }
        let review = try #require(YearInReview.make(entries: entries, year: 2025))
        let picture = try draw(YearStamp(review: review) { _, _ in Self.photo })
        let empty = stride(from: 1.0, to: 165, by: 0.34).map { picture.empty($0, 1) }
        #expect(zip(empty, empty.dropFirst()).filter { $0 != $1 }.count >= 24)
    }

    // MARK: 还没写的照片

    /// 照片是整张的，右上角压着一个空的邮票框：框里照片透得出来，只蒙一层薄的纸白；虚线在亮照片上也看得见。“+”是主题色的圆；日期写在第一道横线上。
    @Test(arguments: [false, true]) func blankPostcardWaitsForAStamp(dark: Bool) throws {
        let card = BlankCardLayout(), picture = try draw(BlankCard(date: "12月24日") { _ in Self.photo }, dark: dark), box = card.stampBox
        // 洋红蒙上三成白：绿从 0 升到七十上下，照片没有被挖掉。
        let center = picture.rgb(box.midX, box.midY)
        #expect(center.r > 240 && center.b > 240 && center.g > 55 && center.g < 90, "框里不是蒙了白的照片：\(center)")
        #expect(picture.share(CGRect(x: card.picture.minX + 2, y: card.picture.minY + 2, width: box.minX - card.picture.minX - 5, height: 110), where: Self.isPhoto) > 0.99, "照片缺了一块")
        #expect(picture.share(CGRect(x: box.minX, y: box.midY - 8, width: 1, height: 16)) { r, g, b in r > 230 && g > 200 && b > 230 } > 0.25, "没有白的虚线")
        let onWhite = try draw(BlankCard(date: nil) { _ in Color.white }, dark: dark)
        #expect(onWhite.contrast(CGRect(x: box.minX - 1, y: box.midY - 8, width: 4, height: 16)) > 60, "亮照片上看不见邮票框")
        #expect(picture.share(CGRect(x: card.plus.x - 12, y: card.plus.y - 12, width: 4, height: 4)) { r, _, b in b > r + 30 } > 0.9, "“+”不是主题色")
        #expect(picture.contrast(card.date) > 300, "没有日期")
        // 不知道哪天拍的：线还在，上面没有字。
        #expect(try draw(BlankCard(date: nil) { _ in Self.photo }, dark: dark).contrast(card.date.insetBy(dx: 0, dy: 2)) < 60)
    }

    @Test func blankPostcardGrowsWithTheType() {
        for type in [1, 1.375, CardType.largest] as [CGFloat] {
            let card = BlankCardLayout(type: type), all = CGRect(origin: .zero, size: card.size)
            #expect(all.contains(card.picture) && card.picture.insetBy(dx: 3, dy: 3).contains(card.stampBox) && card.lines.allSatisfy { $0.minY > card.picture.maxY && $0.minY < card.size.height })
            #expect(card.lines[0].maxX < card.plus.x - card.plusSide / 2 && card.plus.y + card.plusSide / 2 < card.size.height && card.plus.y - card.plusSide / 2 > card.picture.maxY)
        }
        #expect(BlankCardLayout(type: CardType.largest).size.width < 300)
    }

    // MARK: 整页

    /// 每一样都是一个按钮，读法没变：封面读“年份，N 篇”，标签读“标签……，N 篇”，七天各读各的。
    @Test func everySectionReads() async throws {
        AccessibilityTree.build()
        let library = FakeLibrary()
        library.seed("a", caption: "去年今天 #旅行#\n— 2025.10.31", date: date(2025, 10, 31))
        library.seed("b", caption: "三月\n— 2025.03.02", date: date(2025, 3, 2))
        let store = await startedStore(library)
        let host = try await Host(NavigationStack { ReviewView() }.environment(store).environment(Router()).environment(Intelligence())
            .environment(\.brand, Self.brand).environment(\.locale, AppLanguage.current.locale))
        defer { host.close() }
        var labels: [String] = []
        func walk(_ element: NSObject, _ depth: Int) {
            guard depth < 60 else { return }
            if element.isAccessibilityElement, let label = element.accessibilityLabel { labels.append(label) }
            for child in element.accessibilityElements ?? [] { if let child = child as? NSObject { walk(child, depth + 1) } }
            if let view = element as? UIView { view.subviews.forEach { walk($0, depth + 1) } }
        }
        walk(host.window, 0)
        #expect(labels.contains("2025，2 篇"), "\(labels)")
        for item in store.weekWriting { #expect(labels.contains { $0.contains(DiaryDates.short(item.day)) }, "\(labels)") }
    }
}
