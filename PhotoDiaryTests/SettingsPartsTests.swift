import SealKit
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 设置各页自己画的件：开关、单据、号牌、分段、时间滚轮、一版小邮票、样张、日戳。
@Suite(.serialized)
@MainActor
struct SettingsPartsTests {
    private static let brand = Color(hex: "#2F6690")
    private func isBrand(_ r: Int, _ g: Int, _ b: Int) -> Bool { abs(r - 0x2F) < 12 && abs(g - 0x66) < 12 && abs(b - 0x90) < 12 }
    private func isWhite(_ r: Int, _ g: Int, _ b: Int) -> Bool { r > 252 && g > 252 && b > 252 }

    // MARK: 开关

    /// 开：圆牌在右边，是一轮主题色的日，里面一圈白线，左半边露出水色；关：圆牌在左边，是空的纸牌，没有水。都没有朱红。
    @Test func switchSlidesTheCoinAndUncoversTheWater() async throws {
        func isWater(_ r: Int, _ g: Int, _ b: Int) -> Bool { abs(r - 0x5C) < 10 && abs(g - 0x9C) < 10 && abs(b - 0xCB) < 10 }
        for on in [true, false] {
            let shot = try await Shot(SunSwitch(isOn: on).environment(\.brand, Self.brand).environment(\.colorScheme, .light), size: 100)
            let frame = CGRect(origin: .zero, size: SunSwitch.size), center = SwitchDrawing.center(on ? 1 : 0)
            let coin = CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20)
            #expect(on ? center.x > 27 : center.x < 27)
            let tinted = shot.pixels(in: coin, where: isBrand).count
            #expect(on ? tinted > 1500 : tinted == 0, "\(on)：圆牌上的主题色 \(tinted)")
            let white = shot.pixels(in: coin, where: isWhite).count
            #expect(on ? (60..<1200).contains(white) : white > 1500, "\(on)：圆牌上的白 \(white)")
            #expect(shot.pixels(in: frame) { r, g, b in r > 190 && g < 110 && b < 90 }.isEmpty)
            let water = shot.pixels(in: CGRect(x: 2, y: 3, width: 25, height: 22), where: isWater).count
            #expect(on ? water > 2000 : water == 0, "\(on)：水 \(water)")
            #expect(shot.contrast(in: CGRect(x: 26, y: 0, width: 4, height: 8)) > 1.5, "槽没有内沿")
        }
    }

    /// 深浅两种外观下，关着的圆牌和槽都看得出边。
    @Test(arguments: [UIUserInterfaceStyle.light, .dark]) func switchEdgesStandOut(style: UIUserInterfaceStyle) async throws {
        let host = try await Host(ZStack(alignment: .topLeading) { Color.paperCard; SunSwitch(isOn: false) }.ignoresSafeArea(), settle: .milliseconds(200))
        defer { host.close() }
        host.window.overrideUserInterfaceStyle = style
        try await Task.sleep(for: .milliseconds(500))
        let shot = host.shot()
        // 右半边只有槽，左边那块有圆牌。
        #expect(shot.contrast(in: CGRect(x: 40, y: 0, width: 14, height: 28)) > 3)
        #expect(shot.contrast(in: CGRect(x: 6, y: 8, width: 16, height: 12)) > 1.2)
    }

    /// 滑到半路圆牌是扁的，两头是圆的；“减少动态效果”时没有动画。
    @Test func switchCoinSquashesOnTheWay() throws {
        func coin(_ progress: Double) throws -> CGRect {
            let marks = SwitchDrawing(progress: progress, brand: Self.brand, dark: false, high: false).marks
            return try #require(marks.first { $0.name == "coin" }).path.boundingRect
        }
        for end in [0.0, 1] {
            let box = try coin(end)
            #expect(abs(box.width - 20) < 0.01 && abs(box.height - 20) < 0.01)
        }
        let middle = try coin(0.5)
        #expect(middle.width > 21 && middle.height < 18)
        #expect(SwitchDrawing.motion(still: true) == nil && SwitchDrawing.motion(still: false) != nil)
        #expect(SwitchDrawing.slot.contains(try coin(1.04)), "弹过头出了槽")
    }

    // MARK: 单据

    /// 两行之间一道通栏的格线；展开出来的内容和上一行之间没有线。
    @Test func cardDrawsRulesAcrossBetweenRowsOnly() async throws {
        let card = SettingsCard {
            Color.clear.frame(height: 40)
            Color.clear.frame(height: 40)
            Color.clear.frame(height: 40).joinsPreviousRow()
        }
        let shot = try await Shot(card.frame(width: 200).environment(\.colorScheme, .light), size: 200)
        func line(at y: CGFloat) -> CGRect? {
            shot.bounds(in: CGRect(x: 4, y: y - 2, width: 192, height: 4)) { r, g, b in r + g + b < 735 }
        }
        let first = try #require(line(at: 40.25), "第一、二行之间没有线")
        #expect(first.minX < 5 && first.maxX > 195, "格线没有从左边到右边：\(first)")
        #expect(first.height <= 1)
        #expect(line(at: 80.5) == nil, "展开的内容上面不该有线")
    }

    /// 栏目格和填写格之间一道竖线，和行一样高；没有值、没有栏目名的行，竖线和行尾的符号也在同一处。
    @Test func rowsShareOneColumnRule() async throws {
        let column = SettingsMetrics.column
        let card = SettingsCard {
            SettingsRow(title: Text(verbatim: "主题色"), value: Text(verbatim: "湖蓝"), symbol: "glyph.chevron.right")
            SettingsRow(title: Text(verbatim: "说明格式"), symbol: "glyph.chevron.right")
            ExpandedCell { Color.clear.frame(width: 20, height: 60) }.joinsPreviousRow()
        }
        let shot = try await Shot(card.frame(width: 330).environment(\.colorScheme, .light), size: 330)
        // 第一行、第二行的中间，和展开的那一块。
        for y in [8, 56, 120] as [CGFloat] {
            let rule = try #require(shot.bounds(in: CGRect(x: column - 6, y: y, width: 12, height: 30)) { r, g, b in r + g + b < 735 }, "\(y)：没有竖线")
            #expect(abs(rule.midX - column) < 1.2 && rule.height > 29, "\(y)：竖线在 \(rule)，栏目格宽 \(column)")
        }
        let chevrons = [0, 49].map { shot.bounds(in: CGRect(x: 280, y: $0 + 10, width: 48, height: 28)) { r, g, b in r + g + b < 600 } }
        let first = try #require(chevrons[0]), second = try #require(chevrons[1], "没有值的行，行尾的符号没在最右边")
        #expect(abs(first.minX - second.minX) < 1)
    }

    /// 平常栏目和内容并排；辅助功能的大字号下改成上下排，行更高。长的行名折行，不截断。
    @Test func rowStacksAtAccessibilitySizes() {
        func height(_ title: String, _ size: DynamicTypeSize) -> CGFloat {
            let row = SettingsRow(title: Text(verbatim: title), value: Text(verbatim: "跟随系统")).environment(\.dynamicTypeSize, size)
            return UIHostingController(rootView: row).sizeThatFits(in: CGSize(width: 330, height: 1000)).height
        }
        #expect(height("界面语言", .large) == SettingsMetrics.rowHeight)
        #expect(height("界面语言", .accessibility3) > 100)
        #expect(height("Export Diagnostic Log", .large) >= SettingsMetrics.rowHeight)
        #expect(height("Export Diagnostic Log and more", .large) > height("Log", .large))
    }

    /// 三种语言里，每个行名最多折两行，最长的那个词放得进栏目格。
    @Test func rowNamesFitTheirColumn() throws {
        defer { AppLanguage.apply(AppLanguage.stored, persist: false); AppLanguage.apply(.chinese, persist: false) }
        let keys = ["外观", "主题色", "印章", "晚间提醒", "提醒时间", "界面语言", "照片访问", "选择更多照片", "隐藏的说明", "说明格式",
                    "导出全部日记", "导出诊断日志", "重建索引", "刻法", "印形", "印文", "添加…"]
        let font = UIFont.systemFont(ofSize: 15)
        for language in [AppLanguage.chinese, .japanese, .english] {
            AppLanguage.apply(language, persist: false)
            let room = SettingsMetrics.column - SettingsMetrics.inset - 6
            for name in keys.map({ Bundle.app.localizedString(forKey: $0, value: nil, table: nil) }) + ["Apple Intelligence"] {
                func width(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
                #expect(name.split(separator: " ").allSatisfy { language != .english || width(String($0)) <= room }, "\(name) 有一个词比栏目格宽")
                let lines = (name as NSString).boundingRect(with: CGSize(width: room, height: 500), options: .usesLineFragmentOrigin,
                                                            attributes: [.font: font], context: nil).height / font.lineHeight
                #expect(lines < 2.2, "\(name) 折了 \(lines) 行")
            }
        }
    }

    /// 窗口号牌：藏青的底、白的数字，下沿压进单据一点；深色下反过来，数字也看得清。
    @Test func windowSignHangsOverTheCard() async throws {
        let card = SettingsCard(window: 3, title: Text(verbatim: "信箱")) { Color.clear.frame(height: 60) }.frame(width: 300)
        let host = try await Host(ZStack(alignment: .topLeading) { Color.canvas; card }.ignoresSafeArea())
        defer { host.close() }
        func isInk(_ r: Int, _ g: Int, _ b: Int) -> Bool { abs(r - 0x14) < 12 && abs(g - 0x24) < 12 && abs(b - 0x3A) < 12 }
        let shot = host.shot()
        let sign = try #require(shot.bounds(in: CGRect(x: 0, y: 0, width: 37, height: 60), where: isInk), "没有号牌")
        #expect(abs(sign.minX - SettingsMetrics.inset) < 1 && abs(sign.width - 24) < 1 && abs(sign.height - 26) < 1, "\(sign)")
        // 单据的上沿那道线，在号牌右边找。
        let top = try #require(shot.bounds(in: CGRect(x: 200, y: 0, width: 60, height: 40)) { r, g, b in r + g + b < 735 }, "没有单据的上沿")
        #expect(abs(sign.maxY - top.minY - WindowSign.overlap) < 1.5, "号牌底 \(sign.maxY)，单据上沿 \(top.minY)")
        host.window.overrideUserInterfaceStyle = .dark
        try await Task.sleep(for: .milliseconds(500))
        #expect(host.shot().contrast(in: sign.insetBy(dx: 5, dy: 5)) > 7)
    }

    /// 宽屏（iPad、横屏）上单据最宽 640，居中；窄屏铺到页边。
    @Test(arguments: [900 as CGFloat, 380]) func cardsStayAReadingColumnOnWideScreens(width: CGFloat) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 400)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: SettingsPage { SettingsCard { Color.red.frame(height: 60) } })
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(600))
        let card = try #require(Shot(window: window).bounds(in: window.bounds) { r, g, b in r > 200 && g < 90 && b < 90 })
        #expect(abs(card.width - min(window.safeAreaLayoutGuide.layoutFrame.width - Metrics.page * 2, 640)) < 1.5, "单据宽 \(card.width)")
        // 在安全区里居中：Duo 的侧栏占着一边。
        let safe = window.safeAreaLayoutGuide.layoutFrame
        #expect(abs(card.midX - safe.midX) < 1.5, "没有居中：\(card.midX)，安全区 \(safe)")
    }

    // MARK: 分段

    /// 平常排成一行，窄了先收起图标，字号太大时竖着排。
    @Test func segmentsStackAtHugeSizes() {
        func height(_ size: DynamicTypeSize, width: CGFloat = 326) -> CGFloat {
            UIHostingController(rootView: AppearanceSegments(selection: .constant(.system)).environment(\.dynamicTypeSize, size))
                .sizeThatFits(in: CGSize(width: width, height: 1000)).height
        }
        #expect(height(.large) == 44)
        func fits(_ width: CGFloat) -> CGFloat {
            UIHostingController(rootView: AppearanceSegments(selection: .constant(.system))).sizeThatFits(in: CGSize(width: width, height: 1000)).height
        }
        #expect(fits(222) == 44, "390 宽的屏幕上，填写格里排不成一行")
        #expect(fits(170) == 44, "收起图标还排不成一行")
        #expect(fits(100) > 130)
        #expect(height(.accessibility5, width: 222) > 130)
    }

    /// 选中的那张往上抽两点，底下露出一道深的纸边；没选的两张不动。
    @Test func selectedSegmentIsPulledUp() async throws {
        for (index, option) in Appearance.allCases.enumerated() {
            let shot = try await Shot(AppearanceSegments(selection: .constant(option)).environment(\.brand, Self.brand).frame(width: 330), size: 330)
            for i in 0..<3 {
                // 每张票正中一条，从上往下找纸从哪里开始。
                let strip = CGRect(x: 110 * CGFloat(i) + 20, y: 0, width: 6, height: 6)
                let top = try #require(shot.bounds(in: strip) { r, g, b in r + g + b < 740 }, "第 \(i + 1) 张没画出来").minY
                #expect(abs(top - (i == index ? 0 : 2)) < 0.4, "选了 \(option.rawValue)，第 \(i + 1) 张从 \(top) 开始")
                let foot = shot.pixels(in: CGRect(x: 110 * CGFloat(i) + 20, y: 41, width: 6, height: 3)) { r, g, b in r + g + b < 520 }.count
                #expect(i == index ? foot >= 60 : foot <= 40, "第 \(i + 1) 张下面的纸边 \(foot)")
            }
        }
    }

    // MARK: 时间

    @Test func replacingHourOrMinuteKeepsTheOther() {
        #expect(TimeWheels.replacing(hour: 7, in: 21 * 60 + 35) == 7 * 60 + 35)
        #expect(TimeWheels.replacing(minute: 5, in: 21 * 60 + 35) == 21 * 60 + 5)
        #expect(TimeWheels.replacing(hour: 0, in: 59) == 59)
        #expect(TimeWheels.replacing(minute: 59, in: 23 * 60) == 23 * 60 + 59)
    }

    @Test func wheelTitlesFollowTheRegion() {
        let saved = DiaryDates.locale
        defer { DiaryDates.locale = saved }
        DiaryDates.locale = Locale(identifier: "zh-Hans_CN")
        #expect(!TimeWheels.usesHalfDays)
        #expect(TimeWheels.hourTitle(9) == "09")
        #expect(TimeWheels.text(21 * 60 + 5) == "21:05")
        DiaryDates.locale = Locale(identifier: "en_US")
        #expect(TimeWheels.usesHalfDays)
        #expect(TimeWheels.hourTitle(21).contains("9"))
        #expect(TimeWheels.hourTitle(21) != TimeWheels.hourTitle(9))
    }

    /// 一打开就停在现在的时间上：正中两道墨线，中间那行有字，时间不变。
    @Test func wheelsOpenAtTheCurrentTime() async throws {
        let box = Box(21 * 60 + 35)
        let host = try await Host(ZStack(alignment: .topLeading) {
            Color.paperCard
            TimeWheels(minutes: Binding { box.value } set: { box.value = $0 }).frame(width: 330)
        }.ignoresSafeArea())
        defer { host.close() }
        func scrolls(_ view: UIView) -> [UIScrollView] { (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap(scrolls) }
        let columns = scrolls(host.window)
        try #require(columns.count == 2)
        for (column, value, count) in [(columns[0], 21, 24), (columns[1], 35, 60)] {
            let row = column.contentOffset.y / 36
            #expect(abs(row - row.rounded()) < 0.05 && Int(row.rounded()) % count == value, "没有停在 \(value) 上：\(row)")
            // 循环：上下都还有好几圈，手滑不到头。
            #expect(row > CGFloat(count * 20) && column.contentSize.height / 36 - row > CGFloat(count * 20))
        }
        #expect(box.value == 21 * 60 + 35, "没动过就改了时间")
    }

    /// 23 之后是 0，59 之后是 0：滚过头，画出来的还是接着的数。
    @Test func wheelsWrapAround() async throws {
        let box = Box(23 * 60 + 59)
        let host = try await Host(ZStack(alignment: .topLeading) {
            Color.paperCard
            TimeWheels(minutes: Binding { box.value } set: { box.value = $0 }).frame(width: 200)
        }.ignoresSafeArea())
        defer { host.close() }
        func scrolls(_ view: UIView) -> [UIScrollView] { (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap(scrolls) }
        let columns = scrolls(host.window)
        try #require(columns.count == 2)
        for column in columns {
            let before = Int((column.contentOffset.y / 36).rounded()), count = column === columns[0] ? 24 : 60
            #expect(before % count == count - 1)
            column.setContentOffset(CGPoint(x: 0, y: CGFloat(before + 1) * 36), animated: false)
        }
        try await Task.sleep(for: .milliseconds(400))
        // 正中那行（00）和下面一行（01）都画着字。
        let shot = host.shot()
        for (x, y) in [(10, 74), (110, 74), (10, 110), (110, 110)] as [(CGFloat, CGFloat)] {
            #expect(shot.contrast(in: CGRect(x: x, y: y, width: 80, height: 32)) > 2, "(\(x), \(y)) 是空的")
        }
    }

    // MARK: 主题色的一版票

    /// 九枚票九种颜色；只有用着的那枚盖着邮戳。
    @Test func brandSheetCancelsOnlyTheSelectedStamp() async throws {
        #expect(BrandColor.allCases.count == 9)
        for chosen in [BrandColor.lake, .amber, .graphite] {
            let shot = try await Shot(BrandSheet(selection: .constant(chosen)).environment(\.colorScheme, .light), size: 260)
            let size = BrandSheet.stamp, pitch = CGSize(width: size.width + BrandSheet.gap, height: size.height + BrandSheet.gap)
            for (i, option) in BrandColor.allCases.enumerated() {
                let frame = CGRect(x: BrandSheet.margin + CGFloat(i % 3) * pitch.width, y: BrandSheet.margin + CGFloat(i / 3) * pitch.height,
                                   width: size.width, height: size.height)
                let hex = Int(option.rawValue.dropFirst(), radix: 16)!
                let face = shot.pixels(in: frame) { r, g, b in abs(r - hex >> 16) < 10 && abs(g - hex >> 8 & 0xFF) < 10 && abs(b - hex & 0xFF) < 10 }
                #expect(face.count > 4000, "\(option)：票面 \(face.count)")
                let ink = shot.pixels(in: frame) { r, g, b in abs(r - 0x14) < 8 && abs(g - 0x24) < 8 && abs(b - 0x3A) < 8 }
                #expect(option == chosen ? ink.count > 1500 : ink.count < 40, "选了 \(chosen)，\(option) 上的墨 \(ink.count)")
            }
        }
    }

    /// 以前自定的颜色落到最近的预设；不是颜色的落到湖蓝；预设不动。一周起始日、自定色这两个旧的键清掉。
    @Test func oldCustomColorsFallToTheNearestPreset() throws {
        #expect(BrandColor.nearest(to: "#30679A") == .lake)
        #expect(BrandColor.nearest(to: "#A84A60") == .rouge)
        #expect(BrandColor.nearest(to: "#555555") == .graphite)
        for broken in ["", "#", "#FFF", "湖蓝", "#GGGGGG"] { #expect(BrandColor.nearest(to: broken) == .lake) }
        for preset in BrandColor.allCases { #expect(BrandColor.nearest(to: preset.rawValue) == preset) }

        let name = "settings-\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("#A84A60", forKey: BrandColor.storageKey)
        defaults.set("#A84A60", forKey: "brandCustom")
        defaults.set(1, forKey: "weekStart")
        BrandColor.retireOldSettings(in: defaults)
        #expect(defaults.string(forKey: BrandColor.storageKey) == BrandColor.rouge.rawValue)
        #expect(defaults.object(forKey: "brandCustom") == nil && defaults.object(forKey: "weekStart") == nil)
        defaults.set(BrandColor.moss.rawValue, forKey: BrandColor.storageKey)
        BrandColor.retireOldSettings(in: defaults)
        #expect(defaults.string(forKey: BrandColor.storageKey) == BrandColor.moss.rawValue)
        // 从没换过颜色的不写。
        defaults.removeObject(forKey: BrandColor.storageKey)
        BrandColor.retireOldSettings(in: defaults)
        #expect(defaults.string(forKey: BrandColor.storageKey) == nil)
    }

    // MARK: 样张、时间牌、日戳

    /// 顶上的样张是活的：标签是一枚主题色的荷札，换印面时邮票里的太阳跟着换。
    @Test func sampleFollowsThemeAndSeal() async throws {
        func shot(_ face: SealFace) async throws -> Shot {
            try await Shot(SamplePostcard(width: 240, tag: true).environment(\.brand, Self.brand).environment(\.sealFace, face)
                .environment(\.colorScheme, .light), size: 260)
        }
        let original = try await shot(.original)
        let foot = CGRect(x: 8, y: 160, width: 110, height: 40)
        #expect(original.pixels(in: foot, where: isBrand).count > 150, "纸边上没有主题色的荷札")
        // 方印当不了太阳，画一轮红日：没有白字，红得更满。
        let square = try await shot(SealFace(text: "山", cut: .white, shape: .square))
        let stamp = CGRect(x: 195, y: 2, width: 44, height: 50)
        func red(_ shot: Shot) -> Int { shot.pixels(in: stamp) { r, g, b in r > 200 && g < 100 && b < 85 }.count }
        #expect(red(original) > 60)
        #expect(red(square) > red(original) + 10, "换了印面，邮票里的太阳没变：\(red(original)) → \(red(square))")
    }

    /// 时间牌、日戳：两种外观下都看得清；日戳读得出 App 名和版本。
    @Test(arguments: [UIUserInterfaceStyle.light, .dark]) func plateAndPostmarkStandOut(style: UIUserInterfaceStyle) async throws {
        let view = VStack(alignment: .leading, spacing: 0) {
            PickupPlate(time: "21:00").frame(width: 120, height: 40, alignment: .leading)
            VersionPostmark().frame(width: 100, height: 80)
        }
        let host = try await Host(ZStack(alignment: .topLeading) { Color.canvas; view }.ignoresSafeArea())
        defer { host.close() }
        host.window.overrideUserInterfaceStyle = style
        try await Task.sleep(for: .milliseconds(500))
        let shot = host.shot()
        #expect(shot.contrast(in: CGRect(x: 14, y: 10, width: 50, height: 20)) > 7)
        #expect(shot.contrast(in: CGRect(x: 18, y: 48, width: 64, height: 64)) > 4.5)
        #expect(VersionPostmark.version != "?" && VersionPostmark.build != "?")
    }
}

@MainActor private final class Box {
    var value: Int
    init(_ value: Int) { self.value = value }
}
