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

    /// 深浅色三段：选中的那段是主题色浅底、主题色字，另外两段不是。
    @Test func appearanceSegmentsMarkTheSelectedOne() async throws {
        for (index, option) in Appearance.allCases.enumerated() {
            let view = AppearanceSegments(selection: .constant(option)).environment(\.brand, Self.brand).frame(width: 330)
            let shot = try await Shot(view, size: 330)
            for i in 0..<3 {
                let cell = CGRect(x: 4 + CGFloat(i) * 108, y: 4, width: 106, height: 36)
                let tinted = shot.pixels(in: cell) { r, g, b in abs(r - 0x2F) < 12 && abs(g - 0x66) < 12 && abs(b - 0x90) < 12 }.count
                #expect(i == index ? tinted > 150 : tinted < 20, "选了 \(option.rawValue)，第 \(i + 1) 段主题色 \(tinted)")
            }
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
        #expect(PhotoDiaryApp.showsRebuildForUITests == false)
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
            for key in ["拷贝", "已拷贝", "小时", "分钟", "清除", "邮票", "收寄", "信箱", "问询", "刻法", "印形"] {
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
