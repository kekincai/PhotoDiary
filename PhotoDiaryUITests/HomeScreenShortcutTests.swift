import XCTest

/// 桌面长按图标的快捷操作（写日记、拍照、那年今日、搜索）。

/// 真的从桌面长按图标、点“搜索”：App 已在后台，系统走 windowScene(_:performActionFor:)。
final class HomeScreenShortcutTests: DiaryUITestCase {
    @MainActor func testSearchShortcutFromHomeScreen() {
        // 回到桌面：App 退到后台时按界面语言重设快捷操作。
        goHome()
        XCTAssertTrue(leftForeground(timeout: 10), "回到桌面后 App 还在前台")

        // Tools/test.sh 每次抹掉模拟器重装，图标一定在桌面上（第一页满了就在后面几页）。
        guard let icon = homeScreenIcon() else {
            app.activate()
            XCTFail("桌面上找不到照片日记的图标")
            return
        }
        icon.press(forDuration: 1.5)
        let search = springboard.buttons.matching(NSPredicate(format: "label == %@", "搜索")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "长按图标后快捷操作里没有“搜索”")
        // “那年今日”列不列看照片库里有没有往年今天的日记，由单元测试覆盖，这里不断言。
        // “写日记”有副标题，桌面可能把两行合成一个名字。
        XCTAssertTrue(springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "写日记")).firstMatch.exists, "快捷操作里没有“写日记”")
        search.tap()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "点了快捷操作后 App 没有回到前台")
        XCTAssertTrue(searchDockTab.waitForExistence(timeout: 15), "点“搜索”后没有进到搜索页")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "搜索页没有搜索框")
        assertAlive()
    }

    /// 回到桌面。测试机是 iPhone Duo 模拟器：press(.home) 和 springboard.activate() 在它上面都没有反应（App 一直在前台），
    /// 只能像用户一样从屏幕底边往上划。XCUITest 合成的上划在这台模拟器上停在多任务界面，再点卡片外的空白回到桌面。
    @MainActor private func goHome() {
        XCUIDevice.shared.press(.home)
        if leftForeground(timeout: 3) { return }
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.999))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        bottom.press(forDuration: 0.01, thenDragTo: middle, withVelocity: XCUIGestureVelocity(4000), thenHoldForDuration: 0)
        if leftForeground(timeout: 3) { return }
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.94)).tap()
    }

    /// App 不在前台了（退到后台或已挂起）。
    @MainActor private func leftForeground(timeout: TimeInterval) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            if app.state == .runningBackground || app.state == .runningBackgroundSuspended { return true }
            Thread.sleep(forTimeInterval: 0.3)
        } while Date.now < deadline
        return false
    }

    /// 桌面上照片日记的图标。图标名跟模拟器的系统语言走；不在第一页就往后翻几页。
    @MainActor private func homeScreenIcon() -> XCUIElement? {
        let names = ["照片日记", "Photo Diary", "フォト日記", "PhotoDiary"]
        let icon = springboard.icons.matching(NSPredicate(format: "label IN %@", names)).firstMatch
        if icon.waitForExistence(timeout: 5), icon.isHittable { return icon }
        for _ in 0..<4 {
            springboard.swipeLeft()
            if icon.waitForExistence(timeout: 2), icon.isHittable { return icon }
        }
        return nil
    }
}

/// 冷启动时点了快捷操作：系统把它放在场景的连接选项里（scene(_:willConnectTo:options:)），不再调 performActionFor。
/// XCUITest 没法让 SpringBoard 带着快捷操作冷启动 App，用 -homeScreenShortcut 启动，
/// SceneDelegate 在同一个 willConnectTo 里把它当作 connectionOptions.shortcutItem 处理。
final class HomeScreenShortcutLaunchTests: DiaryUITestCase {
    override var extraLaunchArguments: [String] { ["-homeScreenShortcut", "search"] }
    override var expectsJournalOnLaunch: Bool { false }

    @MainActor func testSearchShortcutOnColdLaunch() {
        XCTAssertTrue(searchDockTab.waitForExistence(timeout: 20), "带着“搜索”快捷操作启动后没有进到搜索页")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "搜索页没有搜索框")
        assertAlive()
    }
}
