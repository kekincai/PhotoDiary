import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 搜索页的“地点”和“时间”：一枚纪念邮票、一捆扎着的明信片。
@Suite(.serialized)
@MainActor
struct SearchCardsTests {
    private static let brand = Color(hex: "#2F6690")
    /// 四周多垫一圈绿：没有纸的地方就是绿的。
    private static let pad: CGFloat = 10

    private struct Picture {
        let bytes: [UInt8], width: Int, height: Int
        /// 卡片自己的坐标，单位是点。
        func rgb(_ x: CGFloat, _ y: CGFloat) -> (r: Int, g: Int, b: Int) {
            let i = (Int((y + SearchCardsTests.pad) * 3) * width + Int((x + SearchCardsTests.pad) * 3)) * 4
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
    }

    private func draw(_ view: some View, dark: Bool = false) throws -> Picture {
        let renderer = ImageRenderer(content: view.padding(Self.pad).background(Color(red: 0, green: 0.8, blue: 0))
            .environment(\.brand, Self.brand).environment(\.colorScheme, dark ? .dark : .light).environment(\.displayScale, 3)
            .environment(\.locale, AppLanguage.current.locale))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width, height: image.height)
    }

    /// 一张纯色的照片：洋红，纸上、墨里、垫底的绿里都没有。
    private static func photo(_ color: UIColor = UIColor(red: 1, green: 0, blue: 1, alpha: 1)) -> CardPicture {
        .photo(UIGraphicsImageRenderer(size: CGSize(width: 60, height: 60)).image { color.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 60, height: 60)) })
    }
    private static let isPhoto: (Int, Int, Int) -> Bool = { r, g, b in r > 200 && b > 200 && g < 90 }
    private static let isVermilion: (Int, Int, Int) -> Bool = { r, g, b in r > 180 && g < 120 && b < 110 }

    private func stamp(_ name: String = "杉并区", count: Int = 3, picture: CardPicture = SearchCardsTests.photo()) -> PlaceStamp {
        PlaceStamp(name: name, count: count, date: "12.23", year: "2026", picture: picture)
    }
    private func bundle(_ picture: CardPicture = SearchCardsTests.photo(), count: Int = 12) -> some View {
        TimeBundle(title: "最近 30 天", glyph: "calendar", count: count, picture: picture).frame(width: 174)
    }
    private let bundleLayout = TimeBundleLayout(size: CGSize(width: 174, height: TimeBundleLayout.height(1)), key: "calendar")

    // MARK: 邮票

    /// 照片只在印框里；面值、地名那两条是纸，字印在纸上；整枚票上没有朱红。
    @Test(arguments: [false, true]) func wordsArePrintedOnPaperNotOnThePhoto(dark: Bool) throws {
        let layout = PlaceStampLayout(), picture = try draw(stamp(), dark: dark), all = CGRect(origin: .zero, size: layout.size)
        #expect(picture.share(layout.picture.insetBy(dx: 1, dy: 1), where: Self.isPhoto) > 0.8, "票面不是照片")
        for band in [layout.name, layout.value] {
            #expect(picture.share(band, where: Self.isPhoto) == 0, "白边里有照片")
            // 深色的纸不刺眼，浅色的纸是白的；墨和纸反过来。
            let paper = picture.share(band) { r, _, _ in dark ? r < 60 : r > 240 }, ink = picture.share(band) { r, _, _ in dark ? r > 170 : r < 90 }
            #expect(paper > 0.6 && ink > 0.02, "纸 \(paper) 墨 \(ink)")
        }
        #expect(picture.share(all, where: Self.isVermilion) == 0, "票上有朱红")
        if dark { #expect(picture.share(CGRect(x: 30, y: layout.size.height - 8, width: 80, height: 3)) { r, g, b in r + g + b > 300 } == 0, "深色下票纸太亮") }
    }

    /// 沿着票边走，纸和底一格一格交替。
    @Test func edgeIsPerforated() throws {
        let layout = PlaceStampLayout(), picture = try draw(stamp())
        func changes(_ points: [CGPoint]) -> Int {
            let empty = points.map { picture.empty($0.x, $0.y) }
            return zip(empty, empty.dropFirst()).filter { $0 != $1 }.count
        }
        let across = stride(from: 1.0, to: layout.size.width - 1, by: 0.34).map { CGPoint(x: $0, y: 1) }
        let down = stride(from: 1.0, to: layout.size.height - 1, by: 0.34).map { CGPoint(x: 1, y: $0) }
        #expect(changes(across) >= 24 && changes(down) >= 30, "横 \(changes(across)) 竖 \(changes(down))")
    }

    /// 齿孔是缺口，不描边；侧面那一线只在下沿，按下就没有。
    @Test func edgeIsCutNotOutlined() {
        let layout = PlaceStampLayout(), inks = PaperInks(brand: Self.brand, dark: false, high: false)
        func marks(_ pressed: Bool) -> [TagDrawing.Mark] { PlaceStampDrawing(layout: layout, paper: .white, inks: inks, pixel: 1 / 3, pressed: pressed).marks(in: layout.size) }
        #expect(marks(false).filter { $0.line != nil }.map(\.name) == ["frame"])
        #expect((marks(false).first { $0.name == "side" }?.path.boundingRect.minY ?? 0) >= layout.size.height - 0.01)
        #expect(!marks(true).contains { $0.name == "side" })
    }

    /// 戳在右上角，压着照片的角；左上角对称的地方没有。照片暗用白，照片亮用墨。
    @Test func postmarkSitsOnTheTopRightCorner() throws {
        let layout = PlaceStampLayout(), mark = layout.markCenter, r = layout.markRadius
        #expect(mark.x + r < layout.size.width - layout.tooth && mark.y - r > layout.tooth, "圈碰到齿孔")
        #expect(mark.x > layout.size.width / 2 && mark.y + r > layout.picture.minY && mark.y < layout.picture.minY, "戳没有压着照片的角")
        let corner = CGRect(x: mark.x - r, y: layout.picture.minY + 1, width: layout.picture.maxX - mark.x + r - 1, height: mark.y + r - layout.picture.minY - 1)
        let mirrored = CGRect(x: layout.picture.minX + 1, y: corner.minY, width: corner.width, height: corner.height)
        for (color, isMark) in [(UIColor.black, { r, _, _ in r > 150 }), (UIColor.white, { r, _, _ in r < 150 })] as [(UIColor, (Int, Int, Int) -> Bool)] {
            let picture = try draw(stamp(picture: Self.photo(color)))
            #expect(picture.share(corner, where: isMark) > 0.06, "照片角上没有戳")
            #expect(picture.share(mirrored, where: isMark) == 0)
        }
        // 纸上的一半是浅墨：比字浅。
        let onPaper = CGRect(x: mark.x - r, y: mark.y - r + 1, width: r * 2, height: r * 0.7)
        #expect(try draw(stamp()).share(onPaper) { r, _, _ in r > 90 && r < 180 } > 0.08)
    }

    /// 每个地名歪得不一样，同一个地名每次一样；戳里的日子始终接近水平。
    @Test func leanComesFromTheName() {
        let names = ["杉并区", "涩谷区", "京都市", "镰仓市", "San Luis Obispo County", ""]
        let leans = names.map { PlaceStampLayout.lean($0).degrees }
        #expect(leans == names.map { PlaceStampLayout.lean($0).degrees })
        #expect(Set(leans).count == names.count, "\(leans)")
        #expect(leans.allSatisfy { $0 + Postmark.tilt.degrees >= -13 && $0 + Postmark.tilt.degrees <= -1 }, "\(leans)")
        // 换一次启动也不变：写死一个值。
        #expect(abs(CardLean.value("杉并区") - (-0.778)) < 0.0001 && abs(CardLean.value("京都市") - (0.597)) < 0.0001)
    }

    /// 戳上的地名从不剩半截：排不下时取到“市”，再不行是年份。
    @Test func postmarkLegendIsNeverHalfAName() {
        func legend(_ name: String) -> String { PlaceStampLayout.legend(name, year: "2026") }
        #expect(legend("杉并区") == "杉并区")
        #expect(legend("南阿尔卑斯市芦安芦仓") == "南阿尔卑斯市")
        #expect(legend("Reykjavík, Capital Region of Iceland") == "Reykjavík")
        #expect(legend("San Luis Obispo County") == "2026")
        #expect(PlaceStampLayout.legend("San Luis Obispo County", year: "") == "")
    }

    /// 长地名缩小、截断，不伸到票边上；大数字的面值不碰到戳。
    @Test(arguments: ["南阿尔卑斯市芦安芦仓", "San Luis Obispo County", "Llanfairpwllgwyngyllgogerychwyrndrobwll"]) func longNamesStayInside(name: String) throws {
        let layout = PlaceStampLayout(), picture = try draw(stamp(name, count: 1280))
        let ink: (Int, Int, Int) -> Bool = { r, _, _ in r < 110 }
        let right = CGRect(x: layout.name.maxX + 0.5, y: layout.name.minY + 4, width: layout.size.width - layout.tooth - 1 - layout.name.maxX, height: layout.name.height - 8)
        #expect(picture.share(right, where: ink) == 0, "地名伸出去了")
        #expect(picture.share(layout.name, where: ink) > 0.05)
        // 一行：上下都留着空。
        #expect(picture.share(CGRect(x: layout.name.minX, y: layout.name.maxY - 5, width: layout.name.width, height: 3), where: ink) == 0)
        #expect(layout.value.maxX < layout.markCenter.x - layout.markRadius)
    }

    /// 没有照片：水色的天和水、藏青的鸟居；还没取到照片时不先闪出鸟居。
    @Test func missingPhotoShowsTheToriiInWater() throws {
        let layout = PlaceStampLayout(), missing = try draw(stamp(picture: .missing)), p = layout.picture
        let water = missing.rgb(p.minX + 3, p.maxY - 3), sky = missing.rgb(p.minX + 3, p.minY + 20)
        #expect(water.b > water.r + 80 && sky.b > sky.r + 15 && sky.r > water.r + 60, "天 \(sky) 水 \(water)")
        let middle = CGRect(x: p.midX - 32, y: p.minY + 25, width: 64, height: 56), navy: (Int, Int, Int) -> Bool = { r, _, _ in r < 50 }
        #expect(missing.share(middle, where: navy) > 0.2, "没有鸟居")
        #expect(try draw(stamp(picture: .loading)).share(middle, where: navy) == 0)
    }

    /// 面值里的数字大、单位小；英文分单复数。
    @Test func faceValueEnlargesOnlyTheNumber() {
        for (whole, number) in [("3 篇", "3"), ("1,280 entries", "1,280"), ("12件", "12")] {
            let text = FaceValue.text(whole, large: 18, small: 9)
            #expect(String(text.characters) == whole)
            #expect(text.runs.count == 2)
            #expect(text.runs.first.map { String(text.characters[$0.range]) } == number)
        }
        #expect(FaceValue.text("没有", large: 18, small: 9).runs.count == 1)
    }

    // MARK: 明信片

    /// 至少三张纸错开：底下两张露在最上面那张外面，但都在这一格里；纸带横过所有的纸，两端比纸宽。
    @Test(arguments: ["onthisday", "calendar", "review", "calendar.plus"], [CGFloat(174), 358]) func cardsFanOutUnderOneBand(key: String, width: CGFloat) {
        let size = CGSize(width: width, height: TimeBundleLayout.height(1)), layout = TimeBundleLayout(size: size, key: key)
        let inks = PaperInks(brand: Self.brand, dark: false, high: false)
        let marks = [TimeCardDrawing.Layer.back, .middle].flatMap { TimeCardDrawing(layer: $0, layout: layout, paper: .white, inks: inks, pixel: 1 / 3).marks(in: size) }
        let cards = marks.filter { $0.name == "back" || $0.name == "middle" }
        #expect(cards.count == 2)
        #expect(layout.angles.back > 0 && layout.angles.middle < 0)
        // 实际大小下看得出：最底下的在左上、中间的在右上，各探出 4 到 6 点。
        let left = layout.card.minY - layout.back.boundingRect.minY, right = layout.card.minY - layout.middle.boundingRect.minY
        #expect((4...6.2).contains(left) && (4...6.2).contains(right), "左上 \(left) 右上 \(right)")
        #expect(layout.back.contains(CGPoint(x: layout.card.minX + 8, y: layout.card.minY - 3)) && layout.middle.contains(CGPoint(x: layout.card.maxX - 8, y: layout.card.minY - 2.5)))
        for card in cards {
            #expect(!card.path.subtracting(layout.sheet).isEmpty, "\(card.name) 没有露出来")
            let box = card.path.boundingRect
            #expect(box.minX >= 0 && box.minY >= 0 && box.maxX <= size.width && box.maxY <= size.height, "\(card.name) 出了格子：\(box)")
            // 扎着的地方没有散开：纸带正中那一行上，纸不伸出纸带。
            #expect(!card.path.contains(CGPoint(x: layout.band.minX - 0.3, y: layout.band.midY)) && !card.path.contains(CGPoint(x: layout.band.maxX + 0.3, y: layout.band.midY)))
        }
        #expect(layout.band.minX < layout.card.minX && layout.band.maxX > layout.card.maxX && layout.band.midY > layout.card.midY && layout.band.maxY < layout.card.maxY)
    }

    /// 画出来：纸带压在照片上面，上下都还看得见照片；两端折过去的地方深一线；上下各一道细线。
    @Test(arguments: [false, true]) func bandLiesOverThePhoto(dark: Bool) throws {
        let layout = bundleLayout, picture = try draw(bundle(), dark: dark), band = layout.band
        #expect(picture.share(band.insetBy(dx: 1, dy: 1), where: Self.isPhoto) == 0, "照片盖住了纸带")
        #expect(picture.share(CGRect(x: layout.picture.minX + 1, y: layout.picture.minY + 1, width: layout.picture.width - 2, height: band.minY - layout.picture.minY - 2), where: Self.isPhoto) > 0.98)
        #expect(picture.share(CGRect(x: layout.picture.minX + 1, y: band.maxY + 2, width: layout.picture.width - 2, height: layout.picture.maxY - band.maxY - 3), where: Self.isPhoto) > 0.98)
        func light(_ x: CGFloat, _ y: CGFloat) -> Int { let c = picture.rgb(x, y); return c.r + c.g + c.b }
        let paper = light(band.minX + TimeBundleLayout.fold + 3, band.midY)
        #expect(light(band.minX + 2, band.midY) < paper - 20 && light(band.maxX - 2, band.midY) < paper - 20, "两端没有折过去")
        for y in [band.minY + TimeBandDrawing.ruleInset, band.maxY - TimeBandDrawing.ruleInset] { #expect(abs(light(band.midX, y) - paper) > 60, "没有细线") }
        // 白边是纸；深色下不刺眼。
        let edge = light(layout.card.midX, layout.card.minY + 2.5)
        #expect(dark ? edge < 200 : edge > 740, "\(edge)")
    }

    /// 没有照片：右上一个邮票框、左边三道地址线，都在纸带上面；有照片时没有。
    @Test func blankPostcardHasStampBoxAndAddress() throws {
        let layout = bundleLayout, inks = PaperInks(brand: Self.brand, dark: false, high: false)
        func names(_ blank: Bool) -> [String] {
            TimeCardDrawing(layer: .top, layout: layout, blank: blank, paper: .white, inks: inks, pixel: 1 / 3).marks(in: layout.size).map(\.name)
        }
        #expect(names(true).filter { $0 == "address" }.count == 3 && names(true).contains("stampBox"))
        #expect(!names(false).contains("address") && !names(false).contains("stampBox"))
        #expect(layout.stampBox.maxY < layout.band.minY && layout.stampBox.minX > layout.card.midX && layout.addressLines.allSatisfy { $0.minY < layout.band.minY - 4 && $0.maxX < layout.stampBox.minX })
        let picture = try draw(bundle(.missing))
        #expect(picture.share(layout.picture, where: Self.isPhoto) == 0)
        #expect(picture.rgb(layout.stampBox.midX, layout.stampBox.midY).r > 245)
        #expect(picture.rgb(layout.stampBox.midX, layout.stampBox.minY).r < 220, "没有邮票框")
    }

    /// 大字号：票和纸带跟着长，到顶为止；纸带始终在明信片里。
    @Test func everythingGrowsWithTheType() {
        #expect(CardType.scale(0.8) == 1 && CardType.scale(1.3) == 1.3 && CardType.scale(3.2) == CardType.largest)
        let big = PlaceStampLayout(type: CardType.largest)
        #expect(abs(big.size.width / PlaceStampLayout().size.width - CardType.largest) < 0.001 && big.size.width < 300)
        #expect(abs(big.name.height / PlaceStampLayout().name.height - CardType.largest) < 0.001)
        let layout = TimeBundleLayout(size: CGSize(width: 358, height: TimeBundleLayout.height(CardType.largest)), type: CardType.largest, key: "calendar")
        #expect(layout.bandHeight >= 32 * CardType.largest && layout.band.maxY < layout.card.maxY && layout.band.minY > layout.card.minY + 40)
    }

    // MARK: 整页

    /// 整枚票、整捆是一个按钮，读“地名，N 篇”“最近 30 天，N 篇”；取不到封面也不影响。
    @Test func eachCardIsOneButton() async throws {
        AccessibilityTree.build()
        let library = FakeLibrary(), places = FakePlaceNamer()
        places.set("镰仓市", latitude: 35.32, longitude: 139.55)
        library.seed("a", caption: "风很舒服\n— 2026.10.30", date: date(2026, 10, 30), latitude: 35.32, longitude: 139.55)
        library.seed("b", caption: "海边\n— 2026.10.14", date: date(2026, 10, 14), latitude: 35.32, longitude: 139.55)
        let store = await startedStore(library, places: places)
        #expect(await eventually { !store.places.isEmpty })
        let host = try await Host(NavigationStack { SearchView() }.environment(store).environment(Router()).environment(Intelligence())
            .environment(\.brand, Self.brand).environment(\.locale, AppLanguage.current.locale))
        defer { host.close() }
        var labels: [String] = []
        func walk(_ element: NSObject, _ depth: Int) {
            guard depth < 60 else { return }
            if element.isAccessibilityElement, let label = element.accessibilityLabel, element.accessibilityTraits.contains(.button) { labels.append(label) }
            for child in element.accessibilityElements ?? [] { if let child = child as? NSObject { walk(child, depth + 1) } }
            if let view = element as? UIView { view.subviews.forEach { walk($0, depth + 1) } }
        }
        walk(host.window, 0)
        #expect(labels.contains("镰仓市，2 篇"), "\(labels)")
        #expect(labels.contains { $0.hasPrefix("最近 30 天") }, "\(labels)")
    }
}
