import OSLog
import Photos
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 权限页的小票、底部视图切换的小图标、设置里的深浅色分段、条件出现的行、一周从哪天开始、“已拷贝”。
@Suite(.serialized)
@MainActor
struct SettingsViewsTests {
    private static let brand = Color(hex: "#2F6690")

    init() { AccessibilityTree.build() }

    private func isSun(_ r: Int, _ g: Int, _ b: Int) -> Bool { r > 190 && g < 110 && b < 90 }

    // MARK: 权限页

    private func permissionStore(_ library: FakeLibrary) async -> DiaryStore {
        library.setAuthorization(.notDetermined)
        let store = makeStore(library: library)
        await store.start()
        return store
    }

    private func permissionPage(_ store: DiaryStore, onGranted: @escaping () -> Void = {}) -> some View {
        PermissionView(onGranted: onGranted).environment(store).environment(\.brand, Self.brand)
            .environment(\.locale, AppLanguage.current.locale)
    }

    /// 浅色的票面上太阳已经升起来，深色是没有太阳的夜里。
    @Test func permissionTicketShowsSunByDayAndNoneByNight() async throws {
        let store = await permissionStore(FakeLibrary())
        for (style, night) in [(UIUserInterfaceStyle.light, false), (.dark, true)] {
            let host = try await Host(permissionPage(store), settle: .milliseconds(200))
            defer { host.close() }
            host.window.overrideUserInterfaceStyle = style
            try await Task.sleep(for: .milliseconds(900))
            let sun = host.shot().pixels(in: host.window.bounds, where: isSun)
            // 太阳直径 25 pt；登山的人的红外套、图标上的小日加起来也没有它大。
            #expect(night ? sun.count < 1500 : sun.count > 2500, "\(night ? "深色" : "浅色")：朱红 \(sun.count)")
        }
    }

    /// 授权通过：先把太阳升完（0.8 秒）再说走，只说一次。
    @Test func grantingAccessRaisesTheSunBeforeLeaving() async throws {
        let library = FakeLibrary()
        let store = await permissionStore(library)
        var granted: [ContinuousClock.Instant] = []
        let host = try await Host(permissionPage(store) { granted.append(.now) }, settle: .milliseconds(300))
        defer { host.close() }
        #expect(granted.isEmpty, "还没授权就走了")
        let start = ContinuousClock.now
        await store.requestAccess()
        #expect(store.canRead)
        #expect(await eventually(timeout: .seconds(5)) { !granted.isEmpty })
        if !UIAccessibility.isReduceMotionEnabled {
            #expect(try #require(granted.first) - start > .milliseconds(750), "太阳没升完就走了")
        }
        try await Task.sleep(for: .milliseconds(300))
        #expect(granted.count == 1)
    }

    // MARK: 分段里的图标

    /// 视图切换和深浅色用到的图标都在资源里；列表、照片在小尺寸用简化的一版。
    @Test func segmentGlyphsExist() {
        #expect(JournalMode.allCases.map(\.smallSymbol) == ["glyph.list.small", "glyph.calendar", "glyph.photos.small", "glyph.map"])
        for name in JournalMode.allCases.map(\.smallSymbol) + Appearance.allCases.map(\.symbol) {
            #expect(UIImage(named: name) != nil, "\(name)")
        }
    }

    /// 每一段的图标浅色、深色都真的画出来了，和底分得开；只留图标时也一样。
    @Test(arguments: [UIUserInterfaceStyle.light, .dark]) func segmentGlyphsStandOut(style: UIUserInterfaceStyle) async throws {
        let names = JournalMode.allCases.map(\.smallSymbol) + Appearance.allCases.map(\.symbol)
        let rows = VStack(alignment: .leading, spacing: 0) {
            ForEach(names, id: \.self) { name in
                SegmentLabel(title: "", glyph: name, titleFont: nil, selected: false)
                    .foregroundStyle(Color.inkSecondary)
                    .frame(width: 40, height: 40)
            }
        }
        let host = try await Host(ZStack(alignment: .topLeading) { Color.tile; rows }.ignoresSafeArea())
        defer { host.close() }
        host.window.overrideUserInterfaceStyle = style
        try await Task.sleep(for: .milliseconds(500))
        let shot = host.shot()
        for (i, name) in names.enumerated() {
            let contrast = shot.contrast(in: CGRect(x: 8, y: CGFloat(i) * 40 + 8, width: 24, height: 24))
            #expect(contrast > 4.5, "\(name)：\(contrast)")
        }
    }

    /// 换选中时名字占的宽度不变，旁边的不跟着挪。
    @Test func segmentKeepsItsWidthWhenSelected() {
        func width(_ selected: Bool) -> CGFloat {
            UIHostingController(rootView: SegmentLabel(title: "Calendar", glyph: "glyph.calendar", selected: selected))
                .sizeThatFits(in: CGSize(width: 500, height: 100)).width
        }
        #expect(abs(width(true) - width(false)) < 1.5)
        #expect(width(true) > 60)
    }

    /// 分段那一排（`FittedRow`）平时多高由各项自己定；`tall` 时外面给多高就占多高——标签栏的视图切换用它，
    /// 高度在收起、展开的动画里变，各项不用跟着重量。
    @Test func fittedRowFillsTheGivenHeightOnlyWhenTall() {
        func height(tall: Bool) -> CGFloat {
            UIHostingController(rootView: FittedRow(tall: tall) { Text(verbatim: "A"); Text(verbatim: "B") })
                .sizeThatFits(in: CGSize(width: 300, height: 60)).height
        }
        #expect(height(tall: true) == 60)
        #expect(height(tall: false) < 40)
    }

    /// 深浅色三段：选中的那张平涂淡淡的水色，另外两张是纸色。
    @Test func appearanceSegmentsMarkTheSelectedOne() async throws {
        let picked = UIColor(PaperInks(brand: Self.brand, dark: false, high: false).picked)
        var c = (CGFloat(0), CGFloat(0), CGFloat(0))
        picked.getRed(&c.0, green: &c.1, blue: &c.2, alpha: nil)
        for (index, option) in Appearance.allCases.enumerated() {
            let view = AppearanceSegments(selection: .constant(option)).environment(\.brand, Self.brand).frame(width: 330)
            let shot = try await Shot(view, size: 330)
            for i in 0..<3 {
                let cell = CGRect(x: 8 + CGFloat(i) * 110, y: 8, width: 94, height: 30)
                let washed = shot.pixels(in: cell) { r, g, b in abs(r - Int(c.0 * 255)) < 5 && abs(g - Int(c.1 * 255)) < 5 && abs(b - Int(c.2 * 255)) < 5 }.count
                #expect(i == index ? washed > 94 * 30 * 9 / 2 : washed == 0, "选了 \(option.rawValue)，第 \(i + 1) 张水色 \(washed)")
            }
        }
    }

    // MARK: 填写格

    /// 说明格式那一格填的是示例原文里的标签和日期行，三种语言都有，都真的在原文里。
    @Test func formatSpecimenComesFromTheSample() {
        defer { AppLanguage.apply(.chinese, persist: false) }
        for language in [AppLanguage.chinese, .japanese, .english] {
            AppLanguage.apply(language, persist: false)
            let sample = CaptionSample.current, specimen = sample.specimen
            #expect(specimen.hasPrefix("#") && specimen.hasSuffix("— 2026.10.31") && !specimen.contains("\n"), "\(language)：\(specimen)")
            #expect(sample.caption.contains(sample.tagLine) && sample.caption.contains("— 2026.10.31"))
            #expect(!sample.opening.isEmpty && sample.caption.hasPrefix(sample.opening), "\(language)：\(sample.opening)")
            // iPhone 17e（390 宽）上，去掉页边、格子的边和行尾的符号，标签和日期行一个字不少，前面还露得出几个字。
            let room = 390 - Metrics.page * 2 - SettingsMetrics.inset * 2 - 24
            let marks = (specimen as NSString).size(withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)]).width
            #expect(marks < room - 80, "\(language)：\(marks)，一行有 \(room)")
        }
    }

    /// 诊断日志的条数：上次数到过的一打开就写着，数完原地换成新的，中间不空。
    @Test func logCountStartsFromTheLastOne() async throws {
        let before = SettingsView.lastLogCount
        defer { SettingsView.lastLogCount = before }
        Log.app.notice("测试：数日志")
        SettingsView.lastLogCount = 98765
        let store = await startedStore(FakeLibrary())
        let host = try await Host(SettingsView().environment(store).environment(Router()).environment(Intelligence())
            .environment(\.locale, AppLanguage.current.locale), settle: .milliseconds(50))
        defer { host.close() }
        func row() -> String {
            EditorPageTests.Element.all(in: host.window).map { "\($0.label) \($0.object.accessibilityValue ?? "")" }.first { $0.contains("导出诊断日志") } ?? ""
        }
        #expect(row().contains("98765") || row().contains("98,765") || SettingsView.lastLogCount != 98765, "没有先写上次的条数：\(row())")
        for _ in 0..<150 where SettingsView.lastLogCount == 98765 {
            #expect(row().contains("条"), "数的时候那格空了")
            try await Task.sleep(for: .milliseconds(100))
        }
        let count = try #require(SettingsView.lastLogCount)
        #expect(count != 98765 && count > 0)
        try await Task.sleep(for: .milliseconds(200))
        #expect(row().contains("条") && !row().contains("98"), "没有换成新的条数：\(row())")
    }

    /// 日志数得出条数，记一条就多。
    @Test func logCountGrows() async throws {
        Log.app.notice("测试：数日志")
        let before = try await Log.count()
        #expect(before > 0)
        Log.app.notice("测试：数日志")
        // 系统把日志写进库里要一点时间，机器忙的时候不止 200 毫秒：等到多出来为止，最多 5 秒。
        var after = before
        for _ in 0..<25 where after <= before {
            try await Task.sleep(for: .milliseconds(200))
            after = try await Log.count()
        }
        #expect(after > before)
    }

    /// 设置整页：几格都填上了；印只在顶上样张的邮票里，下面一处朱红都没有。
    @Test(arguments: [false, true]) func settingsPageIsFilledAndHasOneSeal(dark: Bool) async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "晚霞", date: date(2026, 10, 1))
        library.seed("b", caption: "不算日记的说明", date: date(2026, 10, 2))
        let defaults = isolatedDefaults()
        defaults.set(["不算日记的说明"], forKey: CaptionFilter.defaultsKey)
        let store = await startedStore(library, defaults: defaults)
        #expect(store.hiddenCaptionCounts().values.reduce(0, +) == 1)
        let height: CGFloat = 1180
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: height)
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.rootViewController = UIHostingController(rootView: SettingsView().environment(store).environment(Router()).environment(Intelligence())
            .environment(\.locale, AppLanguage.current.locale))
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(1500))
        // 读系统的日志要一两秒，条数晚一点才填上。
        func filled() -> [String] { EditorPageTests.Element.all(in: window).map { "\($0.label) \($0.object.accessibilityValue ?? "")" } }
        for _ in 0..<80 where !filled().contains(where: { $0.contains("导出诊断日志") && $0.contains("条") }) { try await Task.sleep(for: .milliseconds(100)) }
        #expect(filled().contains { $0.contains("导出诊断日志") && $0.contains("条") }, "日志那格是空的：\(filled())")
        #expect(filled().contains { $0.contains("隐藏的说明") && $0.contains("1 张") }, "隐藏的说明那格是空的")
        let shot = Shot(window: window)
        let red = try #require(shot.bounds(in: window.bounds, where: isSun), "样张的邮票里没有太阳")
        #expect(red.height < 40, "朱红不止一处：\(red)")
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "build/ideas/slips")
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try image.pngData()?.write(to: folder.appending(path: "settings\(dark ? "-dark" : "-light").png"))
    }

    /// 说明格式页两边对照：上面排好的样子里标签是荷札，下面的原文里是“#旅行#”，各只有一处。
    @Test(arguments: [false, true]) func captionFormatPageShowsBothReadings(dark: Bool) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 1100)
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.rootViewController = UIHostingController(rootView: NavigationStack { CaptionFormatView() }
            .environment(\.brand, Self.brand).environment(\.locale, AppLanguage.current.locale))
        window.isHidden = false
        defer { window.isHidden = true }
        // 测试机右边有侧栏：窗口加宽，内容还是 390。
        let side = window.safeAreaInsets
        window.frame.size.width = 390 + side.left + side.right
        try await Task.sleep(for: .milliseconds(1200))
        let labels = EditorPageTests.Element.all(in: window).map(\.label)
        #expect(labels.filter { $0 == Spoken.tag("旅行") }.count == 1, "排好的样子里没有荷札：\(labels)")
        let raw = labels.filter { $0.contains("#") }
        #expect(raw.count == 1 && raw.first?.contains("#旅行#\n— 2026.10.31") == true, "“#旅行#”只该在原文里：\(raw)")
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "build/ideas/slips")
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        let area = CGRect(x: side.left, y: 0, width: 390, height: window.bounds.height)
        let image = UIGraphicsImageRenderer(bounds: area).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try image.pngData()?.write(to: folder.appending(path: "caption-format\(dark ? "-dark" : "-light").png"))
    }

    /// 开关、分段的样张写到 build/ideas/slips（工程目录在才写）。
    @Test func samples() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "build/ideas/slips")
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        for dark in [false, true] {
            func save(_ name: String, scale: CGFloat, _ view: some View) throws {
                let renderer = ImageRenderer(content: view.padding(16).background(Color.paperCard)
                    .environment(\.brand, Color.brand(hex: "#2F6690")).environment(\.locale, AppLanguage.current.locale)
                    .environment(\.colorScheme, dark ? .dark : .light).environment(\.displayScale, 3))
                renderer.scale = scale
                try UIImage(cgImage: #require(renderer.cgImage)).pngData()?.write(to: folder.appending(path: "\(name)\(dark ? "-dark" : "-light").png"))
            }
            try save("switch-closeup", scale: 12, HStack(spacing: 16) { SunSwitch(isOn: false); SunSwitch(isOn: true) })
            try save("switch-motion", scale: 6, HStack(spacing: 12) {
                ForEach([0, 0.2, 0.4, 0.6, 0.8, 1.03, 1], id: \.self) { t in
                    Canvas { context, _ in SwitchDrawing(progress: t, brand: Color.brand(hex: "#2F6690"), dark: dark, high: false).draw(in: context) }
                        .frame(width: SwitchDrawing.size.width, height: SwitchDrawing.size.height)
                }
            })
            try save("segments", scale: 3, VStack(spacing: 14) {
                ForEach(Appearance.allCases) { AppearanceSegments(selection: .constant($0)).frame(width: 222) }
                AppearanceSegments(selection: .constant(.light)).frame(width: 110)
            })
            try save("segments-closeup", scale: 12, AppearanceSegments(selection: .constant(.light)).frame(width: 222))
        }
    }

    // MARK: 条件出现的行

    /// 手表那一行只在“配了表、没装 App”时出现；没连着时手动同步发不出去。
    @Test func watchHintOnlyWhenTheWatchAppIsMissing() async {
        for status in [WatchBridge.Status.unsupported, .notPaired, .ready] { #expect(!WatchHintRow.shows(for: status)) }
        #expect(WatchHintRow.shows(for: .appNotInstalled))
        #expect(WatchHintRow.watchApp.scheme == "itms-watchs")
        #expect(await WatchBridge.shared.syncNow() == false)
    }

    /// “重建索引”平时不出现；增量读取出错后出现，重建一次就没了。
    @Test func rebuildShowsOnlyAfterTrouble() async {
        let library = FakeLibrary()
        library.seed("a", caption: "晚霞", date: date(2026, 10, 1))
        let store = makeStore(library: library)
        await store.start()
        #expect(await eventually { store.hasSynced })
        #expect(!store.indexDoubtful, "第一次读取不算出错")
        library.expireTokens()
        store.sync()
        #expect(await eventually { store.indexDoubtful }, "增量读取出错了，没有记下来")
        store.rebuildIndex()
        #expect(!store.indexDoubtful, "重建之后还留着")
        #expect(LaunchOptions.current.showsRebuildIndex == false)
    }

    /// 照片权限变了，已经有索引：全量读取，同时列出“重建索引”。
    @Test func rebuildShowsAfterAccessChanged() async {
        let library = FakeLibrary()
        library.setAuthorization(.limited)
        library.seed("a", caption: "晚霞", date: date(2026, 10, 1))
        let store = makeStore(library: library)
        await store.start()
        #expect(await eventually { store.hasSynced })
        #expect(!store.indexDoubtful)
        library.setAuthorization(.authorized)
        store.refreshAuthorization()
        #expect(await eventually { store.indexDoubtful })
    }

    // MARK: 一周从哪天开始

    /// 跟系统走：系统说从哪天开始，日历的星期行、月份前面空几格、本周都从那天算。
    @Test func weekFollowsTheSystem() async {
        #expect(Calendar.systemFirstWeekday == Calendar.autoupdatingCurrent.firstWeekday)
        let saved = Calendar.diaryFirstWeekday
        defer { Calendar.diaryFirstWeekday = saved }
        let store = makeStore(library: FakeLibrary())
        await store.start()
        // 2026 年 10 月 1 日是周四。
        for (first, blanks) in [(1, 4), (2, 3), (7, 5)] {
            Calendar.diaryFirstWeekday = first
            store.weekStartChanged()
            #expect(store.weekWriting.first.map { Calendar.diary.component(.weekday, from: $0.day.date) } == first)
            #expect(Calendar.diary.leadingBlanks(before: date(2026, 10, 1)) == blanks)
            #expect(DiaryDates.isWeekend(column: 0) == (first != 2))
        }
    }

    // MARK: 已拷贝、文字

    /// 亮 1.5 秒再灭；亮着的时候再来一次，从最后一次算起。
    @Test func flashLastsOneAndAHalfSeconds() async throws {
        let model = FlashModel()
        let host = try await Host(FlashProbe(model: model), settle: .milliseconds(200))
        defer { host.close() }
        #expect(!model.lit)
        model.trigger += 1
        #expect(await eventually { model.lit })
        try await Task.sleep(for: .seconds(1))
        model.trigger += 1
        try await Task.sleep(for: .seconds(1))
        #expect(model.lit, "再来一次后没有重新计时")
        #expect(await eventually(timeout: .seconds(3)) { !model.lit }, "一直亮着")
    }

    @Test func newStringsAreTranslated() throws {
        for language in ["en", "ja"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in ["拷贝", "已拷贝", "小时", "分钟", "清除", "邮票", "收寄", "信箱", "问询", "%lld 条"] {
                #expect(bundle.localizedString(forKey: key, value: "缺", table: nil) != "缺", "\(language)：\(key)")
            }
        }
    }
}

@Observable private final class FlashModel {
    var trigger = 0
    var lit = false
}

private struct FlashProbe: View {
    @Bindable var model: FlashModel
    var body: some View { Color.white.flash($model.lit, on: model.trigger) }
}
