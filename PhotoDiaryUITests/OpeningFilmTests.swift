import XCTest

/// 开场全片（`-playOpening` 强制放）：点一下就走，不点自己走；同一个大版本的下一次启动不放。
final class OpeningFilmTests: XCTestCase {
    private let language = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = language + extra
        app.launch()
        return app
    }

    @MainActor private func film(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["opening-film"].firstMatch
    }

    /// 日记页，或者照片权限被别的测试重置过时的权限页。
    @MainActor private func destination(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label IN %@", ["日记", "允许访问照片", "前往“设置”允许访问照片"])).firstMatch
    }

    @MainActor func testTapSkipsTheFilm() {
        // 最后一帧多停一会儿：机器慢的时候也赶得上点。
        let app = launch(["-playOpening", "-holdSplash"])
        XCTAssertTrue(film(in: app).waitForExistence(timeout: 5), "开场片子没有出现")
        XCTAssertEqual(film(in: app).label, "开场动画")
        XCTAssertFalse(destination(in: app).exists, "片子还在放，底下的界面就能读到了")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
        XCTAssertTrue(film(in: app).waitForNonExistence(timeout: 3), "点了一下片子没有走")
        XCTAssertTrue(destination(in: app).waitForExistence(timeout: 3), "点了一下没有进主界面")
    }

    @MainActor func testFilmLeavesByItself() {
        let app = launch(["-playOpening"])
        XCTAssertTrue(destination(in: app).waitForExistence(timeout: 6), "片子放完没有自己离开")
        XCTAssertTrue(film(in: app).waitForNonExistence(timeout: 2), "主界面出来了片子还盖着")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// 没放完就退到后台：回来直接进主界面。
    @MainActor func testComingBackFromBackgroundEndsTheFilm() {
        let app = launch(["-playOpening", "-holdSplash"])
        XCTAssertTrue(film(in: app).waitForExistence(timeout: 5), "开场片子没有出现")
        // 打开别的 App 把它挤到后台：测试机上 press(.home) 没有反应（见 HomeScreenShortcutTests.goHome）。
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        XCTAssertNotEqual(app.state, .runningForeground, "没有退到后台")
        app.activate()
        XCTAssertTrue(film(in: app).waitForNonExistence(timeout: 3), "从后台回来片子还在")
        XCTAssertTrue(destination(in: app).waitForExistence(timeout: 3), "从后台回来没有进主界面")
        settings.terminate()
    }

    /// 真实启动：大版本变了放（上次的记录用启动参数给），放过就记下，再启动是原来的开屏。
    @MainActor func testPlaysOnlyWhenTheMajorVersionChanged() {
        // 片子只有三秒多，机器慢的时候可能等到能查界面时已经放完了：再来一次。
        var app = launch(["-openingMajorVersion", "0"])
        for _ in 0..<2 where !film(in: app).exists {
            app.terminate()
            app = launch(["-openingMajorVersion", "0"])
        }
        XCTAssertTrue(film(in: app).waitForExistence(timeout: 2), "大版本变了没有放片子")
        app.terminate()

        app = launch([])
        let deadline = Date.now.addingTimeInterval(12)
        while Date.now < deadline, !destination(in: app).exists {
            XCTAssertFalse(film(in: app).exists, "同一个大版本又放了一次片子")
        }
        XCTAssertTrue(destination(in: app).exists, "原来的开屏没有离开")
    }
}
