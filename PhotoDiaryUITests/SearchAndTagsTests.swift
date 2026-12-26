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

    /// 定期券和挂历：两格都空着不能检索；先点的是开头，接着填结尾，填反了自己换过来，中间在范围里。
    /// 回到挂历范围还在；把结尾改成开头那天只剩一天；清掉结尾，只填一头也能检索。
    @MainActor func testDateRangeStartEndAndOneEnd() {
        openTab("搜索")
        // 矮的屏幕（iPhone Duo）上定期券在一屏以外，先滚到。
        let start = app.buttons["开始日期"]
        scrollTo(start)
        tap(start, "定期券上的开始日期")
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "今天，")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10), "挂历里没有今天")
        topmost("检索").tap()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(today.exists && app.buttons["完成"].exists, "两格都空着就检索了")

        let mossDate = Calendar.current.date(byAdding: .day, value: -12, to: .now)!
        let moss = dayCell(mossDate), between = dayCell(Calendar.current.date(byAdding: .day, value: 1, to: mossDate)!)
        today.tap()
        XCTAssertEqual(today.value as? String, "起点")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@ AND isSelected == true", "结束日期")).firstMatch.waitForExistence(timeout: 5), "填了开头没有接着填结尾")
        turn(to: mossDate, showing: moss)
        moss.tap()
        // 后点的更早：两头自己换过来。
        XCTAssertEqual(moss.value as? String, "起点")
        XCTAssertEqual(between.value as? String, "在范围内")
        tap(topmost("检索"), "挂历上的检索")
        XCTAssertTrue(button(containing: "寺里的苔藓").waitForExistence(timeout: 10), "范围里没有开头那天的日记")
        XCTAssertTrue(button(containing: "银杏开始黄了").exists, "范围里没有结尾那天的日记")
        XCTAssertFalse(button(containing: "去年今天的咖啡").exists, "混进了范围外的日记")

        // 点日期条件回到挂历：范围还在。把结尾也填成开头那天，只剩这一天。
        tap(dateChip, "日期条件")
        XCTAssertTrue(app.buttons["完成"].waitForExistence(timeout: 10), "没有回到挂历")
        turn(to: mossDate, showing: moss)
        XCTAssertEqual(moss.value as? String, "起点")
        tap(topmost("结束日期"), "挂历上的结束日期")
        turn(to: mossDate, showing: moss)
        moss.tap()
        XCTAssertNotEqual(between.value as? String, "在范围内", "结尾改到开头那天，中间还在范围里")
        tap(topmost("检索"), "挂历上的检索")
        XCTAssertTrue(button(containing: "银杏开始黄了").waitForNonExistence(timeout: 10), "改成一天后还有别的日子")
        XCTAssertTrue(button(containing: "寺里的苔藓").exists)

        // 清掉结尾：只填开头，从那天起的都在。
        tap(dateChip, "日期条件")
        XCTAssertTrue(app.buttons["完成"].waitForExistence(timeout: 10), "没有回到挂历")
        tap(topmost("结束日期"), "挂历上的结束日期")
        tap(app.buttons["清除"], "结束日期那一格角上的清除")
        XCTAssertEqual(topmost("结束日期").value as? String ?? "", "", "清除以后结尾那一格还填着")
        tap(topmost("检索"), "挂历上的检索")
        XCTAssertTrue(button(containing: "银杏开始黄了").waitForExistence(timeout: 10), "只填开头，后面的日子没有出来")
        XCTAssertTrue(button(containing: "寺里的苔藓").exists)
        XCTAssertFalse(button(containing: "去年今天的咖啡").exists, "只填开头，混进了更早的日记")
        leaveSearch()
    }

    /// 选日期按“完成”：浏览页上从定期券进来的，只是写在票上先放着，别的条件照常筛；
    /// 已经在看结果了，从筛选条上那枚空白的签进去，按“完成”就筛（这时没有票可以先放着）。
    @MainActor func testDoneOnlyFiltersWhenAlreadyViewingResults() {
        openTab("搜索")
        let start = app.buttons["开始日期"]
        scrollTo(start)
        tap(start, "定期券上的开始日期")
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "今天，")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10), "挂历里没有今天")
        today.tap()
        XCTAssertEqual(today.value as? String, "起点")
        tap(app.buttons["完成"], "挂历的完成")
        // 还在浏览页：没有变成筛选，开头写在票上了。
        let month = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "最近 30 天")).firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 5), "按了完成就离开了浏览页")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "去掉")).firstMatch.exists, "按了完成就筛了")
        XCTAssertNotEqual(app.buttons["开始日期"].value as? String ?? "", "", "开头没有写在票上")

        // 按标签筛：票上放着的那一天不算数，12 天前的那篇还在。
        let field = app.textFields.firstMatch
        for _ in 0..<4 where !field.isHittable { app.swipeDown() }
        focus(field)
        field.typeText("#旅行\n")
        let moss = button(containing: "寺里的苔藓")
        XCTAssertTrue(moss.waitForExistence(timeout: 5), "票上先放着的日子被拿去筛了")

        // 从筛选条上那枚空白的签进挂历，开头还是刚才填的今天；按完成就筛，12 天前的那篇不在了。
        tap(app.buttons["选择日期"], "筛选条上那枚空白的签")
        XCTAssertTrue(today.waitForExistence(timeout: 10), "没有打开挂历")
        XCTAssertEqual(today.value as? String, "起点", "刚才填的开头不在了")
        tap(app.buttons["完成"], "挂历的完成")
        XCTAssertTrue(moss.waitForNonExistence(timeout: 10), "看着结果时按完成，日子没有生效")
        XCTAssertTrue(dateChip.waitForExistence(timeout: 5), "筛选条上没有日期条件")
        leaveSearch()
    }

    /// 标签页：点封面放大进标签详情，返回还在标签页；选一个时底部是“改名”，选两个是“合并”。
    @MainActor func testTagCoverOpensAndSelectionToolbar() {
        openTags()
        let travel = button(containing: "标签“旅行”"), kyoto = button(containing: "标签“京都”")
        tap(travel, "旅行的封面")
        XCTAssertTrue(app.staticTexts["旅行"].waitForExistence(timeout: 10), "没有进入标签详情")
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
    /// 搜索结果上面那枚日期条件（旁边“去掉…”的不算）。
    @MainActor private var dateChip: XCUIElement {
        app.buttons.matching(NSPredicate(format: "(label CONTAINS '日至' OR label ENDSWITH '起' OR label MATCHES %@) AND NOT label BEGINSWITH '去掉'", "(\\d+年)?\\d+月\\d+日")).firstMatch
    }

    /// 挂历一次只挂一个月：要点的那天不在这一页，就点那个月的名字翻过去。
    @MainActor private func turn(to date: Date, showing cell: XCUIElement) {
        guard !cell.waitForExistence(timeout: 2) else { return }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.setLocalizedDateFormatFromTemplate("yMMMM")
        tap(app.buttons[f.string(from: date)].firstMatch, "挂历上的\(f.string(from: date))")
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "翻到那个月也没有这一天")
    }

    @MainActor private func dayCell(_ date: Date) -> XCUIElement {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.setLocalizedDateFormatFromTemplate("yMMMMd")
        return app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", f.string(from: date))).firstMatch
    }
}
