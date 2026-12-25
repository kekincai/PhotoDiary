import MapKit
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 日记的列表、照片、地图里的纸件：头条和小明信片、日付、版铭、撕线、册页、地图上的票。
@Suite(.serialized)
@MainActor
struct JournalPostcardsTests {
    private static let brand = Color(hex: "#2F6690")
    /// 四周多垫一圈绿：没有纸的地方就是绿的。
    private static let pad: CGFloat = 16
    private static let isPhoto: (Int, Int, Int) -> Bool = { r, g, b in r > 200 && b > 200 && g < 90 }
    private static let isGround: (Int, Int, Int) -> Bool = { r, g, b in g > r + 60 && g > b + 60 }
    private static let isWhite: (Int, Int, Int) -> Bool = { r, g, b in min(r, g, b) > 235 }
    private static let isVermilion: (Int, Int, Int) -> Bool = { r, g, b in r > 180 && g < 120 && b < 110 }

    private struct Picture {
        let bytes: [UInt8], width: Int, height: Int
        var size: CGSize { CGSize(width: CGFloat(width) / 3 - JournalPostcardsTests.pad * 2, height: CGFloat(height) / 3 - JournalPostcardsTests.pad * 2) }
        /// 视图自己的坐标，单位是点。
        func rgb(_ x: CGFloat, _ y: CGFloat) -> (r: Int, g: Int, b: Int) {
            let i = (Int((y + JournalPostcardsTests.pad) * 3) * width + Int((x + JournalPostcardsTests.pad) * 3)) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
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
    }

    private func draw(_ view: some View, dark: Bool = false) throws -> Picture {
        let renderer = ImageRenderer(content: view.padding(Self.pad).background(Color(red: 0, green: 0.8, blue: 0))
            .environment(\.brand, Self.brand).environment(\.colorScheme, dark ? .dark : .light).environment(\.displayScale, 3)
            .environment(\.locale, AppLanguage.current.locale))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width, height: image.height)
    }

    private func entry(day: Int = 24, width: Int = 4032, height: Int = 3024, place: String? = "京都市", caption: String = "银杏") -> DiaryEntry {
        DiaryEntry(id: "e\(day)", caption: caption, keywords: [], creationDate: date(2026, 12, day), latitude: 35, longitude: 135.7,
                   mediaKind: .photo, isCloudShared: false, pixelWidth: width, pixelHeight: height, placeName: place)
    }
    private let inks = PaperInks(brand: JournalPostcardsTests.brand, dark: false, high: false)
    private let magenta = Color(red: 1, green: 0, blue: 1)

    // MARK: 头条

    /// 头条有白边、左右露出底色，不顶满屏；和详情页的明信片一样宽。
    @Test(arguments: [(4032, 3024), (3024, 4032), (6000, 2000)]) func leadIsACardWithMargins(width: Int, height: Int) throws {
        let spread = SpreadLayout(width: 390, viewportHeight: 700), entry = entry(width: width, height: height)
        let card = spread.leadCard(for: entry), layout = LeadCardLayout(card: card)
        #expect(card.card.width <= 390 - SpreadLayout.cardInset * 2 && card.photo.height <= spread.leadMaxHeight + 1)
        if width > height {
            #expect(card.card.width == PostcardLayout(viewport: CGSize(width: 390, height: 700), ratio: entry.aspectRatio).card.width, "点进去时纸边会跳")
        }
        let picture = try draw(LeadCard(entry: entry, layout: layout) { magenta })
        // 左、下两条白边是纸，里面是照片。
        #expect(picture.share(CGRect(x: 3, y: 60, width: 8, height: card.card.height - 80), where: Self.isWhite) > 0.98)
        #expect(picture.share(CGRect(x: 20, y: card.card.height - 11, width: card.card.width - 40, height: 8), where: Self.isWhite) > 0.98)
        #expect(picture.share(layout.photo.insetBy(dx: 2, dy: 2), where: Self.isPhoto) > 0.7)
    }

    /// 邮戳在右上角：圈骑在纸边上，字都在照片上；对称的左上角没有。
    @Test func postmarkSitsOnTheTopRight() throws {
        let card = SpreadLayout(width: 390, viewportHeight: 700).leadCard(for: entry()), layout = LeadCardLayout(card: card)
        let mark = layout.markCenter, r = layout.markRadius
        #expect(mark.x + r < card.card.width && mark.y - r > 0, "戳出了纸")
        #expect(mark.y - r < layout.photo.minY && mark.x + r > layout.photo.maxX, "戳没有骑在纸边上")
        let picture = try draw(LeadCard(entry: entry(), layout: layout) { Color.black })
        let onPhoto = CGRect(x: mark.x - r, y: layout.photo.minY + 1, width: layout.photo.maxX - mark.x + r - 1, height: mark.y + r - layout.photo.minY - 1)
        let mirrored = CGRect(x: layout.photo.minX + 1, y: onPhoto.minY, width: onPhoto.width, height: onPhoto.height)
        #expect(picture.share(onPhoto) { r, _, _ in r > 150 } > 0.08, "照片上没有戳")
        #expect(picture.share(mirrored) { r, _, _ in r > 150 } == 0)
        // 纸上那一截是浅墨，不是白的。
        #expect(picture.share(CGRect(x: mark.x - 14, y: mark.y - r, width: 28, height: 3)) { r, _, _ in r > 80 && r < 190 } > 0.1, "纸边上没有戳的圈")
        #expect(picture.share(CGRect(origin: .zero, size: card.card), where: Self.isVermilion) == 0)
    }

    /// 垫在下面的纸：这个月只有一篇就没有，两篇一张，再多也是两张；角探出去两三点。
    @Test func cardsUnderTheLeadTellHowMany() {
        let card = SpreadLayout(width: 390, viewportHeight: 700).leadCard(for: entry())
        func layout(_ under: Int) -> LeadCardLayout { LeadCardLayout(card: card, under: under) }
        #expect([0, 1, 2, 9].map { layout($0).angles.count } == [0, 1, 2, 2])
        let size = CGSize(width: card.card.width + UnderCardsDrawing.bleed * 2, height: card.card.height + UnderCardsDrawing.bleed * 2)
        let marks = UnderCardsDrawing(angles: layout(9).angles, paper: .white, inks: inks, pixel: 1 / 3).marks(in: size).filter { $0.name == "under" }
        #expect(marks.count == 2)
        for mark in marks {
            let box = mark.path.boundingRect
            #expect(box.minX > 0 && box.minY > 0 && box.maxX < size.width && box.maxY < size.height, "出了画布：\(box)")
            #expect(box.maxX > size.width - UnderCardsDrawing.bleed + 1.5, "没有露出来")
        }
    }

    // MARK: 小明信片

    /// 竖的照片竖着放，横的横着放；占的一栏一样宽。
    @Test func miniCardsFollowThePhoto() {
        let wide = MiniCardLayout(ratio: 1.5), tall = MiniCardLayout(ratio: 0.75)
        #expect(wide.size.width > wide.size.height && tall.size.height > tall.size.width)
        #expect(max(wide.size.width, tall.size.width) == MiniCardLayout.long)
        #expect(SpreadLayout.rowPhotoSize(for: entry(width: 3024, height: 4032)) == tall.photo.size)
    }

    /// 四边白，下沿露出一线厚度；按下就贴着台面，厚度不见了。
    @Test func miniCardHasBorderAndThickness() throws {
        let size = MiniCardLayout(ratio: 1.5).size, picture = try draw(MiniCard(entry: entry()) { magenta })
        for edge in [CGRect(x: 1, y: 6, width: 3, height: size.height - 12), CGRect(x: 6, y: 1, width: size.width - 12, height: 3),
                     CGRect(x: size.width - 4, y: 6, width: 3, height: size.height - 12), CGRect(x: 6, y: size.height - 4, width: size.width - 12, height: 3)] {
            #expect(picture.share(edge, where: Self.isWhite) > 0.98, "\(edge) 不是白边")
        }
        #expect(picture.share(CGRect(x: 6, y: 6, width: size.width - 12, height: size.height - 12), where: Self.isPhoto) > 0.95)
        let below = picture.rgb(size.width / 2, size.height + 0.5), above = picture.rgb(size.width / 2, -0.5)
        #expect(below.r > 60 && below.b > above.b + 40, "下沿没有厚度：\(below) \(above)")
        func names(_ pressed: Bool) -> [String] { MiniCardDrawing(paper: .white, side: .black, inks: inks, pixel: 1 / 3, pressed: pressed).marks(in: size).map(\.name) }
        #expect(names(false).contains("side") && !names(true).contains("side"))
    }

    // MARK: 日付

    /// 今天的数字是一枚红的日期印；别的日子没有红的。
    @Test func todayIsSealed() throws {
        let entry = entry()
        let today = try draw(DayMark(entry: entry, today: entry.day)), other = try draw(DayMark(entry: entry, today: DayStamp(year: 2026, month: 12, day: 25)!))
        #expect(today.share(CGRect(x: 0, y: 0, width: 28, height: 20), where: Self.isVermilion) > 0.3)
        #expect(other.share(CGRect(origin: .zero, size: other.size), where: Self.isVermilion) == 0)
        #expect(abs(today.size.height - other.size.height) < 2, "盖了印那一行高矮不一样")
    }

    /// 没有地点就不画鸟居：只剩数字和周几。
    @Test func dayMarkWithoutPlaceIsShorter() throws {
        let day = DayStamp(year: 2026, month: 12, day: 25)!
        #expect(try draw(DayMark(entry: entry(place: nil), today: day)).size.width < draw(DayMark(entry: entry(), today: day)).size.width - 20)
    }

    // MARK: 版铭、撕线

    /// 右边一枚票根，下面一粗一细两道线。
    @Test func plateHasStubAndDoubleRule() throws {
        let picture = try draw(MonthPlate(date: date(2026, 12, 1), count: 12).frame(width: 350).background(Color.canvas)), size = picture.size
        func ink(_ y: CGFloat) -> Int { let c = picture.rgb(120, y); return c.r + c.g + c.b }
        #expect(ink(size.height - 3.5) < 200, "没有粗线")
        #expect(ink(size.height - 1.7) > 650, "两道线中间没有空")
        #expect(ink(size.height - 0.1) < 560, "没有细线")
        // 票根的底带水色，左边的字那一头没有。
        let stub: (Int, Int, Int) -> Bool = { r, _, b in b >= r + 1 && b > 200 && r < 235 }
        #expect(picture.share(CGRect(x: 300, y: size.height - 30, width: 48, height: 18), where: stub) > 0.4)
        #expect(picture.share(CGRect(x: 180, y: size.height - 30, width: 90, height: 18), where: stub) == 0)
        let marks = CountStubDrawing(inks: inks, pixel: 1 / 3).marks(in: CGSize(width: 44, height: 24)).map(\.name)
        #expect(marks == ["side", "paper", "edge", "tear"])
    }

    /// 月与月之间：两头各咬一口，中间一排点划从这头到那头。
    @Test func monthsAreTornApart() throws {
        let size = CGSize(width: 390, height: MonthTear.height)
        let marks = MonthTearDrawing(hole: .gray, color: .black, pixel: 1 / 3).marks(in: size)
        let bites = marks.filter { $0.name == "bite" }.map(\.path.boundingRect.midX)
        #expect(bites == [0, 390])
        let tear = try #require(marks.first { $0.name == "tear" }).path.boundingRect
        #expect(tear.minX > MonthTearDrawing.bite && tear.minX < 20 && abs(tear.minX - (390 - tear.maxX)) < 0.5)
        let row = try #require(RowTearDrawing(color: .black, pixel: 1 / 3).marks(in: CGSize(width: 200, height: 1)).first).path
        #expect(row.boundingRect.width > 199 && !row.isEmpty)
    }

    // MARK: 册页

    /// 三列排满册纸，不出去；宽屏能放几列放几列。
    @Test func albumFitsThePage() {
        let phone = AlbumLayout(width: 390, wide: false)
        #expect(phone.columns == 3)
        #expect(abs(phone.print * 3 + AlbumLayout.gap * 2 + (AlbumLayout.page + AlbumLayout.pad) * 2 - 390) < 0.01)
        #expect(phone.print > 110, "太稀了")
        // 相纸的下边插在护条后面，照片自己不被盖住。
        #expect(AlbumLayout.border + phone.photo <= phone.printHeight - AlbumLayout.tuck)
        #expect(AlbumLayout(width: 499, wide: true).columns == 3)   // 150×3 + 5×2 + 17×2 = 494
        #expect(AlbumLayout(width: 493, wide: true).columns == 2)
        #expect(AlbumLayout(width: 1024, wide: true).columns == 6)
    }

    /// 滚到哪儿了是哪个月：一页一页量过去，滚过头停在头尾。
    @Test func scrollingTellsTheMonth() {
        let layout = AlbumLayout(width: 390, wide: false), counts = [2, 3, 10]
        #expect([0, 1, 3, 4, 10].map(layout.rows) == [0, 1, 1, 2, 4])
        let first = layout.height(2), second = first + layout.height(3)
        #expect(layout.height(2) == layout.height(3) && layout.height(4) - layout.height(3) == layout.row)
        #expect([-80, 0, first - 1, first, second - 1, second, 99_999].map { layout.month(at: $0, counts: counts) } == [0, 0, 0, 1, 1, 2, 2])
        #expect(layout.month(at: 0, counts: []) == nil && AlbumLayout(width: 0, wide: false).month(at: 0, counts: counts) == nil)
    }

    /// 月份纸签：在顶上、页眉还看得见时没有；页眉滚出去才有；下一页的页眉要碰到它时先让开。
    @Test(arguments: [CGFloat(1), 1.8]) func monthPillKeepsClearOfTabs(type: CGFloat) {
        let layout = AlbumLayout(width: 390, wide: false, type: type), counts = [2, 2, 10, 1]
        let tops = [0, layout.height(2), layout.height(2) * 2, layout.height(2) * 2 + layout.height(10)]
        let end = tops[3] + layout.height(1)
        #expect(layout.pillMonth(at: -140, counts: counts) == nil && layout.pillMonth(at: 0, counts: counts) == nil, "在顶上就出现了")
        #expect(layout.pillMonth(at: layout.tab - 1, counts: counts) == nil && layout.pillMonth(at: layout.tab, counts: counts) == 0)
        #expect(layout.pillMonth(at: tops[1] - 40, counts: counts) == nil, "没有让开下一页的页眉")
        #expect(layout.pillMonth(at: end + 500, counts: counts) == 3 && layout.pillMonth(at: 0, counts: []) == nil)
        var seen = Set<Int>()
        for y in stride(from: CGFloat(-200), to: end, by: 1) {
            guard let month = layout.pillMonth(at: y, counts: counts) else { continue }
            seen.insert(month)
            #expect(month == layout.month(at: y, counts: counts))
            let pill = (y + AlbumLayout.pillTop)...(y + AlbumLayout.pillTop + AlbumLayout.pillHeight)
            #expect(!tops.contains { pill.overlaps($0...($0 + layout.tab)) }, "\(y)：纸签压着页眉")
        }
        #expect(seen == [0, 1, 2, 3], "有的月份一直不出现")
    }

    /// 相纸有白边；写过的照片右下角有小圆日戳，墨色不是红的，左上角没有。
    @Test func printsHaveBorderAndDayMark() throws {
        let layout = AlbumLayout(width: 390, wide: false), picture = try draw(AlbumPrint(entry: entry(), layout: layout) { magenta })
        #expect(picture.share(CGRect(x: 0.7, y: 4, width: 1.6, height: layout.photo - 4), where: Self.isWhite) > 0.95)
        let side = DayCancel.size, end = AlbumLayout.border + layout.photo
        let corner = CGRect(x: end - 3 - side, y: end - 3 - side, width: side, height: side)
        #expect(picture.share(corner, where: Self.isPhoto) < 0.35, "右下角没有日戳")
        #expect(picture.share(corner) { r, _, b in r < 90 && b < 120 } > 0.08, "日戳上没有字")
        #expect(picture.share(corner, where: Self.isVermilion) == 0)
        #expect(picture.share(CGRect(x: 4, y: 4, width: side, height: side), where: Self.isPhoto) > 0.98)
    }

    // MARK: 地图

    private func cluster(_ count: Int) -> MapCluster {
        MapCluster(lead: entry(), count: count, rect: MKMapRect(x: 0, y: 0, width: 0, height: 0), place: nil)
    }

    /// 一篇是一枚，两篇底下露一枚，三篇起露两枚；都打着齿孔，下面的纸边上有字。
    @Test func mapStampsPileUp() throws {
        #expect([1, 2, 3, 40].map { MapStampLayout.under($0).count } == [0, 1, 2, 2])
        let size = MapStampLayout.size, one = try draw(MapStamp(cluster: cluster(1), namespace: nil)), many = try draw(MapStamp(cluster: cluster(8), namespace: nil))
        let foot = CGRect(x: 8, y: size.height - 12, width: size.width - 16, height: 9), ink: (Int, Int, Int) -> Bool = { r, g, _ in r < 110 && g < 110 }
        #expect(one.share(foot, where: ink) > 0.04 && many.share(foot, where: ink) > 0.04, "纸边上没有字")
        let holes = stride(from: 1.0, to: size.width - 1, by: 0.34).map { Self.isGround(one.rgb($0, 0.7).r, one.rgb($0, 0.7).g, one.rgb($0, 0.7).b) }
        #expect(zip(holes, holes.dropFirst()).filter { $0 != $1 }.count >= 14, "没有齿孔")
        // 叠着的往外多露出一圈纸。
        let outside = CGRect(x: -3, y: 10, width: 2, height: size.height - 20)
        #expect(many.share(outside, where: Self.isWhite) > one.share(outside, where: Self.isWhite) + 0.1)
    }

    /// 深色下票纸比地图亮，看得出是一枚票。
    @Test func mapStampShowsInTheDark() throws {
        let paper = try draw(MapStamp(cluster: cluster(1), namespace: nil), dark: true).rgb(2.5, 30)
        #expect(paper.r >= 75 && paper.b >= 105, "\(paper)")
    }
}
