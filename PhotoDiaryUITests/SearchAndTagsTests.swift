import XCTest

/// 搜索的筛选条件（输入标签回车、下拉清除）、选日期的起止、标签页点封面和选择模式。
final class SearchAndTagsTests: DiaryUITestCase {
    /// 输入“#旅行”回车变成标签筛选，点 ✕ 去掉后回到浏览。
    @MainActor func testTypingTagThenReturnFilters() {
        openTab("搜索")
        let field = app.textFields.firstMatch
        focus(field)
        field.typeText("#旅行\n")
        let remove = app.buttons["去掉“标签“旅行””"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "回车后没有变成标签筛选")
        XCTAssertTrue(button(containing: "寺里的苔藓").waitForExistence(timeout: 5), "按标签搜不到")
        XCTAssertFalse(button(containing: "银杏开始黄了").exists, "混进了没有这个标签的日记")
        remove.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5), "点 ✕ 没有去掉条件")
        XCTAssertTrue(button(containing: "最近 30 天").waitForExistence(timeout: 5), "去掉最后一个条件后没有回到浏览")
        leaveSearch()
    }

    /// 有条件时下拉：拉一小段松手，条件还在；拉过了松手，全部清掉。
    @MainActor func testPullDownClearsFilters() {
        openTab("搜索")
        let month = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "最近 30 天")).firstMatch
        tap(month, "时间卡片：最近 30 天")
        let remove = app.buttons["去掉“最近 30 天”"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "没有变成筛选")

        // 从结果下面的空白处往下拉，不碰到日记。
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.3))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 90)), withVelocity: .slow, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(remove.exists, "只拉了一小段就清掉了")

        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 400)), withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5), "拉过了松手没有清掉条件")
        XCTAssertTrue(month.waitForExistence(timeout: 5), "清掉后没有回到浏览")
        leaveSearch()
    }

    /// 选两天：先点的是起点，后点的是终点，中间在范围里；再点一下重新开始。
    @MainActor func testDateRangeStartEndAndRestart() {
        openTab("搜索")
        // 矮的屏幕（iPhone Duo）上这张卡片在一屏以外，格子是懒加载的，先滚到。
        let pick = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "选择日期")).firstMatch
        scrollTo(pick)
        tap(pick, "时间卡片：选择日期")
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "今天，")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10), "日历里没有今天")
        XCTAssertFalse(app.buttons["完成"].isEnabled, "还没选日期就能完成")

        let mossDate = Calendar.current.date(byAdding: .day, value: -12, to: .now)!
        let moss = dayCell(mossDate)
        today.tap()
        XCTAssertEqual(today.value as? String, "起点")
        scrollTo(moss)
        moss.tap()
        // 后点的更早：自动换成起点。
        XCTAssertEqual(moss.value as? String, "起点")
        let between = dayCell(Calendar.current.date(byAdding: .day, value: 1, to: mossDate)!)
        XCTAssertEqual(between.value as? String, "在范围内")
        tap(app.buttons["完成"], "选日期的完成")
        XCTAssertTrue(button(containing: "寺里的苔藓").waitForExistence(timeout: 10), "范围里没有起点那天的日记")
        XCTAssertTrue(button(containing: "银杏开始黄了").exists, "范围里没有终点那天的日记")
        XCTAssertFalse(button(containing: "去年今天的咖啡").exists, "混进了范围外的日记")

        // 点日期条件回到日历：范围还在；再点一天重新开始，只剩这一天。
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS '日至' AND NOT label BEGINSWITH '去掉'")).firstMatch, "日期条件")
        XCTAssertTrue(moss.waitForExistence(timeout: 10), "没有回到日历")
        XCTAssertEqual(moss.value as? String, "起点")
        moss.tap()
        XCTAssertNotEqual(between.value as? String, "在范围内", "第三下没有重新开始")
        tap(app.buttons["完成"], "选日期的完成")
        XCTAssertTrue(button(containing: "银杏开始黄了").waitForNonExistence(timeout: 10), "改成一天后还有别的日子")
        XCTAssertTrue(button(containing: "寺里的苔藓").exists)
        leaveSearch()
    }

    /// 标签页：点封面放大进标签详情，返回还在标签页；选一个时底部是“改名”，选两个是“合并”。
    @MainActor func testTagCoverOpensAndSelectionToolbar() {
        tap(button(containing: "更多选项"))
        tap(app.buttons["标签"])
        let travel = button(containing: "标签“旅行”"), kyoto = button(containing: "标签“京都”")
        tap(travel, "旅行的封面")
        XCTAssertTrue(app.navigationBars.staticTexts["旅行"].waitForExistence(timeout: 10), "没有进入标签详情")
        XCTAssertTrue(button(containing: "寺里的苔藓").waitForExistence(timeout: 5), "标签详情里没有日记")
        tap(app.buttons["BackButton"], "返回")
        XCTAssertTrue(app.buttons["选择"].waitForExistence(timeout: 10), "返回后不是标签页")

        tap(app.buttons["选择"])
        let rename = app.buttons["改名"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5), "选择模式底部没有“改名”")
        XCTAssertFalse(rename.isEnabled, "一个都没选就能改名")
        tap(travel)
        XCTAssertTrue(travel.isSelected)
        XCTAssertTrue(rename.isEnabled)
        tap(kyoto)
        tap(app.buttons["合并 2 个标签"], "合并按钮")
        XCTAssertTrue(note.textFields.firstMatch.waitForExistence(timeout: 5), "没有弹出合并的输入框")
        tap(note.buttons["取消"], "便笺上的取消")
        XCTAssertTrue(note.waitForNonExistence(timeout: 5), "取消后便笺没有收起")

        // 名字清空再确定：说清为什么不行，标签没动。
        tap(app.buttons["合并 2 个标签"])
        tap(note.buttons["清除"], "输入框的清除键")
        tap(note.buttons["确定"])
        XCTAssertTrue(app.staticTexts["没有完成"].waitForExistence(timeout: 5), "空的名字没有提示")
        tap(note.buttons["好"])
        XCTAssertTrue(note.waitForNonExistence(timeout: 5), "点“好”便笺没有收起")
        XCTAssertTrue(travel.exists && kyoto.exists, "没改成却动了标签")
        tap(app.buttons["完成"], "退出选择")
        XCTAssertTrue(app.buttons["选择"].waitForExistence(timeout: 5), "没有退出选择")
    }

    /// 日历里某一天的格子。写过的那天后面带篇数。
    @MainActor private func dayCell(_ date: Date) -> XCUIElement {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.setLocalizedDateFormatFromTemplate("yMMMMd")
        return app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", f.string(from: date))).firstMatch
    }
}
