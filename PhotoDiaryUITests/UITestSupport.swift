import XCTest

/// 界面测试的公共部分：用中文界面启动、处理系统弹窗、确认 App 没有闪退。
///
/// 照片来自 `Tools/TestPhotos/seed.sh`，日期按跑测试的这天算：三张带日记（今天的 #散步#、12 天前的 #旅行# #京都#、
/// 一年前今天的 #咖啡#），三张空白（昨天两张、5 天前一张）。`Tools/test.sh` 每次都抹掉模拟器重新导入。
/// 测试会改照片说明，所以每次写进去的字都带一个随机记号，断言只认这个记号。
class DiaryUITestCase: XCTestCase {
    nonisolated(unsafe) var app: XCUIApplication!
    @MainActor var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    override func setUpWithError() throws {
        continueAfterFailure = false
        // XCTest 在主线程上调 setUp / tearDown。
        nonisolated(unsafe) let test = self
        MainActor.assumeIsolated { test.launchApp() }
    }

    override func tearDownWithError() throws {
        nonisolated(unsafe) let test = self
        let failed = (testRun?.failureCount ?? 0) > 0
        MainActor.assumeIsolated {
            test.assertStillRunning()
            // 只在失败后查：每次都去问 SpringBoard 很慢，机器忙的时候会超时。
            if failed { test.dismissLeftoverSystemAlert() }
        }
    }

    /// 子类加自己的启动参数（例如 -fakeIntelligence、-openURL photodiary://…）。
    var extraLaunchArguments: [String] { [] }
    /// 启动后要不要等日记页出现。带链接启动时可能直接盖上编辑器，由测试自己断言。
    var expectsJournalOnLaunch: Bool { true }

    @MainActor private func launchApp(extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments += ["-uiTesting", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"] + extraLaunchArguments + extra
        app.launch()
        allowPhotoAccessIfAsked()
        guard expectsJournalOnLaunch else {
            if permissionButton.exists { grantPhotoAccessFromPermissionPage() }
            return
        }
        // 照片权限被别的测试重置过（FirstInstallTests）时停在权限页：在这里补授权，不连累后面的测试。
        let deadline = Date.now.addingTimeInterval(20)
        while Date.now < deadline, !tab("日记").exists {
            if permissionButton.exists { grantPhotoAccessFromPermissionPage(); break }
            _ = tab("日记").waitForExistence(timeout: 1)
        }
        XCTAssertTrue(tab("日记").waitForExistence(timeout: 20), "启动后没有进入日记页")
    }

    /// 权限页上的“允许访问照片”。
    @MainActor var permissionButton: XCUIElement { app.buttons["允许访问照片"] }

    /// 在权限页点按钮，在系统弹框上选“允许完全访问”。
    @MainActor func grantPhotoAccessFromPermissionPage() {
        tap(permissionButton, "权限页的“允许访问照片”")
        XCTAssertTrue(springboard.alerts.firstMatch.waitForExistence(timeout: 15), "点了“允许访问照片”没有弹出系统授权框")
        allowPhotoAccessIfAsked()
    }

    /// 带额外的启动参数重开一次 App（例如模拟点开了通知）。
    @MainActor func relaunch(with extra: [String]) {
        app.terminate()
        launchApp(extra: extra)
    }

    @MainActor private func assertStillRunning() {
        if let app, app.state != .runningForeground {
            XCTFail("App 已经不在前台（可能闪退了），状态：\(app.state.rawValue)")
        }
    }

    // MARK: 查找

    /// 底部浮动标签栏里的标签。
    @MainActor func tab(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    /// 点底部标签栏里的标签。标签栏收起着时（日记往下滑过、换了视图）只剩小胶囊，先点它展开。
    @MainActor func openTab(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = tab(title)
        if !target.waitForExistence(timeout: 2) {
            // 英文界面下也认得（切换语言的测试）。
            let compact = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "展开标签栏", "Expand tab bar")).firstMatch
            if compact.waitForExistence(timeout: 2) { compact.tap() }
        }
        tap(target, "标签栏里的\(title)", file: file, line: line)
        // 标签栏刚换出来时模拟器偶尔吞掉紧接着的点按：没切过去就再点一次。
        if !currentTab(title).waitForExistence(timeout: 3), target.exists { target.tap() }
    }

    /// 当前在这个标签上：展开时是选中的标签，收起时是写着“当前是…”的小胶囊。
    @MainActor func currentTab(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "(label == %@ AND isSelected == true) OR label CONTAINS %@", title, "当前是\(title)")).firstMatch
    }

    /// 往上滑直到这个元素能点（列表里靠下的行一开始不在屏幕上，不会出现在界面树里）。
    @MainActor func scrollTo(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(element.exists, "往下翻也找不到：\(element.description)", file: file, line: line)
    }

    /// label 里含有这段文字的按钮（卡片、行、格子都是按钮）。
    @MainActor func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor func text(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// 同名的按钮有好几个（例如编辑器盖在详情页上，两边都有同一个标签）时，取看得见、点得到的那个。
    @MainActor func hittable(_ query: XCUIElementQuery, timeout: TimeInterval = 5) -> XCUIElement {
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            if let element = query.allElementsBoundByIndex.first(where: { $0.isHittable }) { return element }
            Thread.sleep(forTimeInterval: 0.3)
        } while Date.now < deadline
        return query.firstMatch
    }

    @MainActor var editorText: XCUIElement { app.textViews.firstMatch }

    /// 去年（“去年今天的咖啡”那一年）。
    var lastYear: Int { Calendar.current.component(.year, from: .now) - 1 }

    /// 和 App 里 DiaryDates.short 一样的写法：11月8日。
    func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.setLocalizedDateFormatFromTemplate("MMMd")
        return f.string(from: date)
    }

    // MARK: 操作

    /// 每次写入用的记号，避免和之前跑过的测试混在一起。
    func marker(_ prefix: String) -> String {
        "\(prefix)\(UUID().uuidString.prefix(6))"
    }

    @MainActor func tap(_ element: XCUIElement, timeout: TimeInterval = 10, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "找不到：\(message.isEmpty ? element.description : message)", file: file, line: line)
        element.tap()
    }

    /// 写进编辑器（光标放到最后）。
    @MainActor func type(_ string: String) {
        let field = editorText
        focus(field)
        field.typeText(string)
    }

    /// 点“完成”保存，处理系统的“允许修改照片”确认，等编辑器关掉，确认 App 还活着。
    @MainActor func saveEditor(file: StaticString = #filePath, line: UInt = #line) {
        tap(app.buttons["完成"], "编辑器的完成按钮", file: file, line: line)
        allowPhotoChangeIfAsked()
        XCTAssertTrue(editorText.waitForNonExistence(timeout: 15), "保存后编辑器没有关闭", file: file, line: line)
        assertAlive(file: file, line: line)
    }

    @MainActor func assertAlive(file: StaticString = #filePath, line: UInt = #line) {
        // 闪退往往在保存后的照片库通知里，稍等一下再看。
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(app.state, .runningForeground, "App 不在前台了（闪退？）", file: file, line: line)
    }

    /// 回到日记标签的根页面（详情页上标签栏是收起的，先一路返回）。
    @MainActor func goToJournalRoot() {
        let back = app.buttons["BackButton"]
        for _ in 0..<5 {
            guard back.waitForExistence(timeout: 1), back.isHittable else { break }
            back.tap()
        }
        // 标签栏收起着时“日记”是小胶囊，先展开。
        let compact = button(containing: "展开标签栏")
        if compact.waitForExistence(timeout: 1) { compact.tap() }
        tap(tab("日记"))
    }

    /// 打开设置：入口在回顾页最底下（一道暖帘）。关掉以后停在回顾页。英文界面下把三处文字换成英文的传进来。
    @MainActor func openSettings(tab: String = "回顾", door text: String = "外观、提醒、语言", title: String = "设置",
                                 file: StaticString = #filePath, line: UInt = #line) {
        openTab(tab, file: file, line: line)
        let door = button(containing: text)
        // 暖帘在整页最底下：矮的屏幕上要翻好几屏，快滑。
        for _ in 0..<12 where !(door.exists && door.isHittable) { app.swipeUp(velocity: .fast) }
        tap(door, "回顾页底下的设置入口", file: file, line: line)
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "设置没有打开", file: file, line: line)
    }

    /// 打开标签页：回顾页“标签”那一组的标题。
    @MainActor func openTags(file: StaticString = #filePath, line: UInt = #line) {
        openTab("回顾", file: file, line: line)
        let title = app.buttons["标签"]
        scrollTo(title, file: file, line: line)
        tap(title, "回顾页“标签”的标题", file: file, line: line)
        XCTAssertTrue(app.buttons["BackButton"].waitForExistence(timeout: 10), "没有进标签页", file: file, line: line)
    }

    /// 在标签页长按一个标签选“改名”，清掉原名打上新的，回车（等于“确定”）。之后是收起还是报错由测试自己断言。
    @MainActor func enterNewName(_ name: String, for tag: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        // 模拟器在转场后常吞掉手势：长按没出菜单时补一次。
        tag.press(forDuration: 1.2)
        if !app.buttons["改名"].waitForExistence(timeout: 3) { tag.press(forDuration: 1.2) }
        tap(app.buttons["改名"], "长按菜单里的改名", file: file, line: line)
        let field = note.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "没有弹出改名的输入框", file: file, line: line)
        // 光标已经在框里：用清除键清空，键盘留着，直接打新名字。
        tap(note.buttons["清除"], "改名框的清除键", file: file, line: line)
        XCTAssertTrue(note.buttons["清除"].waitForNonExistence(timeout: 5), "清空后清除键还在", file: file, line: line)
        field.typeText(name + "\n")
    }

    /// 同名的按钮有几个时取点得到的那个：挂历盖在搜索的浏览页上面，两边都有“开始日期”“结束日期”“检索”，
    /// 被盖住的那个还在界面树里，顺序也不一定在前。
    @MainActor func topmost(_ label: String) -> XCUIElement {
        let all = app.buttons.matching(identifier: label).allElementsBoundByIndex
        return all.last(where: \.isHittable) ?? all.last ?? app.buttons[label]
    }

    /// 正在搜索页（标签栏上“搜索”那格是选中的）。
    @MainActor var searchTab: XCUIElement { currentTab("搜索") }

    /// 从搜索页去别的标签。搜索框拿着键盘时标签栏让开了：先滑一下收起键盘。
    @MainActor func leaveSearch(to title: String = "日记", file: StaticString = #filePath, line: UInt = #line) {
        let target = tab(title)
        // 键盘在的时候标签栏让开了：拖一下内容收起键盘。机器忙的时候这一拖会被吞，没收起来就再拖。
        for _ in 0..<3 where !target.waitForExistence(timeout: 2) {
            // 从键盘上方起手：swipeUp() 从屏幕中间偏下开始，iPhone Duo 屏幕矮，那里已经是键盘。
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.45))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.2)))
        }
        tap(target, "标签栏里的\(title)", file: file, line: line)
    }

    /// 日记的视图切换（列表、日历、照片、地图）：标签栏收起时在“日记”小胶囊旁边。
    @MainActor var journalModes: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "journal-modes").firstMatch
    }

    /// 让日记的视图切换露出来：先回到日记根页面，再点“日记”（在顶部时收起标签栏露出视图切换，不在顶部时先回到顶部）。
    @MainActor func revealJournalModes(file: StaticString = #filePath, line: UInt = #line) {
        guard !journalModes.waitForExistence(timeout: 2) else { return }
        let back = app.buttons["BackButton"]
        for _ in 0..<5 {
            guard back.waitForExistence(timeout: 1), back.isHittable else { break }
            back.tap()
        }
        // 别的标签收起着：先展开。
        let compact = button(containing: "展开标签栏")
        if !journalModes.waitForExistence(timeout: 1), compact.exists { compact.tap() }
        for _ in 0..<3 where !journalModes.waitForExistence(timeout: 2) {
            tap(tab("日记"), "标签栏里的日记", file: file, line: line)
        }
        XCTAssertTrue(journalModes.waitForExistence(timeout: 5), "点“日记”没有露出视图切换", file: file, line: line)
    }

    /// 用底部的视图切换换日记的视图。
    @MainActor func switchJournal(to mode: String, file: StaticString = #filePath, line: UInt = #line) {
        revealJournalModes(file: file, line: line)
        tap(journalModes.buttons[mode], "视图切换里的\(mode)", file: file, line: line)
        assertJournalMode(mode, file: file, line: line)
    }

    @MainActor func assertJournalMode(_ mode: String, file: StaticString = #filePath, line: UInt = #line) {
        revealJournalModes(file: file, line: line)
        let selected = journalModes.buttons.matching(NSPredicate(format: "label == %@ AND isSelected == true", mode)).firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 5), "视图没有切到\(mode)", file: file, line: line)
    }

    /// 从日记列表打开含这段文字的日记（点的时候系统会自动滚到它）。
    @MainActor func openEntry(_ text: String) {
        goToJournalRoot()
        // 列表是懒加载的：在屏幕下面的卡片还没生成，要往下滑到它出现。
        let card = button(containing: text)
        for _ in 0..<10 where !card.waitForExistence(timeout: 1) { app.swipeUp() }
        tap(card, timeout: 5, "日记卡片“\(text)”")
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "没有进入详情页")
    }

    /// 点一下输入框，等它真的拿到键盘焦点再打字。
    @MainActor func focus(_ field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "找不到输入框")
        for _ in 0..<3 {
            field.tap()
            if (field.value(forKey: "hasKeyboardFocus") as? Bool) == true { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertEqual(field.value(forKey: "hasKeyboardFocus") as? Bool, true, "输入框没有拿到焦点")
    }

    /// 全选输入框里的字。点一下输入框有时已经带出菜单，再长按反而把它收起来：先看有没有，没有才长按，几次都不行才算失败。
    @MainActor func selectAll(_ field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let item = app.menuItems.matching(NSPredicate(format: "label IN %@", ["全选", "Select All"])).firstMatch
        for _ in 0..<4 {
            if item.waitForExistence(timeout: 2) { item.tap(); return }
            field.press(forDuration: 1.2)
        }
        tap(item, "输入框菜单里的“全选”", file: file, line: line)
    }

    /// 收尾：把测试写在空白照片上的日记清掉（编辑成空、清除说明），照片回到空白，下次还能用。
    /// 清掉以后这一篇没了，详情页自己退回上一页，不停在“这一篇已经不在了”那枚空票上。
    @MainActor func clearDiary(containing mark: String, file: StaticString = #filePath, line: UInt = #line) {
        openEntry(mark)
        tap(app.buttons["编辑"])
        let field = editorText
        focus(field)
        selectAll(field, file: file, line: line)
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        tap(app.buttons["完成"])
        tap(app.buttons["清除说明"], "清除说明的确认")
        allowPhotoChangeIfAsked()
        assertAlive(file: file, line: line)
        XCTAssertTrue(app.buttons["追加感想"].waitForNonExistence(timeout: 10), "清除说明以后还停在详情页", file: file, line: line)
        XCTAssertFalse(app.staticTexts["这一篇已经不在了"].exists, "清除说明以后停在了空票上，没有退回上一页", file: file, line: line)
        goToJournalRoot()
        XCTAssertTrue(button(containing: mark).waitForNonExistence(timeout: 10), "清除后日记还在列表里", file: file, line: line)
    }

    /// 去掉一篇以前的日记里今天追加的段落，其余的字原样留下。“今天写了没有”看的是写的日期，
    /// 前面的测试今天给旧日记追加过感想，今天就算写过。
    @MainActor func removeTodaysThoughts(from entry: String, file: StaticString = #filePath, line: UInt = #line) {
        openEntry(entry)
        // 今天写的那一段盖着今天的印；没有印就没有要去掉的。
        guard app.descendants(matching: .any).matching(identifier: "seal-today").firstMatch.waitForExistence(timeout: 2) else {
            goToJournalRoot()
            return
        }
        tap(app.buttons["编辑"], file: file, line: line)
        let field = editorText
        focus(field)
        let kept = withoutTodaysThoughts(field.value as? String ?? "")
        XCTAssertTrue(kept.contains(entry), "“\(entry)”这篇本身就是今天写的，不能只去掉追加的段落", file: file, line: line)
        for _ in 0..<3 where field.value as? String != kept {
            selectAll(field, file: file, line: line)
            field.typeText(kept)
            // 机器忙的时候 typeText 返回了字还没打完：等它打完再比，真丢了字就全选重打。
            let deadline = Date.now.addingTimeInterval(15)
            while field.value as? String != kept, Date.now < deadline { Thread.sleep(forTimeInterval: 0.5) }
        }
        XCTAssertEqual(field.value as? String, kept, "旧日记没有照原样写回去", file: file, line: line)
        saveEditor(file: file, line: line)
        goToJournalRoot()
    }

    /// 说明里一段日记以写作时间行（— 2026.12.25）结尾：丢掉结尾是今天的段。
    private func withoutTodaysThoughts(_ caption: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy.MM.dd"
        let today = "— \(f.string(from: .now))"
        var kept: [String] = [], segment: [String] = []
        for line in caption.components(separatedBy: "\n") {
            segment.append(line)
            guard line.hasPrefix("— ") else { continue }
            if line != today { kept += segment }
            segment = []
        }
        return (kept + segment).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 从“+”打开照片列表，选第一张还没写日记的照片，进入编辑器。
    @MainActor func startNewDiaryOnBlankPhoto() {
        tap(button(containing: "从照片写日记"), "“+”按钮")
        let blank = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "还没写日记的照片")).firstMatch
        tap(blank, timeout: 15, "还没写日记的照片")
        XCTAssertTrue(editorText.waitForExistence(timeout: 10), "编辑器没有出现")
    }

    // MARK: 系统弹窗

    @MainActor func allowPhotoAccessIfAsked() {
        tapSystemAlert(["允许完全访问", "Allow Full Access", "允许访问所有照片", "Allow Access to All Photos"], timeout: 3)
    }

    /// 修改不是本 App 建的照片时，系统会问一次。
    @MainActor func allowPhotoChangeIfAsked() {
        tapSystemAlert(["修改", "Modify", "允许", "Allow"], timeout: 3)
    }

    /// 第一次打开晚间提醒时系统问通知权限。
    @MainActor func allowNotificationsIfAsked() {
        tapSystemAlert(["允许", "Allow"], timeout: 5)
    }

    @MainActor func confirmPhotoDeletion() {
        // 整套跑时模拟器慢，系统的确认框有时十几秒才出来。
        XCTAssertTrue(tapSystemAlert(["删除", "Delete"], timeout: 30), "没有出现系统的删除确认")
    }

    /// 失败的测试留下的系统弹窗会一直挡在最上面，让后面的测试全部失败：收尾时关掉（选不改动的那个按钮）。
    @MainActor private func dismissLeftoverSystemAlert() {
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: 1) else { return }
        for title in ["不允许", "Don’t Allow", "取消", "Cancel"] where alert.buttons[title].exists {
            alert.buttons[title].firstMatch.tap()
            return
        }
    }

    @discardableResult
    @MainActor func tapSystemAlert(_ titles: [String], timeout: TimeInterval) -> Bool {
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: timeout) else { return false }
        for title in titles {
            // 新系统的授权框里同一个按钮会匹配到两个元素（按钮和它里面的文字），取第一个。
            let button = alert.buttons[title].firstMatch
            if button.exists { button.tap(); return true }
        }
        XCTFail("没认出来的系统弹窗：\(alert.label)，按钮：\(alert.buttons.allElementsBoundByIndex.map(\.label))")
        return false
    }
}
