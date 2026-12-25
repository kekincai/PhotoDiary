import XCTest

/// 写日记的每一条路：新写、追加、编辑、清除、取消、删除。每次保存后都确认 App 没有闪退。
final class WritingTests: DiaryUITestCase {
    /// 回归：11 月 2 日保存说明就闪退（照片库通知在后台线程，观察者被当成主线程的）。
    @MainActor func testWriteNewDiaryFromPlusButton() {
        let mark = marker("新写")
        startNewDiaryOnBlankPhoto()
        type("\(mark) 今天的晚霞 #界面测试#")
        saveEditor()

        // 保存后直接打开刚写的这篇。
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "保存后没有打开刚写的日记")
        XCTAssertTrue(text(containing: mark).exists, "详情页里没有刚写的字")
        // 今天写的：段尾盖着今天的印。
        assertTodaySeal(on: mark)

        // 回到日记列表也能看到。
        goToJournalRoot()
        XCTAssertTrue(button(containing: mark).waitForExistence(timeout: 10), "新写的日记没有出现在列表里")

        clearDiary(containing: mark)
    }

    /// 长按“+”：浮层里有最近没写的照片和拍照（模拟器没有相机时是相册），✕ 收起；点照片直接进编辑器，保存后打开这篇。
    @MainActor func testLongPressPlusWritesRecentPhoto() {
        let plus = button(containing: "从照片写日记")
        let close = app.buttons["关闭"]
        openQuickAdd(plus, close)
        XCTAssertTrue(app.buttons["拍照"].exists || app.buttons["相册"].exists, "浮层里没有拍照或相册")
        tap(close, "浮层的 ✕")
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "点 ✕ 浮层没有收起")

        let mark = marker("长按")
        openQuickAdd(plus, close)
        let photo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "还没写日记的照片")).firstMatch
        tap(photo, timeout: 10, "浮层里最近没写的照片")
        XCTAssertTrue(editorText.waitForExistence(timeout: 10), "点浮层里的照片没有打开编辑器")
        type("\(mark) 长按加号写的")
        saveEditor()
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "保存后没有打开刚写的日记")
        clearDiary(containing: mark)
    }

    @MainActor private func openQuickAdd(_ plus: XCUIElement, _ close: XCUIElement) {
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "找不到“+”")
        plus.press(forDuration: 1.2)
        // 刚收起别的东西时模拟器偶尔吞掉长按：没弹出就再按一次。
        if !close.waitForExistence(timeout: 3) { plus.press(forDuration: 1.2) }
        XCTAssertTrue(close.waitForExistence(timeout: 3), "长按“+”没有弹出浮层")
    }

    @MainActor func testAppendThoughtFromDetail() {
        let mark = marker("追加")
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        XCTAssertTrue(text(containing: "寺里的苔藓").waitForExistence(timeout: 5), "追加时纸上没有显示之前写的字")
        type("\(mark) 过了几天再看")
        saveEditor()
        let fresh = text(containing: mark)
        XCTAssertTrue(fresh.waitForExistence(timeout: 10), "追加的感想没有出现在详情页")
        // 保存回来直接读得到刚写的字：在屏幕上、没被底部按钮挡住。
        let visible = NSPredicate(format: "isHittable == true")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: visible, evaluatedWith: fresh)], timeout: 5), .completed,
                       "追加保存后新写的那段不在眼前")
        // 今天的印盖在新追加的这段上，不在 12 天前写的第一段上。
        assertTodaySeal(on: mark)
        XCTAssertFalse(todaySealHolds("寺里的苔藓"), "今天的印盖到了以前写的那段上")
    }

    /// 打开一篇以前写的日记：以前写的那段没有今天的印。
    /// （同一轮测试里别的用例可能今天给它追加过一段，那时印在追加的段上，所以只断言第一段没有。）
    @MainActor func testOldDiaryHasNoTodaySeal() {
        openEntry("寺里的苔藓")
        XCTAssertTrue(text(containing: "寺里的苔藓").waitForExistence(timeout: 5))
        XCTAssertFalse(todaySealHolds("寺里的苔藓"), "12 天前写的那段盖着今天的印")
    }

    /// 详情页上今天的印（标识挂在盖印的那一段上）。
    @MainActor private var todaySeal: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "seal-today").firstMatch
    }

    /// 盖着今天的印的那一段里有没有这段文字。
    @MainActor private func todaySealHolds(_ text: String) -> Bool {
        guard todaySeal.exists else { return false }
        return todaySeal.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).count > 0
    }

    @MainActor private func assertTodaySeal(on text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(todaySeal.waitForExistence(timeout: 10), "详情页里没有今天的印（seal-today）", file: file, line: line)
        XCTAssertTrue(todaySealHolds(text), "今天的印没有盖在刚写的那段上", file: file, line: line)
    }

    /// 右上角是照片做的邮票；点它收起键盘、揭起来看完整照片，点照片回到正文，写到一半的字还在、光标回来。
    @MainActor func testEditorReferenceExpandsAndReturnsToWriting() {
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        let field = editorText
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        type("写到一半")
        // 以前写的多，卡会滚到光标那儿：往下拉一点，露出顶上的邮票。
        let stamp = app.buttons["editor.reference"]
        for _ in 0..<3 where !stamp.isHittable { field.swipeDown() }
        tap(stamp, "卡片右上角的邮票")
        let photo = app.buttons["editor.reference.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 5), "点邮票后没有揭起来看照片")
        tap(photo, "展开的照片")
        XCTAssertTrue(app.buttons["editor.reference"].waitForExistence(timeout: 5), "点照片后邮票没有贴回去")
        let deadline = Date.now.addingTimeInterval(3)
        while (field.value(forKey: "hasKeyboardFocus") as? Bool) != true, Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertEqual(field.value(forKey: "hasKeyboardFocus") as? Bool, true, "贴回邮票后正文没有拿回焦点")
        XCTAssertTrue((field.value as? String)?.contains("写到一半") == true, "展开、收起后写到一半的字不见了")
        tap(app.buttons["取消"])
        tap(app.buttons["放弃"])
        XCTAssertTrue(field.waitForNonExistence(timeout: 10))
    }

    @MainActor func testEditDiaryFromDetail() {
        let mark = marker("编辑")
        openEntry("银杏开始黄了")
        tap(app.buttons["编辑"])
        let field = editorText
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue((field.value as? String)?.contains("银杏开始黄了") == true, "编辑时没有带出原来的说明")
        focus(field)
        field.typeText(" \(mark)")
        saveEditor()
        XCTAssertTrue(text(containing: mark).waitForExistence(timeout: 10), "改过的说明没有出现在详情页")
    }

    /// 整篇编辑：打开时光标在最后一段正文的末尾。不点输入框直接打字，字接在正文后面，写作时间行还是单独一行。
    @MainActor func testEditStartsTypingBeforeTheDateLine() {
        let mark = marker("落款前")
        openEntry("寺里的苔藓")
        tap(app.buttons["编辑"])
        let field = editorText
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        for _ in 0..<20 where (field.value(forKey: "hasKeyboardFocus") as? Bool) != true { Thread.sleep(forTimeInterval: 0.25) }
        field.typeText(" \(mark)")
        let value = field.value as? String ?? ""
        let lastLine = value.split(separator: "\n").last.map(String.init) ?? ""
        XCTAssertTrue(value.contains(mark), "字没有打进正文")
        XCTAssertTrue(lastLine.hasPrefix("— ") && !lastLine.contains(mark), "打的字接到了写作时间行后面：\(value)")
        tap(app.buttons["取消"], "编辑器的取消按钮")
        tap(app.buttons["放弃"])
        XCTAssertTrue(field.waitForNonExistence(timeout: 10))
    }

    @MainActor func testAppendFromListContextMenu() {
        let mark = marker("长按")
        goToJournalRoot()
        // 列表里不再有“那年今日”横幅，含这段字的只有这篇日记自己（开篇或余篇）。
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "去年今天的咖啡")).firstMatch
        for _ in 0..<10 where !card.waitForExistence(timeout: 1) { app.swipeUp() }
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.press(forDuration: 1.2)
        // 刚滚动停下时模拟器偶尔吞掉长按：菜单没出来就再按一次。
        if !app.buttons["追加感想"].waitForExistence(timeout: 3) { card.press(forDuration: 1.2) }
        tap(app.buttons["追加感想"], "长按菜单里的追加感想")
        type(mark)
        saveEditor()
        openEntry("去年今天的咖啡")
        XCTAssertTrue(text(containing: mark).waitForExistence(timeout: 10))
    }

    /// 写了字再取消：先问要不要放弃，放弃后什么都不写进照片。
    @MainActor func testCancelAsksBeforeDiscarding() {
        let mark = marker("放弃")
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        type(mark)
        tap(app.buttons["取消"], "编辑器的取消按钮")
        tap(app.buttons["放弃"], "放弃修改的确认")
        XCTAssertTrue(editorText.waitForNonExistence(timeout: 10))
        XCTAssertFalse(text(containing: mark).exists, "放弃的文字被写进去了")

        // 没写字时直接关掉，不问。
        tap(app.buttons["追加感想"])
        XCTAssertTrue(editorText.waitForExistence(timeout: 10))
        tap(app.buttons["取消"])
        XCTAssertTrue(editorText.waitForNonExistence(timeout: 5), "没改过也弹了确认")
    }

    /// 放弃的便笺：选“继续写”和往下滑都留在原处，字还在、键盘接着升起来，写完照样能存。
    @MainActor func testKeepWritingFromDiscardNote() {
        let mark = marker("继续")
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        type(mark)
        for swipes in [false, true] {
            tap(app.buttons["取消"], "编辑器的取消按钮")
            let title = app.staticTexts["放弃这次修改？"]
            XCTAssertTrue(title.waitForExistence(timeout: 5), "没有问要不要放弃")
            // 自绘的便笺是 modal，界面测试也把它归成 Alert：除了它不该有别的。
            XCTAssertTrue(note.exists, "不是自绘的便笺")
            XCTAssertEqual(app.alerts.matching(NSPredicate(format: "identifier != %@", "note-dialog")).count, 0, "还是系统的弹窗")
            if swipes {
                let from = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 120)))
            } else {
                tap(app.buttons["继续写"])
            }
            XCTAssertTrue(title.waitForNonExistence(timeout: 5), "便笺没有收起")
            XCTAssertTrue((editorText.value as? String)?.contains(mark) == true, "写的字不见了")
            let deadline = Date.now.addingTimeInterval(5)
            while (editorText.value(forKey: "hasKeyboardFocus") as? Bool) != true, Date.now < deadline { Thread.sleep(forTimeInterval: 0.1) }
            XCTAssertEqual(editorText.value(forKey: "hasKeyboardFocus") as? Bool, true, "留下以后不能接着写")
        }
        saveEditor()
        XCTAssertTrue(text(containing: mark).waitForExistence(timeout: 10), "继续写的字没有存进去")
    }

    /// 在晚间提醒上直接回复：回到 App 打开那张照片的编辑器，回复的字已经填好，等用户点完成才写进照片。
    /// 界面测试点不到真的通知，用启动参数 -reminderReply 模拟一次回复（走的是同一条打开编辑器的路）。
    @MainActor func testReminderReplyOpensEditorWithText() {
        let mark = marker("提醒回复")
        relaunch(with: ["-reminderReply", mark])
        XCTAssertTrue(editorText.waitForExistence(timeout: 20), "回复通知后编辑器没有打开")
        XCTAssertTrue((editorText.value as? String ?? "").contains(mark), "回复的字没有填进编辑器")
        XCTAssertTrue(app.buttons["完成"].isEnabled)
        tap(app.buttons["取消"], "编辑器的取消按钮")
        tap(app.buttons["放弃"], "放弃修改的确认")
        XCTAssertTrue(editorText.waitForNonExistence(timeout: 10))
        XCTAssertFalse(text(containing: mark).exists, "没点完成就写进去了")
    }

    /// 从“追加感想”按钮放大出编辑器，不用等转场：光标已经在正文里，直接能打字；取消后收回按钮。
    @MainActor func testEditorIsReadyToTypeWhileZooming() {
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        let field = editorText
        XCTAssertTrue(field.waitForExistence(timeout: 10), "编辑器没有出现")
        let deadline = Date.now.addingTimeInterval(3)
        while (field.value(forKey: "hasKeyboardFocus") as? Bool) != true, Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertEqual(field.value(forKey: "hasKeyboardFocus") as? Bool, true, "打开编辑器后正文没有自动拿到焦点")
        app.typeText("字")
        XCTAssertTrue((field.value as? String)?.contains("字") == true, "没点正文直接打字没有写进去")
        tap(app.buttons["取消"])
        tap(app.buttons["放弃"])
        XCTAssertTrue(field.waitForNonExistence(timeout: 10), "取消后编辑器没有关闭")
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 5), "关闭编辑器后没有回到详情页")
    }

    /// 完成按钮在没写字时不能点。
    @MainActor func testDoneIsDisabledUntilSomethingIsWritten() {
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        XCTAssertTrue(editorText.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["完成"].isEnabled)
        type("字")
        XCTAssertTrue(app.buttons["完成"].isEnabled)
        tap(app.buttons["取消"])
        tap(app.buttons["放弃"])
    }

    /// 输入 # 后出现用过的标签，点一下补全。
    @MainActor func testTagSuggestionCompletesTag() {
        let mark = marker("补全")
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        type("\(mark) #京")
        tap(hittable(app.buttons.matching(NSPredicate(format: "label == %@", "标签“京都”"))), "标签联想里的京都")
        XCTAssertTrue((editorText.value as? String)?.contains("#京都#") == true, "点联想没有补全成 #京都#")
        saveEditor()
    }

    /// 键盘上方的“#”插入一个井号；字数写到 30 字才出现在最右，段尾的标签不算。
    @MainActor func testHashButtonAndCharacterCount() {
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        type(String(repeating: "雨", count: 29))
        let count = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", " 个字")).firstMatch
        XCTAssertFalse(count.waitForExistence(timeout: 2), "不到 30 字就出现了字数")
        editorText.typeText("天")
        XCTAssertTrue(app.staticTexts["30 个字"].waitForExistence(timeout: 5), "写到 30 字没有出现字数")

        tap(app.buttons["插入标签"], "键盘上方的 #")
        XCTAssertTrue((editorText.value as? String)?.hasSuffix("天#") == true, "点 # 没有插入井号")
        editorText.typeText("京都#")
        XCTAssertTrue(app.staticTexts["30 个字"].waitForExistence(timeout: 5), "段尾的标签也算进了字数")
        // 字数在收起键盘的右边。
        XCTAssertGreaterThan(app.staticTexts["30 个字"].frame.minX, app.buttons["收起键盘"].frame.midX)
        tap(app.buttons["取消"])
        tap(app.buttons["放弃"])
        XCTAssertTrue(editorText.waitForNonExistence(timeout: 10))
    }

    /// 删除照片：先在 App 里确认，再由系统确认，日记一起消失。
    @MainActor func testDeletePhotoWithDiary() {
        let mark = marker("删除")
        startNewDiaryOnBlankPhoto()
        type(mark)
        saveEditor()

        openEntry(mark)
        tap(app.buttons["更多选项"])
        tap(app.buttons["删除照片…"])
        tap(app.buttons["删除照片和日记"], "删除的确认")
        confirmPhotoDeletion()
        assertAlive()
        XCTAssertTrue(app.buttons["追加感想"].waitForNonExistence(timeout: 10), "删除后还停在详情页")
        goToJournalRoot()
        XCTAssertFalse(button(containing: mark).exists, "删除后日记还在列表里")
    }
}

extension DiaryUITestCase {
    /// 自绘的便笺弹层（确认、改名、失败提示都是它）。
    @MainActor var note: XCUIElement { app.descendants(matching: .any).matching(identifier: "note-dialog").firstMatch }
}

/// 写入照片失败：提示错误，编辑器留着，写的字不丢。
final class SaveFailureTests: DiaryUITestCase {
    override var extraLaunchArguments: [String] { ["-failCaptionWrites"] }

    @MainActor func testFailedSaveKeepsEditorAndShowsError() {
        let mark = marker("失败")
        openEntry("寺里的苔藓")
        tap(app.buttons["追加感想"])
        type(mark)
        tap(app.buttons["完成"], "编辑器的完成按钮")
        XCTAssertTrue(app.staticTexts["没有保存"].waitForExistence(timeout: 10), "写入失败没有提示")
        tap(app.buttons["好"], "便笺上的“好”")
        XCTAssertTrue(app.staticTexts["没有保存"].waitForNonExistence(timeout: 5), "点“好”便笺没有收起")
        XCTAssertTrue(editorText.exists, "写入失败后编辑器被关掉了")
        XCTAssertTrue((editorText.value as? String)?.contains(mark) == true, "写入失败后写的字丢了")
        XCTAssertTrue(app.buttons["完成"].isEnabled, "写入失败后不能再点完成")
        tap(app.buttons["取消"])
        tap(app.buttons["放弃"])
        XCTAssertTrue(editorText.waitForNonExistence(timeout: 10))
    }

    /// 给标签改名时写不进照片：一张“没有完成”的便笺，点“好”收起；标签还是原来的名字，App 没有闪退。
    @MainActor func testFailedTagRenameShowsNoteAndKeepsTheTag() {
        openTags()
        let coffee = button(containing: "标签“咖啡”")
        XCTAssertTrue(coffee.waitForExistence(timeout: 10), "标签页里没有咖啡")
        enterNewName("咖啡豆", for: coffee)
        XCTAssertTrue(app.staticTexts["没有完成"].waitForExistence(timeout: 15), "改名写不进去没有提示")
        tap(app.buttons["好"], "便笺上的“好”")
        XCTAssertTrue(note.waitForNonExistence(timeout: 5), "点“好”便笺没有收起")
        XCTAssertTrue(button(containing: "标签“咖啡”，").waitForExistence(timeout: 5), "改名失败以后标签变了")
        XCTAssertFalse(button(containing: "标签“咖啡豆”").exists, "改名失败却出现了新标签")
        assertAlive()
    }
}

/// 大图读不出来：说一声，点一下重试；关闭照样能用。
final class PhotoLoadFailureTests: DiaryUITestCase {
    override var extraLaunchArguments: [String] { ["-failFirstFullPhoto"] }

    @MainActor func testFailedFullPhotoRetriesOnTap() {
        openEntry("寺里的苔藓")
        let header = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "照片")).firstMatch
        tap(header, "详情页的照片")
        let failure = app.buttons["没能读出这张照片"]
        XCTAssertTrue(failure.waitForExistence(timeout: 10), "读不出来没有说明")
        XCTAssertTrue(app.buttons["关闭"].isHittable, "读不出来时关闭按钮点不到")
        failure.tap()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 10), "点了没有重试")
        tap(app.buttons["关闭"])
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "关掉后没有回到详情页")
    }
}
