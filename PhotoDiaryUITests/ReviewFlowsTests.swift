import XCTest

/// 回顾页的长按菜单，一年回顾里按住、下拉关闭。
final class ReviewFlowsTests: DiaryUITestCase {
    /// 长按那年今日的照片：和别处长按一篇日记是同一份菜单。
    @MainActor func testLongPressingAMemoryOpensTheMenu() {
        openTab("回顾")
        let card = button(containing: "去年今天的咖啡")
        XCTAssertTrue(card.waitForExistence(timeout: 10), "回顾里没有那年今日的卡片")
        card.press(forDuration: 1.2)
        // 模拟器偶尔吞掉长按：菜单没出来就再按一次。
        if !app.buttons["拷贝文字"].waitForExistence(timeout: 3) { card.press(forDuration: 1.2) }
        XCTAssertTrue(app.buttons["拷贝文字"].waitForExistence(timeout: 5), "长按那年今日没有出菜单")
        for item in ["编辑", "分享", "在地图上看", "删除照片…"] {
            XCTAssertTrue(app.buttons[item].exists, "菜单里没有“\(item)”")
        }
        tap(app.buttons["编辑"], "菜单里的编辑")
        XCTAssertTrue(editorText.waitForExistence(timeout: 10), "菜单里的编辑没有打开编辑器")
        tap(app.buttons["取消"])
        XCTAssertTrue(editorText.waitForNonExistence(timeout: 10))
        XCTAssertTrue(card.waitForExistence(timeout: 5), "关掉编辑器没有回到回顾")
    }

    @MainActor private func openYear() -> (tile: XCUIElement, close: XCUIElement) {
        openTab("回顾")
        let tile = app.buttons["year-\(lastYear)"]
        for _ in 0..<6 where !tile.waitForExistence(timeout: 1) { app.swipeUp() }
        tap(tile, "\(lastYear) 年的一年回顾")
        let close = app.buttons["yearReviewClose"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "一年回顾没有打开")
        // 从票放大成全屏要一小会儿。
        Thread.sleep(forTimeInterval: 1)
        return (tile, close)
    }

    @MainActor private var cover: XCUIElement { app.descendants(matching: .any).matching(identifier: "yearReviewCover").firstMatch }

    /// 按住封面看一会儿，松手还在封面；轻点右边照样翻到下一张，点左边翻回来。
    @MainActor func testHoldingDoesNotTurnThePage() {
        let (tile, close) = openYear()
        XCTAssertTrue(cover.waitForExistence(timeout: 5) && cover.isHittable, "第一张不是封面")
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.85))
        right.press(forDuration: 1.5)
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(cover.isHittable, "按住再松手翻了页")
        right.tap()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertFalse(cover.exists && cover.isHittable, "轻点右边没有翻页")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.85)).tap()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(cover.isHittable, "轻点左边没有翻回来")
        tap(close, "关闭按钮")
        XCTAssertTrue(close.waitForNonExistence(timeout: 10), "一年回顾没有关掉")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
    }

    /// 往下拉一小段松手弹回来，拉过头松手关掉；横着滑只翻页。
    @MainActor func testPullingDownClosesTheYear() {
        let (tile, close) = openYear()
        func pull(_ distance: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            start.press(forDuration: 0.02, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        pull(70)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(close.exists && close.isHittable, "只拉了一小段就关了")
        XCTAssertTrue(cover.isHittable, "弹回来以后不在封面上")

        app.swipeLeft()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(close.isHittable, "横着滑把一年回顾关了")
        XCTAssertFalse(cover.exists && cover.isHittable, "拉过一次以后横着滑不翻页了")

        pull(240)
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "拉过头松手没有关掉")
        XCTAssertTrue(tile.waitForExistence(timeout: 5) && tile.isHittable, "关掉后没有回到回顾页")
        assertAlive()
    }
}
