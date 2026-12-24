import Testing
import Foundation
import UIKit
@testable import PhotoDiary

/// 桌面长按图标的快捷操作：类型和链接互转、按状态列哪几项、点了以后交给 DeepLinkInbox。
@MainActor
struct HomeScreenShortcutTests {
    @Test func typeAndLinkRoundTrip() {
        for shortcut in HomeScreenShortcut.allCases {
            #expect(HomeScreenShortcut(type: shortcut.type) == shortcut)
            #expect(HomeScreenShortcut(link: shortcut.link) == shortcut)
        }
        #expect(HomeScreenShortcut.write.link == .writeLatest)
        #expect(HomeScreenShortcut.camera.link == .camera)
        #expect(HomeScreenShortcut.onThisDay.link == .onThisDay)
        #expect(HomeScreenShortcut.search.link == .search(""))
        #expect(HomeScreenShortcut(type: "photodiary.shortcut.settings") == nil)
        #expect(HomeScreenShortcut(type: "") == nil)
        // 带文字的搜索、某一篇不是快捷操作。
        #expect(HomeScreenShortcut(link: .search("京都")) == nil)
        #expect(HomeScreenShortcut(link: .today) == nil)
        #expect(Set(HomeScreenShortcut.allCases.map(\.type)).count == HomeScreenShortcut.allCases.count)
    }

    @Test func listsAllFourInOrder() {
        let items = HomeScreenShortcuts.items(hasCamera: true, yearsAgo: 3, language: .chinese)
        #expect(items.map(\.shortcut) == [.write, .camera, .onThisDay, .search])
        #expect(items.map(\.title) == ["写日记", "拍照", "那年今日", "搜索"])
    }

    @Test func dropsCameraWithoutCamera() {
        let items = HomeScreenShortcuts.items(hasCamera: false, yearsAgo: 3, language: .chinese)
        #expect(items.map(\.shortcut) == [.write, .onThisDay, .search])
    }

    @Test func dropsOnThisDayWithoutMemories() {
        #expect(HomeScreenShortcuts.items(hasCamera: true, yearsAgo: nil, language: .chinese).map(\.shortcut)
                == [.write, .camera, .search])
        #expect(HomeScreenShortcuts.items(hasCamera: false, yearsAgo: nil, language: .chinese).map(\.shortcut)
                == [.write, .search])
    }

    /// 标题用界面语言，不跟启动时的系统语言。
    @Test func titlesFollowInterfaceLanguage() {
        #expect(HomeScreenShortcuts.items(hasCamera: true, yearsAgo: 3, language: .english).map(\.title)
                == ["New Entry", "Camera", "On This Day", "Search"])
        #expect(HomeScreenShortcuts.items(hasCamera: true, yearsAgo: 3, language: .japanese).map(\.title)
                == ["日記を書く", "カメラ", "過去のこの日", "検索"])
    }

    /// 点了一项：链接放进收件箱，App 能读照片库时由 Router 打开。不认识的类型不收。
    @Test func performLeavesLinkInInbox() {
        let inbox = DeepLinkInbox.shared
        _ = inbox.take()
        for shortcut in HomeScreenShortcut.allCases {
            let item = UIApplicationShortcutItem(type: shortcut.type, localizedTitle: "x")
            #expect(HomeScreenShortcuts.perform(item))
            #expect(inbox.take() == shortcut.link)
        }
        #expect(!HomeScreenShortcuts.perform(UIApplicationShortcutItem(type: "com.example.other", localizedTitle: "x")))
        #expect(inbox.take() == nil)
    }

    /// 冷启动和从后台回来都走场景代理，同一个转法。
    @Test func sceneDelegateHandlesActionFromBackground() async {
        let inbox = DeepLinkInbox.shared
        _ = inbox.take()
        let delegate = SceneDelegate()
        let item = UIApplicationShortcutItem(type: HomeScreenShortcut.search.type, localizedTitle: "搜索")
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            // 单元测试的宿主没有连上窗口场景时只验证转法。
            #expect(HomeScreenShortcuts.perform(item))
            #expect(inbox.take() == .search(""))
            return
        }
        let handled = await withCheckedContinuation { continuation in
            delegate.windowScene(scene, performActionFor: item) { continuation.resume(returning: $0) }
        }
        #expect(handled)
        #expect(inbox.take() == .search(""))
    }

    /// 副标题：写日记说写哪张，那年今日说几年前，另外两项没有；跟界面语言，英文分单复数。
    @Test func subtitles() {
        func subtitles(_ yearsAgo: Int?, _ language: AppLanguage) -> [String?] {
            HomeScreenShortcuts.items(hasCamera: true, yearsAgo: yearsAgo, language: language).map(\.subtitle)
        }
        #expect(subtitles(3, .chinese) == ["最新一张照片", nil, "3 年前", nil])
        #expect(subtitles(nil, .chinese) == ["最新一张照片", nil, nil])
        #expect(subtitles(1, .english) == ["Latest Photo", nil, "1 year ago", nil])
        #expect(subtitles(3, .english) == ["Latest Photo", nil, "3 years ago", nil])
        #expect(subtitles(3, .japanese) == ["最新の写真", nil, "3年前", nil])
    }

    /// 四项的图标都是资源里的模板图：名字写错、没标成模板，桌面上是一块空白或一块黑，不会报错。
    @Test func iconsAreTemplateImages() {
        for shortcut in HomeScreenShortcut.allCases {
            let image = UIImage(named: shortcut.imageName, in: .main, with: nil)
            #expect(image?.renderingMode == .alwaysTemplate, "\(shortcut.imageName)")
            #expect(image?.size == CGSize(width: 35, height: 35), "\(shortcut.imageName)")
        }
    }
}

/// photodiary://camera：解析、来回一致，打开后到选图页并直接进相机。
@MainActor
struct CameraLinkTests {
    @Test func parsesAndRoundTrips() {
        #expect(DeepLink(url: URL(string: "photodiary://camera")!) == .camera)
        #expect(DeepLink(url: URL(string: "PhotoDiary://Camera")!) == .camera)
        #expect(DeepLink(url: URL(string: "photodiary://camera/front")!) == nil)
        #expect(DeepLink.camera.url.absoluteString == "photodiary://camera")
        #expect(DeepLink(url: DeepLink.camera.url) == .camera)
    }

    @Test func opensPickerStraightIntoCamera() {
        let router = Router()
        router.hasCamera = true
        router.open(.camera)
        #expect(router.showAddFromPhotos)
        #expect(router.addFromPhotosStart == .camera)
        #expect(router.editor == nil)
    }

    /// 没有相机：退成只打开选图页，不弹“当前设备不支持拍照”。
    @Test func opensPickerWithoutCamera() {
        let router = Router()
        router.hasCamera = false
        router.open(.camera)
        #expect(router.showAddFromPhotos)
        #expect(router.addFromPhotosStart == nil)
    }

    /// 开着设置：先收起，再弹选图页。
    @Test func closesOtherSheetsFirst() async {
        let router = Router()
        router.hasCamera = true
        router.showSettings = true
        router.open(.camera)
        #expect(!router.showSettings)
        #expect(!router.showAddFromPhotos)
        #expect(await eventually(timeout: .seconds(3)) { router.showAddFromPhotos && router.addFromPhotosStart == .camera })
    }

    /// 编辑器里有没保存的字：不顶掉，等编辑器关掉再打开。
    @Test func waitsForUnsavedEditor() async {
        let router = Router()
        router.hasCamera = true
        let editing = EditorRequest(assetID: "x", mode: .append)
        router.editor = editing
        router.editorIsDirty = true
        router.open(.camera)
        #expect(router.editor == editing)
        #expect(!router.showAddFromPhotos)
        router.editor = nil
        router.editorIsDirty = false
        #expect(await eventually(timeout: .seconds(3)) { router.showAddFromPhotos })
    }
}
