import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 日记列表和册页的版面：一张明信片上每样东西在哪、正文怎么断行、邮编格多宽、整版邮票怎么排。只算数，不画。
@MainActor
struct JournalLayoutTests {
    private func entry(width: Int = 4032, height: Int = 3024, place: String? = "京都市", caption: String = "银杏") -> DiaryEntry {
        DiaryEntry(id: "e", caption: caption, keywords: [], creationDate: date(2026, 12, 24), latitude: 35, longitude: 135.7,
                   mediaKind: .photo, isCloudShared: false, pixelWidth: width, pixelHeight: height, placeName: place)
    }
    private let long = "风很舒服，第一次用新镜头拍日落。在河边坐到天黑，回去的路上买了关东煮，一路走一路吃，到家已经九点多了，洗完澡又把今天的照片从头看了一遍。"
    private let spread = SpreadLayout(width: 390, viewportHeight: 700)

    // MARK: 照片的样子

    /// 竖的照片竖着贴，横的、方的、不知道尺寸的横着贴；长图和全景收到 0.56…2.4 之间。
    @Test func photoShapeFollowsTheProportions() {
        #expect(PhotoShape(entry(width: 3024, height: 4032)) == .portrait)
        #expect(PhotoShape(entry()) == .landscape && PhotoShape(entry(width: 3000, height: 3000)) == .landscape)
        #expect(PhotoShape(entry(width: 0, height: 0)) == .landscape)
        #expect(PhotoShape.ratio(entry(width: 1000, height: 9000)) == 0.56 && PhotoShape.ratio(entry(width: 9000, height: 1000)) == 2.4)
        #expect(abs(PhotoShape.ratio(entry(width: 0, height: 0)) - 4 / 3) < 0.001)
        let wide = PhotoShape.rowSize(entry()), tall = PhotoShape.rowSize(entry(width: 3024, height: 4032))
        #expect(wide.width > wide.height && tall.height > tall.width)
        #expect(abs(tall.width / tall.height - 0.75) < 0.001, "竖的照片没有按原比例贴")
    }

    // MARK: 头条

    /// 每月第一篇：照片在上、通信栏在下，样样都在卡片里；和详情页一样左右各留 12。
    @Test(arguments: [(4032, 3024), (3024, 4032), (6000, 2000), (0, 0)]) func leadCardKeepsEverythingOnThePaper(width: Int, height: Int) {
        let entry = entry(width: width, height: height, caption: long)
        let card = spread.card(for: entry, isLead: true, type: 1), paper = CGRect(origin: .zero, size: card.size)
        #expect(card.size.width == 390 - (Metrics.page - 4) * 2)
        let inner = paper.insetBy(dx: ReplyCardLayout.leadMargin - 0.01, dy: ReplyCardLayout.leadMargin - 0.01)
        #expect(inner.contains(card.photo), "照片出了纸边：\(card.photo)")
        #expect(inner.contains(card.stamp), "邮票出了纸边：\(card.stamp)")
        #expect(card.photo.height <= spread.leadMaxHeight + 0.01)
        // 取图的尺寸取整到点，和贴上去的差不到一点。
        let fetched = spread.photoSize(for: entry, isLead: true)
        #expect(abs(card.photo.width - fetched.width) <= 0.5 && abs(card.photo.height - fetched.height) <= 0.5, "取图的尺寸和贴上去的不一样大：\(card.photo.size) \(fetched)")
        // 通信栏在照片下面那道线以下。
        let rule = card.divider.0.y
        #expect(card.divider.0.y == card.divider.1.y && rule > card.photo.maxY)
        #expect(card.boxes.y > rule && card.writing.y > rule)
        #expect(card.size.height >= card.writing.y + card.pitch * CGFloat(card.lines.count))
        for line in card.lines { #expect(card.writing.x + line.width <= card.size.width - ReplyCardLayout.leadMargin + 0.01) }
    }

    /// 横的照片顶满卡片，邮票贴在通信栏里；竖的照片右边空出一条，邮票贴在那里。
    @Test func leadStampSitsBesideAPortraitPhoto() {
        let wide = spread.card(for: entry(), isLead: true, type: 1)
        #expect(wide.stamp.minY > wide.photo.maxY)
        #expect(abs(wide.photo.width - (wide.size.width - ReplyCardLayout.leadMargin * 2)) < 0.01)
        let tall = spread.card(for: entry(width: 3024, height: 4032), isLead: true, type: 1)
        #expect(tall.stamp.minX > tall.photo.maxX && tall.stamp.minY == ReplyCardLayout.leadMargin)
        #expect(abs(tall.photo.width / tall.photo.height - 0.75) < 0.01)
    }

    /// 戳还在旁边的那几行短一点，绕开它；没有地点的一篇不画邮编格，字往上提。
    @Test func leadWritingGoesRoundThePostmark() throws {
        let card = spread.card(for: entry(caption: long), isLead: true, type: 1)
        let first = try #require(card.lines.first), last = try #require(card.lines.last)
        #expect(card.writing.x + first.width < card.mark.x - Postmark.diameter / 2 * card.markScale, "第一行压着戳")
        #expect(last.width >= first.width)
        let nowhere = spread.card(for: entry(place: nil, caption: long), isLead: true, type: 1)
        #expect(nowhere.writing.y < card.writing.y)
    }

    // MARK: 余篇

    /// 其余各篇：照片在左、通信栏在右。邮编格、地名都在邮票和戳的左边，正文不出右边。
    @Test(arguments: [(4032, 3024), (3024, 4032)]) func rowCardPutsThePhotoOnTheLeft(width: Int, height: Int) {
        let entry = entry(width: width, height: height, caption: long)
        let card = spread.card(for: entry, isLead: false, type: 1), paper = CGRect(origin: .zero, size: card.size)
        let m = ReplyCardLayout.margin
        #expect(card.size.width == spread.rowWidth)
        #expect(paper.insetBy(dx: m - 0.01, dy: m - 0.01).contains(card.photo), "照片出了纸边：\(card.photo)")
        #expect(card.photo.minX == m && card.stamp.maxX == card.size.width - m && card.stamp.minY == m)
        #expect(card.boxes.x > card.photo.maxX && card.writing.x > card.photo.maxX)
        #expect(card.divider.0.x > card.photo.maxX && card.divider.0.x < card.boxes.x)
        #expect(card.place.maxX < card.mark.x, "地名伸到戳底下了")
        let boxes = PostalBoxes.width(PostalBoxes.usual, cell: card.boxCell)
        #expect(card.boxes.x + boxes <= card.stamp.minX, "邮编格碰到邮票")
        #expect(card.size.height >= card.writing.y + card.pitch * CGFloat(card.lines.count))
        for line in card.lines { #expect(card.writing.x + line.width <= card.size.width - m) }
    }

    /// 横的照片跟着卡片长高，竖的保持比例、上下居中；横的卡片字多字少差不多一样高（写满三行的会高出不到一点）。
    @Test func rowPhotoFillsOrCentres() {
        let short = spread.card(for: entry(), isLead: false, type: 1), wordy = spread.card(for: entry(caption: long), isLead: false, type: 1)
        #expect(abs(short.size.height - wordy.size.height) < 2, "横的卡片高矮不一样：\(short.size.height)、\(wordy.size.height)")
        #expect(short.photo.height == short.size.height - ReplyCardLayout.margin * 2 && wordy.photo.height == wordy.size.height - ReplyCardLayout.margin * 2)
        let portrait = entry(width: 3024, height: 4032, caption: long), tall = spread.card(for: portrait, isLead: false, type: 1)
        #expect(tall.photo.size == PhotoShape.rowSize(portrait))
        #expect(abs(tall.photo.midY - tall.size.height / 2) < 0.01)
    }

    /// 辅助功能大字号：每一篇都是照片在上，地名自己占一行，在邮编格下面。
    @Test func stackedCardsPutThePlaceOnItsOwnLine() {
        let stacked = SpreadLayout(width: 390, viewportHeight: 700, stacked: true)
        for lead in [true, false] {
            let card = stacked.card(for: entry(caption: long), isLead: lead, type: 2)
            #expect(card.photo.maxY < card.divider.0.y && card.boxes.y > card.divider.0.y)
            #expect(card.place.minY > card.boxes.y + card.boxCell.height, "地名没有另起一行")
            #expect(card.writing.y >= card.place.maxY)
        }
        #expect(stacked.rowColumns.count == 1 && SpreadLayout(width: 1024, viewportHeight: 700).rowColumns.count == 2)
        #expect(SpreadLayout(width: 1024, viewportHeight: 700, stacked: true).rowColumns.count == 1)
    }

    // MARK: 正文

    /// 字多了只留几行，最后一行收成省略号；格线比字多一行。
    @Test func writingStopsAtTheLimit() throws {
        let font = CardWriting.font(13.5)
        let lines = CardWriting.lines(entry(caption: long), limit: 3, font: font) { _ in 158 }
        #expect(lines.count == 3 && lines.allSatisfy { $0.width == 158 && $0.lead.isEmpty })
        #expect(try #require(lines.last).text.hasSuffix("…") && !lines[0].text.hasSuffix("…"))
        #expect(long.hasPrefix(lines[0].text + lines[1].text), "断行时丢了字")
        let one = CardWriting.lines(entry(), limit: 3, font: font) { _ in 158 }
        #expect(one == [CardWriting.Line(width: 158, text: "银杏")])
        let ruled = CardWriting.ruled(one, count: 3) { CGFloat(100 + $0) }
        #expect(ruled.map(\.width) == [158, 101, 102] && ruled.dropFirst().allSatisfy { $0.text.isEmpty })
        #expect(CardWriting.ruled(lines, count: 2) { _ in 0 } == lines, "格线比字少时把字删了")
    }

    /// 只有标签的一篇没有正文；写过不止一次的另起一行接最近那段，开头写着隔了多久。
    @Test func writingShowsTheLatestPassage() throws {
        let font = CardWriting.font(13.5)
        #expect(CardWriting.lines(entry(caption: "#旅行# #镰仓#\n— 2026.10.30"), limit: 3, font: font) { _ in 158 }.isEmpty)
        let twice = entry(caption: "海边的风很大\n— 2023.10.30\n\n又来了一次\n— 2026.10.30")
        let when = try #require(DiaryExcerpt(twice).later).when
        let lines = CardWriting.lines(twice, limit: 3, font: font) { _ in 300 }
        #expect(lines.count == 2 && lines[0].text == "海边的风很大" && lines[0].lead.isEmpty)
        #expect(lines[1].lead == when + "  " && lines[1].text == "又来了一次")
    }

    /// 断行回头让一两个字下去，卡片多宽都一样：字一个不丢，开引号、开括号不留在行尾，段末不剩孤零零的一个字。
    @Test func lineBreaksAreTidied() {
        let font = CardWriting.font(13.5)
        let text = "她在门口站了很久才说“今天的风真好”又说「明天还来」然后就走了再也没有回头看过一眼"
        for width in stride(from: CGFloat(96), through: 260, by: 1) {
            let lines = CardWriting.lines(entry(caption: text), limit: 30, font: font) { _ in width }
            #expect(lines.map(\.text).joined() == text, "宽 \(width)：断行时丢了字")
            for line in lines.dropLast() {
                #expect(!"“‘「『（《〈【".contains(line.text.last ?? " "), "宽 \(width)：开引号留在了行尾「\(line.text)」")
            }
            if lines.count > 1 { #expect((lines.last?.text.count ?? 0) >= 2, "宽 \(width)：最后一行只剩一个字") }
        }
    }

    /// 不把一个词拆在两行：两个字的词断在中间的，整个词一起下去。
    @Test func wordsAreNotSplitAcrossLines() {
        let font = CardWriting.font(13.5)
        let text = "回去的路上买了关东煮一路走一路吃到家已经九点多了洗完澡又把今天拍的照片从头到尾看了一遍才睡觉"
        for width in stride(from: CGFloat(96), through: 260, by: 1) {
            let lines = CardWriting.lines(entry(caption: text), limit: 30, font: font) { _ in width }
            #expect(lines.map(\.text).joined() == text, "宽 \(width)：断行时丢了字")
            let broken = lines.map(\.text).joined(separator: "|")
            for word in ["回去", "路上", "已经", "今天", "照片", "睡觉"] {
                #expect(!broken.contains("\(word.prefix(1))|\(word.suffix(1))"), "宽 \(width)：“\(word)”拆在了两行 \(broken)")
            }
        }
    }

    /// 钢印压在邮票上：印心落在邮票的下沿、和邮票一样宽，上半压着票，下半落在卡纸上，不出卡片。头条、余篇、叠着排的都一样。
    @Test(arguments: [(4032, 3024), (3024, 4032), (6000, 2000)]) func steelSealSitsOnTheStampsLowerEdge(width: Int, height: Int) {
        let entry = entry(width: width, height: height, caption: long)
        let stacked = SpreadLayout(width: 390, viewportHeight: 700, stacked: true)
        for card in [spread.card(for: entry, isLead: true, type: 1), spread.card(for: entry, isLead: false, type: 1), stacked.card(for: entry, isLead: false, type: 1)] {
            let seal = CGRect(x: card.sealCenter.x - card.sealSide / 2, y: card.sealCenter.y - card.sealSide / 2, width: card.sealSide, height: card.sealSide)
            #expect(card.sealCenter.y == card.stamp.maxY && card.sealSide == card.stamp.width, "印心不在邮票的下沿，或和邮票不一样宽")
            #expect(card.stamp.minX < card.sealCenter.x && card.sealCenter.x < card.stamp.maxX)
            #expect(seal.minY >= card.stamp.minY && seal.maxY > card.stamp.maxY, "不是上半压票、下半压纸：\(seal) \(card.stamp)")
            #expect(CGRect(origin: .zero, size: card.size).contains(seal), "钢印出了卡片：\(seal) \(card.size)")
        }
    }

    // MARK: 邮编格

    /// 日本的是邮便记号加 3 + 4 格；别处有几位排几格；没查到的照日本的样子空着七格、不画记号。
    @Test func postalBoxesFollowTheCountry() {
        let cell = CGSize(width: 16, height: 21)
        let japan = PostalBoxes.width(PostalCode(country: "JP", code: "248-0006"), cell: cell)
        let america = PostalBoxes.width(PostalCode(country: "US", code: "94103"), cell: cell)
        let unknown = PostalBoxes.width(PostalCode(country: nil, code: nil), cell: cell)
        #expect(abs(america - (5 * 16 + 4 * 1.6)) < 0.01)
        #expect(abs(unknown - (7 * 16 + 6 * 1.6 + 6)) < 0.01)
        #expect(abs(japan - (unknown + 16 * 1.1 + 4)) < 0.01)
        #expect(PostalBoxes.width(PostalBoxes.usual, cell: cell) == japan)
    }

    /// 最长的一排（记号加七格）正好放进给的宽度，格子不比给的高。
    @Test(arguments: [CGFloat(90), 119, 160, 400]) func postalCellFitsTheRoom(room: CGFloat) {
        let cell = PostalBoxes.cell(fitting: room, tallest: 17)
        #expect(PostalBoxes.width(PostalBoxes.usual, cell: cell) <= room + 0.01)
        #expect(cell.height <= 17 + 0.01 && abs(cell.width / cell.height - 0.77) < 0.001)
    }

    /// 邮编存成“国家 邮编”；一格一个字，去掉空格和连字符，最多 8 格。
    @Test func postalCodeRoundTrips() {
        let code = PostalCode(country: "JP", code: "248-0006")
        #expect(code.characters == Array("2480006") && code.isJapanese)
        #expect(PostalCode(stored: code.stored) == code && code.stored == "JP 248-0006")
        #expect(PostalCode(country: nil, code: nil).stored.isEmpty && PostalCode(stored: "") == PostalCode(country: nil, code: nil))
        let british = PostalCode(country: "GB", code: "sw1a 1aa")
        #expect(String(british.characters) == "SW1A1AA" && !british.isJapanese)
        #expect(PostalCode(country: "XX", code: "1234567890").characters.count == PostalCode.most)
        #expect(!PostalCode(country: "JP", code: "12345").isJapanese, "位数不对的日本邮编按日本的格子画了")
    }

    // MARK: 册页

    /// iPhone 一排 4 枚，大字号 3 枚；宽屏上一枚大约 160 宽，能放几枚放几枚（11 寸的 iPad 横着 7 枚、竖着 5 枚）。整排票不出版纸。
    @Test(arguments: [(390.0, false, false, 4), (390.0, false, true, 3), (320.0, false, false, 4), (1024.0, true, false, 6), (1024.0, true, true, 4),
                      (1194.0, true, false, 7), (834.0, true, false, 5), (500.0, true, false, 4)])
    func albumSheetFillsThePage(width: Double, wide: Bool, large: Bool, columns: Int) {
        let layout = AlbumLayout(width: width, wide: wide, large: large)
        #expect(layout.columns == columns)
        #expect(layout.side >= 0 && layout.stamp * CGFloat(columns) + layout.side * 2 <= layout.sheet + 0.01)
        #expect(layout.sheet - layout.stamp * CGFloat(columns) < CGFloat(columns) / layout.scale + 0.01, "版纸两边空得太多")
        // 齿孔：横竖都是整数个孔距，孔距离目标值差不出百分之三。
        #expect(abs(layout.pitch * CGFloat(layout.across) - layout.stamp) < 0.001)
        #expect(abs(layout.pitch / AlbumLayout.pitch - 1) < 0.03)
        #expect(abs(layout.row - CGFloat(layout.down) * layout.pitch) <= 0.5 / layout.scale + 0.001)
    }

    /// 照片是方的，下面留一条票白放面值；今天的红日印放得进那一条。
    @Test(arguments: [CGFloat(1), 1.5, 2.4]) func albumStampLeavesRoomForTheValue(type: CGFloat) {
        let layout = AlbumLayout(width: 390, wide: false, type: type)
        #expect(layout.photo == layout.stamp - layout.border * 2 && layout.photo > 60)
        #expect(layout.frameBottom > layout.border + layout.photo && layout.frameBottom < layout.row)
        #expect(layout.strip >= layout.digit, "票白放不下面值")
        #expect(layout.baseline > layout.frameBottom && layout.baseline < layout.row)
        #expect(layout.seal <= layout.strip && layout.sealTop >= layout.frameBottom - 0.5)
        #expect(layout.value <= 12 * 2, "面值跟着字号长过头了")
    }

    /// 月份纸签：头一枚附票整个滚出去才出现；每个月是一枚附票加它的票，连着排。
    @Test func albumPillTellsTheMonthAtTheTop() {
        let layout = AlbumLayout(width: 390, wide: false), row = layout.row, counts = [10, 3, 1]
        #expect(layout.pillMonth(at: 0, counts: counts) == nil && layout.pillMonth(at: row - 1, counts: counts) == nil)
        #expect(layout.pillMonth(at: row + 20, above: 30, counts: counts) == nil, "状态栏底下还露着附票就出现了")
        // 第一个月：附票加 10 枚占 11 格，前两排半；第四排（第 12 格起）已经是第二个月。
        let firstMonth: [CGFloat] = [1, 2, 2.9]
        #expect(firstMonth.map { layout.pillMonth(at: row * $0 + 0.01, counts: counts) } == [0, 0, 0])
        #expect(layout.pillMonth(at: row * 3 + 0.01, counts: counts) == 1)
        #expect(layout.pillMonth(at: row * 4 + 0.01, counts: counts) == 2)
        #expect(layout.pillMonth(at: 99_999, counts: counts) == 2)
        #expect(layout.pillMonth(at: 99_999, counts: []) == nil && AlbumLayout(width: 0, wide: false).pillMonth(at: 99_999, counts: counts) == nil)
        var last = 0
        for y in stride(from: row, to: row * 6, by: 7) {
            let month = layout.pillMonth(at: y, counts: counts) ?? -1
            #expect(month >= last, "\(y)：往下滚月份倒回去了")
            last = month
        }
    }
}
