import XCTest

/// 长按菜单的拷贝、在地图上看、删除照片；日历里点还没写过的日子。
final class JournalActionsTests: DiaryUITestCase {
    /// 长按一张卡片。模拟器偶尔吞掉长按：菜单没出来就再按一次。
    @MainActor private func openMenu(on text: String, file: StaticString = #filePath, line: UInt = #line) {
        let card = button(containing: text)
        for _ in 0..<10 where !(card.exists && card.isHittable) { app.swipeUp() }
        XCTAssertTrue(card.exists, "列表里没有“\(text)”", file: file, line: line)
        card.press(forDuration: 1.2)
        if !app.buttons["拷贝文字"].waitForExistence(timeout: 3) { card.press(forDuration: 1.2) }
        XCTAssertTrue(app.buttons["拷贝文字"].waitForExistence(timeout: 5), "长按没有出菜单", file: file, line: line)
    }

    @MainActor func testContextMenuCopiesTextAndShowsOnMap() {
        goToJournalRoot()
        openMenu(on: "寺里的苔藓")
        tap(app.buttons["拷贝文字"])
        XCTAssertTrue(app.buttons["拷贝文字"].waitForNonExistence(timeout: 5), "点了拷贝菜单还在")
        assertAlive()

        openMenu(on: "寺里的苔藓")
        tap(app.buttons["在地图上看"])
        assertJournalMode("地图")
        // 居中到这一篇：京都只有它，点它直接进详情，不用先放大。
        let pin = button(containing: "寺里的苔藓")
        tap(pin, timeout: 15, "地图上的这一篇")
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "点地图上的票没有进入详情")
        switchJournal(to: "列表")
    }

    /// 长按菜单里删除照片：和详情页同一个确认，取消不动它，确认后从列表里消失。
    @MainActor func testContextMenuDeletesPhoto() {
        let mark = marker("长按删")
        startNewDiaryOnBlankPhoto()
        type(mark)
        saveEditor()
        goToJournalRoot()

        openMenu(on: mark)
        tap(app.buttons["删除照片…"], "长按菜单里的删除照片")
        XCTAssertTrue(app.buttons["删除照片和日记"].waitForExistence(timeout: 10), "没有出现确认")
        let cancel = app.buttons["取消"]
        // 从行上长出来的确认框是气泡，系统不一定给“取消”：没有就点外面。
        if cancel.exists { cancel.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
        XCTAssertTrue(app.buttons["删除照片和日记"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(button(containing: mark).exists, "取消后日记没了")

        openMenu(on: mark)
        tap(app.buttons["删除照片…"])
        tap(app.buttons["删除照片和日记"], "删除的确认")
        confirmPhotoDeletion()
        assertAlive()
        XCTAssertTrue(button(containing: mark).waitForNonExistence(timeout: 10), "删除后日记还在列表里")
    }

    /// 日历里点过去的空日子：那天有没写的照片就打开从照片添加，停在那天；没有照片的没有反应。
    @MainActor func testCalendarEmptyDayOpensThatDaysPhotos() {
        switchJournal(to: "日历")
        // 种子照片：5 天前一张空白，3 天前什么都没有。
        let calendar = Calendar.current
        tapDay(calendar.date(byAdding: .day, value: -3, to: .now)!)
        XCTAssertFalse(app.navigationBars["从照片添加"].waitForExistence(timeout: 3), "没有照片的日子也打开了从照片添加")

        tapDay(calendar.date(byAdding: .day, value: -5, to: .now)!)
        XCTAssertTrue(app.navigationBars["从照片添加"].waitForExistence(timeout: 10), "有照片的空日子点了没有反应")
        XCTAssertTrue(app.buttons["收起"].waitForExistence(timeout: 5), "没有直接给照片墙")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "还没写日记的照片")).firstMatch.waitForExistence(timeout: 10))
        tap(app.buttons["关闭"])
        switchJournal(to: "列表")
    }

    /// 列表在顶上再往下拉：拉一小段松手什么都不发生，拉过头松手打开从照片添加。
    @MainActor func testPullingDownTheListWritesToday() {
        goToJournalRoot()
        switchJournal(to: "列表")
        let sheet = app.navigationBars["从照片添加"]
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 60)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertFalse(sheet.waitForExistence(timeout: 3), "只拉了一小段就打开了")
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 380)), withVelocity: .default, thenHoldForDuration: 0.2)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "拉过头松手没有打开从照片添加")
        tap(app.buttons["关闭"])

        // 从中间一路甩回顶上：只是滚动。
        app.swipeUp()
        app.swipeUp()
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        XCTAssertFalse(sheet.waitForExistence(timeout: 3), "滚回顶上时误开了从照片添加")
    }

    @MainActor private func tapDay(_ date: Date) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.setLocalizedDateFormatFromTemplate("yMMMd")
        let cell = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", f.string(from: date))).firstMatch
        scrollTo(cell)
        cell.tap()
    }
}

/// 今天还没写时，回顾那幅画上的那行字、日历里今天的圆点了就能写。种子照片里今天已经有一篇：先清掉，点完再照原样写回去。
/// 前面的测试（WritingTests）今天给另外两篇种子日记追加过感想，也算今天写了：一起去掉。
/// 类名让它排在最后跑：万一中途失败，不连累别的测试。
final class WrittenTodayTests: DiaryUITestCase {
    @MainActor func testUnwrittenTodayOpensAddFromPhotos() {
        openTab("回顾")
        let scene = app.descendants(matching: .any).matching(identifier: "review.scene").firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 10), "回顾页顶上没有那幅画")
        // 今天写了：那行字只是字，点画只是看它动一下。
        XCTAssertFalse(app.buttons["review.write"].exists, "今天写了，画上还有去写的按钮")
        scene.tap()
        XCTAssertFalse(app.navigationBars["从照片添加"].waitForExistence(timeout: 2), "点画打开了从照片添加")

        for old in ["寺里的苔藓", "去年今天的咖啡"] { removeTodaysThoughts(from: old) }
        clearDiary(containing: "银杏开始黄了")
        openTab("回顾")
        let write = app.buttons["review.write"]
        if !write.waitForExistence(timeout: 10) {
            let caption = scene.label
            goToJournalRoot()
            let diaries = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "(?s)\\d+年\\d+月\\d+日.*")).allElementsBoundByIndex.map(\.label)
            XCTFail("今天的日记清掉了，画上还是“\(caption)”：别的测试今天写的没清干净？列表上有：\(diaries.joined(separator: "；"))")
        }
        write.tap()
        XCTAssertTrue(app.navigationBars["从照片添加"].waitForExistence(timeout: 10), "点那行字没有打开从照片添加")
        tap(app.buttons["关闭"])
        XCTAssertTrue(app.navigationBars["从照片添加"].waitForNonExistence(timeout: 10))

        switchJournal(to: "日历")
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "今天，")).firstMatch
        tap(today, "日历里今天的圆")
        XCTAssertTrue(app.navigationBars["从照片添加"].waitForExistence(timeout: 10), "点今天没有打开从照片添加")
        // 最近的一张就是今天那张：写回去。
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "还没写日记的照片")).firstMatch, timeout: 15, "今天的照片")
        type("银杏开始黄了，沿着神宫外苑走了一圈。 #散步#")
        saveEditor()
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "保存后没有打开这一篇")
        // 日历今天的格子换成了照片。
        switchJournal(to: "日历")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "今天，", "银杏开始黄了")).firstMatch.waitForExistence(timeout: 10))
        switchJournal(to: "列表")
    }
}
