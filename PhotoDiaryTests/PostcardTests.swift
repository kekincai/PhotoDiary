import SealKit
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 详情页的明信片：纸卡、角上的邮票、邮戳。
/// 详情页上面还有几页：导航栈走到哪了。
@MainActor @Observable private final class Trail {
    var path: [String] = []
}

private struct TrailStack: View {
    @Bindable var trail: Trail
    var body: some View {
        NavigationStack(path: $trail.path) {
            Color.canvas.navigationDestination(for: String.self) { EntryDetailView(id: $0) }
        }
    }
}

@Suite(.serialized)
@MainActor
struct PostcardTests {
    private func entry(_ caption: String = "风很舒服", taken: Date? = date(2026, 12, 24), place: String? = nil, timeZone: String? = nil) -> DiaryEntry {
        DiaryEntry(id: "postcard", caption: caption, keywords: [], creationDate: taken, latitude: nil, longitude: nil, mediaKind: .photo,
                   isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: place, timeZoneID: timeZone)
    }

    // MARK: 大小

    /// 照片按原比例完整显示；左右和上面的纸边一样宽，下面宽一些嵌日期；纸卡离屏幕边 12。
    @Test func layoutKeepsThePhotoWhole() {
        let phone = CGSize(width: 390, height: 640), margin = PostcardLayout.margin, foot = PostcardLayout.foot
        let wide = PostcardLayout(viewport: phone, ratio: 1.5)
        #expect(wide.card.width == 390 - 24 && wide.photo.width == wide.card.width - margin * 2)
        #expect(abs(wide.photo.width / wide.photo.height - 1.5) < 0.01)
        #expect(wide.card.height == wide.photo.height + margin + foot && foot > margin)
        #expect(wide.photoOrigin == CGPoint(x: margin, y: margin))
        // 竖图：高度到顶（可用高度的 66%），纸卡跟着变窄，不裁也不留白。
        let tall = PostcardLayout(viewport: phone, ratio: 2 / 3)
        #expect(tall.photo.height == (640 * 0.66).rounded() && abs(tall.photo.width / tall.photo.height - 2 / 3) < 0.01)
        #expect(tall.card.width == tall.photo.width + margin * 2)
        // 长截图、全景：照片还是原比例，纸卡留出贴票盖戳的地方。
        for ratio in [CGFloat(0.2), 8] {
            let odd = PostcardLayout(viewport: phone, ratio: ratio)
            #expect(abs(odd.photo.width / odd.photo.height - ratio) / ratio < 0.02)
            #expect(odd.markCenter.x - Postmark.diameter / 2 > 0 && odd.markCenter.y + Postmark.diameter / 2 < odd.card.height)
            #expect(odd.card.width <= 390 - 24)
        }
        // 邮票一直贴在右上角，在纸卡里。
        #expect(wide.stampCenter.x + PostageStamp.size.width / 2 < wide.card.width && wide.stampCenter.y - PostageStamp.size.height / 2 > 0)
    }

    /// 纸卡超过 520 宽，邮票邮戳跟着放大，最多 1.5 倍，仍在右上角、没有出纸卡。
    @Test func postageGrowsOnWideCards() {
        #expect(PostcardLayout(viewport: CGSize(width: 390, height: 700), ratio: 1.5).scale == 1)
        let pad = PostcardLayout(viewport: CGSize(width: 744, height: 1000), ratio: 4 / 3)
        #expect(abs(pad.scale - pad.card.width / 520) < 0.001 && pad.scale > 1.3 && pad.scale < 1.5)
        let huge = PostcardLayout(viewport: CGSize(width: 1366, height: 1600), ratio: 1.6)
        #expect(huge.card.width > 780 && huge.scale == 1.5)
        for layout in [pad, huge] {
            let half = PostageStamp.size.width / 2 * layout.scale
            #expect(abs(layout.card.width - layout.stampCenter.x - half - 6 * layout.scale) < 0.01)
            #expect(abs(layout.stampCenter.x - layout.markCenter.x - 42 * layout.scale) < 0.01)
        }
        // 竖图的纸卡窄，不放大。
        #expect(PostcardLayout(viewport: CGSize(width: 820, height: 1100), ratio: 0.6).scale == 1)
    }

    // MARK: 钢印

    /// 钢印压在邮票上：印心落在邮票的下沿，上半压着票，下半压进照片；纸卡放大时跟着大，不出纸卡。
    @Test(arguments: [[390, 640, 1.5], [390, 640, 2.0 / 3], [744, 1000, 4.0 / 3], [1366, 1600, 1.6]] as [[CGFloat]])
    func steelSealSitsOnTheStampsLowerEdge(room: [CGFloat]) {
        let layout = PostcardLayout(viewport: CGSize(width: room[0], height: room[1]), ratio: room[2]), k = layout.scale, size = PostageStamp.size
        let stamp = CGRect(x: layout.stampCenter.x - size.width / 2 * k, y: layout.stampCenter.y - size.height / 2 * k, width: size.width * k, height: size.height * k)
        let seal = CGRect(x: layout.sealCenter.x - layout.sealSide / 2, y: layout.sealCenter.y - layout.sealSide / 2, width: layout.sealSide, height: layout.sealSide)
        #expect(abs(layout.sealCenter.y - stamp.maxY) < 0.01, "印心不在邮票的下沿")
        #expect(stamp.minX < layout.sealCenter.x && layout.sealCenter.x < stamp.maxX && abs(layout.sealSide - size.width * k) < 0.01)
        #expect(seal.minY > stamp.minY && seal.maxY > stamp.maxY, "不是上半压票、下半压出去")
        #expect(CGRect(origin: .zero, size: layout.card).contains(seal), "钢印出了纸卡")
        #expect(CGRect(origin: layout.photoOrigin, size: layout.photo).contains(CGPoint(x: layout.sealCenter.x, y: seal.maxY - 4)), "下半没有压进照片")
    }

    /// 钢印不沾墨：压在一块平的灰上，印面那一块有了亮有了暗，还是灰的（不加颜色），印外面原样；抬起来就是平的。
    /// 系统画的东西上只叠明暗的那一种（`SteelSealLight`）也一样。印面跟设置里选的走。
    @Test func steelSealShadesWithoutInk() async throws {
        let center = CGPoint(x: 60, y: 60), under = CGRect(x: 40, y: 40, width: 40, height: 40), far = CGRect(x: 2, y: 2, width: 16, height: 16)
        func ground() -> some View { Color(white: 0.6).frame(width: 120, height: 120) }
        let lifted = try await Shot(ground().steelSeal(at: center, side: 46, shown: false), size: 120)
        let base = lifted.darkest(in: far).r
        #expect(lifted.pixels(in: CGRect(x: 0, y: 0, width: 120, height: 120)) { r, _, _ in abs(r - base) > 2 }.isEmpty, "抬起来了还有印子")

        let pressed = try await Shot(ground().steelSeal(at: center, side: 46), size: 120)
        let light = try await Shot(ground().overlay { SteelSealLight(side: 46).position(center) }, size: 120)
        for (name, shot) in [("压进去的", pressed), ("只叠明暗的", light)] {
            let bright = shot.pixels(in: under) { r, _, _ in r > base + 6 }, dark = shot.pixels(in: under) { r, _, _ in r < base - 6 }
            #expect(bright.count > 60 && dark.count > 60, "\(name)：印面上没有明暗（亮 \(bright.count) 暗 \(dark.count)）")
            #expect(shot.pixels(in: CGRect(x: 0, y: 0, width: 120, height: 120)) { r, g, b in abs(r - g) > 3 || abs(g - b) > 3 }.isEmpty, "\(name)：加了颜色")
            #expect(shot.pixels(in: far) { r, _, _ in abs(r - base) > 2 }.isEmpty, "\(name)：印外面也变了")
        }
    }

    /// 详情页的背面：一摞字每行占一格，字号不同的行、折成两行的段、套着的一摞，横格都正好隔一个线距；齿孔占一格、那一格不画线。
    @Test func backOfTheCardKeepsEveryLineOnItsRule() async throws {
        let page = RuledPage()
        var frame = CGRect.zero
        let stack = RuledStack(pitch: page.pitch) {
            Text(verbatim: "2026年12月24日 星期四").font(.footnote).onRules(page)
            Text(verbatim: "今天的风很舒服走了很远的路才回家").font(.diary(RuledPage.size)).onRules(page)
            RuledStack(pitch: page.pitch) {
                PerforationLines(columns: 1, rows: 2).frame(width: 64, height: 4).onRule(page)
                Text(verbatim: "3 年后").font(.footnote).onRules(page)
                Text(verbatim: "又来了一次").font(.diary(RuledPage.size)).onRules(page)
            }
        }
        .frame(width: 220)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        let host = try await Host(ZStack { Color.white.ignoresSafeArea(); stack })
        defer { host.close() }
        try #require(frame.width == 220)
        // 日期一格，正文折成两格，齿孔一格，隔了多久一格，后来写的一格。
        #expect(abs(frame.height - page.pitch * 6) < 0.01, "不是整格：\(frame.height) / \(page.pitch)")
        // 右边没有字的那一竖条里只有横格：五条，齿孔那一格空着。
        let strip = CGRect(x: frame.maxX - 8, y: frame.minY - 2, width: 4, height: frame.height + page.pitch)
        let rows = Set(host.shot().pixels(in: strip) { r, g, b in r + g + b < 750 }.map { $0 / Int(host.window.bounds.width * 3) }).sorted()
        var lines: [CGFloat] = [], start = rows.first ?? 0, last = rows.first ?? 0
        for row in rows.dropFirst() + [Int.max] {
            if row - last > 2 { lines.append(CGFloat(start + last + 1) / 2 / 3); start = row }
            last = row
        }
        try #require(lines.count == 5, "横格不是五条：\(lines)")
        let gaps = zip(lines, lines.dropFirst()).map { $1 - $0 }
        for (gap, rows) in zip(gaps, [1, 1, 2, 1] as [CGFloat]) { #expect(abs(gap - page.pitch * rows) < 0.5, "线距不对：\(gaps) / \(page.pitch)") }
    }

    // MARK: 文字和天色

    /// 只有数字和点，月日的先后跟界面语言走。
    @Test func postmarkDateFollowsTheLanguage() {
        let before = DiaryDates.locale
        defer { DiaryDates.locale = before }
        for (locale, expected) in [("zh-Hans", "12.4"), ("ja", "12.4"), ("en_US", "12.4"), ("en_GB", "4.12")] {
            DiaryDates.locale = Locale(identifier: locale)
            let digits = DiaryDates.postmark(date(2026, 12, 4)).split(separator: ".").compactMap { Int($0) }.map(String.init).joined(separator: ".")
            #expect(digits == expected, "\(locale)")
            #expect(DiaryDates.postmark(date(2026, 12, 4)).allSatisfy { $0.isNumber || $0 == "." }, "\(locale)")
        }
    }

    /// 有地点排地点，没有就排年份。
    @Test func postmarkFallsBackToTheYear() {
        #expect(Postmark.legend(for: entry(place: "镰仓市")) == "镰仓市")
        #expect(Postmark.legend(for: entry()) == "2026")
    }

    /// 地名排不下：先缩字号，再取逗号前、第一个词，最后才是年份；从不截断。
    @Test func longPlaceNamesShrinkThenShorten() throws {
        func fit(_ place: String) -> Postmark.Arc? { Postmark.fit(place, year: "2026") }
        #expect(fit("镰仓市") == Postmark.Arc(text: "镰仓市", size: 7.5))
        let shrunk = try #require(fit("San Francisco"))
        #expect(shrunk.text == "San Francisco" && shrunk.size < 7.5 && shrunk.size >= 7.5 * 0.75)
        #expect(fit("Höfn í Hornafirði")?.text == "Höfn")
        #expect(fit("Reykjavík, Capital Region of Iceland")?.text == "Reykjavík")
        #expect(fit("New York, New York, United States")?.text == "New York")
        #expect(fit("Llanfairpwllgwyngyllgogerychwyrndrobwll")?.text == "2026")
        #expect(Postmark.fit("Llanfairpwllgwyngyllgogerychwyrndrobwll", year: nil) == nil)
        for place in ["Höfn í Hornafirði", "Llanfairpwllgwyngyllgogerychwyrndrobwll", "", " "] {
            #expect(fit(place)?.text.contains("…") == false)
        }
    }

    /// 天色按拍摄地的钟点；没有拍摄时间就是白天。
    @Test func stampFollowsTheHourWhereThePhotoWasTaken() {
        // 东京早上 7 点，是洛杉矶前一天下午 2 点。
        let taken = Date(timeIntervalSince1970: 1_766_527_200)
        let tokyo = PostageStamp.moment(of: entry(taken: taken, timeZone: "Asia/Tokyo"))
        let angeles = PostageStamp.moment(of: entry(taken: taken, timeZone: "America/Los_Angeles"))
        let london = PostageStamp.moment(of: entry(taken: taken, timeZone: "Europe/London"))
        #expect(!tokyo.night && tokyo.look.sky[0].1 == StampScene.Look.day.sky[0].1)
        #expect(!angeles.night && angeles.look.sky[0].1 == StampScene.Look.noon.sky[0].1)
        #expect(london.night)
        #expect(!PostageStamp.moment(of: entry("只有写的日子\n— 2026.12.24", taken: nil)).night)
    }

    /// 邮戳压着的那一块亮不亮，只看那一块。
    @Test func brightnessLooksOnlyUnderTheMark() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            UIColor.white.setFill()
            context.fill(CGRect(x: 60, y: 0, width: 40, height: 40))
        }
        #expect(Postmark.isBright(image, in: CGRect(x: 0.65, y: 0.05, width: 0.3, height: 0.3)))
        #expect(!Postmark.isBright(image, in: CGRect(x: 0.05, y: 0.5, width: 0.3, height: 0.3)))
        #expect(!Postmark.isBright(UIImage(), in: CGRect(x: 0, y: 0, width: 1, height: 1)))
    }

    // MARK: 画出来

    private static let isGreen: (Int, Int, Int) -> Bool = { r, g, b in g > 60 && g > r * 2 && g > b * 2 }

    /// 把明信片排进窗口，照片是一块深绿。返回截图和纸卡的位置。
    private func render(_ entry: DiaryEntry, layout: PostcardLayout, dark: Bool = false, carved: Bool = true,
                        stamped: Bool = true) async throws -> (Shot, CGRect) {
        var frame = CGRect.zero
        let card = Postcard(entry: entry, layout: layout, carved: carved, stamped: stamped) { Color(red: 0, green: 0.4, blue: 0) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        let host = try await Host(ZStack { Color.canvas.ignoresSafeArea(); card }.environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(200))
        defer { host.close() }
        host.window.overrideUserInterfaceStyle = dark ? .dark : .light
        try await Task.sleep(for: .milliseconds(1000))
        try #require(frame.width == layout.card.width)
        return (host.shot(), frame)
    }

    /// 浅色、深色：照片裱在和纸卡里，纸边上压着两道藏青的框线，下边的线断开嵌日期；票有齿孔，票上有太阳；戳在照片上是白的，在票上是墨的。
    @Test(arguments: [false, true]) func postcardIsPaperPhotoStampAndMark(dark: Bool) async throws {
        let layout = PostcardLayout(viewport: CGSize(width: 360, height: 640), ratio: 1.5)
        let (shot, card) = try await render(entry(place: "镰仓市"), layout: layout, dark: dark)

        // 下面的纸边，框线和纸窗之间那一条：和纸的颜色（带一层细纸纹），没有照片。
        let expected = dark ? (38, 54, 74) : (249, 246, 241)
        func paper(_ r: Int, _ g: Int, _ b: Int) -> Bool { abs(r - expected.0) < 26 && abs(g - expected.1) < 26 && abs(b - expected.2) < 26 }
        let strip = CGRect(x: card.minX + 30, y: card.maxY - 20, width: 60, height: 7)
        let all = shot.pixels(in: strip) { _, _, _ in true }
        #expect(shot.pixels(in: strip, where: paper).count == all.count, "纸边不是和纸的颜色")
        let photo = try #require(shot.bounds(in: card.insetBy(dx: 1, dy: 1), where: Self.isGreen))
        #expect(abs(photo.minX - card.minX - PostcardLayout.margin) < 1 && abs(card.maxY - photo.maxY - PostcardLayout.foot) < 1, "\(photo) 在 \(card) 里")

        // 框线是藏青的：左边的纸边上从上到下一直有；下边正中是日期，也是藏青。
        func indigo(_ r: Int, _ g: Int, _ b: Int) -> Bool { dark ? b > 150 && b - r > 60 : r < 100 && b - r > 30 }
        let left = CGRect(x: card.minX + 4, y: card.midY - 30, width: 5.5, height: 60)
        #expect(shot.pixels(in: left, where: indigo).count > 60 * 3, "左边的纸边上没有框线")
        let date = CGRect(x: card.midX - 30, y: card.maxY - 17, width: 60, height: 14)
        #expect(shot.pixels(in: date, where: indigo).count > 150, "下边没有嵌日期")

        // 邮票下沿右半边（戳压不到）：沿着边走，纸和照片一格一格交替，就是齿孔。
        let center = CGPoint(x: card.minX + layout.stampCenter.x, y: card.minY + layout.stampCenter.y)
        let turn = PostageStamp.tilt.radians, bottom = PostageStamp.size.height / 2 - 0.5
        var along: [Bool] = []
        for x in stride(from: CGFloat(0), to: 13, by: 0.33) {
            let p = CGPoint(x: center.x + x * cos(turn) - bottom * sin(turn), y: center.y + x * sin(turn) + bottom * cos(turn))
            // 孔里透出照片（带一点票的影子），齿是票的纸。
            let dot = CGRect(origin: p, size: CGSize(width: 0.34, height: 0.34))
            along.append(!shot.pixels(in: dot) { r, _, _ in r > 120 }.isEmpty)
        }
        let changes = zip(along, along.dropFirst()).filter { $0 != $1 }.count
        #expect(changes >= 4, "票的下沿没有齿孔：\(along.map { $0 ? "纸" : "孔" }.joined())")

        // 太阳在票的右上方。
        // 左半边不看：年底两个人快到山顶了，其中一个穿红的。
        let sky = CGRect(x: center.x, y: center.y - 25, width: 20, height: 30)
        let sun = try #require(shot.bounds(in: sky) { r, g, b in r > 180 && g < 110 && b < 100 }, "票上没有太阳")
        #expect(sun.midY < center.y && abs(sun.width - sun.height) < 1.5 && sun.width > 8, "\(sun)")

        // 戳：照片上的一半是白的，票上的一半是墨。
        let mark = CGPoint(x: card.minX + layout.markCenter.x, y: card.minY + layout.markCenter.y)
        let onPhoto = CGRect(x: mark.x - 27, y: mark.y - 20, width: 40, height: 40)
        #expect(shot.pixels(in: onPhoto) { r, g, b in r > 190 && g > 190 && b > 190 }.count > 300, "照片上没有白色的戳")
    }

    /// 别处已经盖着今天的印：票上只是一轮红日，不刻字。
    @Test func plainSunWhenTheSealIsElsewhere() async throws {
        let layout = PostcardLayout(viewport: CGSize(width: 360, height: 640), ratio: 1.5)
        func carving(_ carved: Bool) async throws -> Int {
            let (shot, card) = try await render(entry(), layout: layout, carved: carved)
            let center = CGPoint(x: card.minX + layout.stampCenter.x, y: card.minY + layout.stampCenter.y)
            let red: (Int, Int, Int) -> Bool = { r, g, b in r > 180 && g < 110 && b < 100 }
            let sun = try #require(shot.bounds(in: CGRect(x: center.x, y: center.y - 25, width: 20, height: 30), where: red))
            // 日心里不是朱红的像素：刻出来的白字。
            let core = sun.insetBy(dx: sun.width * 0.22, dy: sun.height * 0.22)
            return shot.pixels(in: core) { !red($0, $1, $2) }.count
        }
        let plain = try await carving(false), carved = try await carving(true)
        #expect(plain == 0 && carved > 20, "平涂 \(plain)，刻字 \(carved)")
    }

    /// 视频放着时让开：票和戳都不在了，右上角是照片。
    @Test func postageStepsAsideForPlayback() async throws {
        let layout = PostcardLayout(viewport: CGSize(width: 360, height: 640), ratio: 1.5)
        let (shot, card) = try await render(entry(), layout: layout, stamped: false)
        let corner = CGRect(x: card.maxX - 14 - 60, y: card.minY + 15, width: 58, height: 60)
        #expect(shot.pixels(in: corner, where: Self.isGreen).count == shot.pixels(in: corner) { _, _, _ in true }.count)
    }

    /// 详情页一屏最多一枚刻字的印：今天写的，印在日期行尾，票上是平涂的红日；以前写的，印就是票上的太阳。
    @Test(arguments: [true, false]) func detailHasOneCarvedSeal(today: Bool) async throws {
        let day = today ? DayStamp.today : DayStamp(year: 2025, month: 3, day: 9)!
        let library = FakeLibrary()
        library.seed("a", caption: "风很舒服\n— \(String(format: "%04d.%02d.%02d", day.year, day.month, day.day))", date: day.date)
        let store = await startedStore(library)
        let host = try await Host(NavigationStack { EntryDetailView(id: "a") }.environment(store).environment(Router()).environment(Intelligence())
            .environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(1400))
        defer { host.close() }
        let shot = host.shot()
        let red: (Int, Int, Int) -> Bool = { r, g, b in r > 200 && g > 40 && g < 100 && b < 80 }
        let all = try #require(shot.bounds(in: host.window.bounds, where: red), "整页没有朱红")
        // 最上面那一处是票上的太阳，约 11 点；行尾小印 24 点，在它下面很远。
        // 同一行左边可能还有山上那个穿红的人，只看最右边那一团。
        let row = try #require(shot.bounds(in: CGRect(x: 0, y: all.minY, width: host.window.bounds.width, height: 13), where: red))
        let sun = try #require(shot.bounds(in: CGRect(x: row.maxX - 13, y: row.minY, width: 13, height: 13), where: red))
        #expect(abs(sun.width - sun.height) < 1.5 && sun.width > 8, "\(sun)")
        #expect((all.maxY - sun.maxY > 60) == today, "太阳 \(sun)，全部朱红 \(all)")
        let core = sun.insetBy(dx: sun.width * 0.22, dy: sun.height * 0.22)
        #expect((shot.pixels(in: core) { !red($0, $1, $2) }.count > 20) == !today)
    }

    /// 看着的时候这一篇没了（在编辑器里把正文清空了，或者照片在别处删了）：退回上一页，只退一级，不停在那枚空票上。
    @Test func detailGoesBackWhenItsEntryIsGone() async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "风很舒服\n— 2026.10.31", date: date(2026, 10, 31))
        library.seed("b", caption: "另一篇\n— 2026.10.30", date: date(2026, 10, 30))
        let store = await startedStore(library)
        let trail = Trail()
        let host = try await Host(TrailStack(trail: trail).environment(store).environment(Router()).environment(Intelligence())
            .environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(300))
        defer { host.close() }
        trail.path = ["b", "a"]
        try await Task.sleep(for: .milliseconds(900))
        #expect(host.navigation?.viewControllers.count == 3)
        library.externalEdit("a", caption: nil)
        #expect(await eventually(timeout: .seconds(4)) { trail.path == ["b"] }, "这一篇没了，还停在它的页上：\(trail.path)")
        // 只退一级：下面那一篇还在，不跟着退。
        try await Task.sleep(for: .milliseconds(900))
        #expect(trail.path == ["b"])
    }

    /// 打开时就已经不在的（旧的链接）：停在那枚空票上，不自己退。
    @Test func detailStaysOnTheStampWhenOpenedMissing() async throws {
        AccessibilityTree.build()
        let store = await startedStore(FakeLibrary())
        let trail = Trail()
        let host = try await Host(TrailStack(trail: trail).environment(store).environment(Router()).environment(Intelligence())
            .environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(300))
        defer { host.close() }
        trail.path = ["没有"]
        try await Task.sleep(for: .milliseconds(1200))
        #expect(trail.path == ["没有"])
    }

    /// 照片已经不在了：整页是页面的底色（浅色是白，深色是藏青的夜色），不是系统的白底黑底。
    @Test(arguments: [false, true]) func missingPhotoPageIsPaper(dark: Bool) async throws {
        let store = await startedStore(FakeLibrary())
        let host = try await Host(NavigationStack { EntryDetailView(id: "没有") }.environment(store).environment(Router()).environment(Intelligence())
            .environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(200))
        defer { host.close() }
        host.window.overrideUserInterfaceStyle = dark ? .dark : .light
        try await Task.sleep(for: .milliseconds(700))
        let expected = dark ? (0x0B, 0x12, 0x1C) : (0xFF, 0xFF, 0xFF), bounds = host.window.bounds
        for y in [bounds.height * 0.25, bounds.height * 0.8, bounds.height - 12] {
            let strip = CGRect(x: 20, y: y, width: 60, height: 6)
            let paper = host.shot().pixels(in: strip) { abs($0 - expected.0) + abs($1 - expected.1) + abs($2 - expected.2) < 9 }
            #expect(paper.count == host.shot().pixels(in: strip) { _, _, _ in true }.count, "\(y) 处不是页面的底色")
        }
    }
}
