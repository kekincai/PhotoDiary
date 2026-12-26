import XCTest

/// 看日记的每一条路：启动、四种视图、详情、大图、分享、标签、搜索、回顾、设置。
final class BrowsingTests: DiaryUITestCase {
    @MainActor func testLaunchShowsDiariesFromPhotoCaptions() {
        XCTAssertTrue(button(containing: "银杏开始黄了").waitForExistence(timeout: 20), "照片说明里的日记没有出现")
        XCTAssertTrue(app.staticTexts["日记"].exists)
    }

    @MainActor func testSwitchJournalModesFromBottomSwitcher() {
        for (mode, check) in [("日历", "今天"), ("照片", ""), ("地图", ""), ("列表", "银杏开始黄了")] {
            switchJournal(to: mode)
            if !check.isEmpty {
                XCTAssertTrue(text(containing: check).waitForExistence(timeout: 10), "\(mode)视图里没有“\(check)”")
            }
            assertAlive()
        }
    }

    /// 照片 App 的做法：往下滑标签栏收起，“日记”缩成小胶囊，旁边换成视图切换（同一行）；往回滑恢复标签栏。
    /// 在顶部再点“日记”也能露出视图切换（地图滚不动）。
    @MainActor func testModeSwitcherReplacesTabsWhenCollapsed() {
        XCTAssertTrue(tab("回顾").waitForExistence(timeout: 20))
        XCTAssertFalse(journalModes.exists, "标签栏展开时就有视图切换")
        for _ in 0..<3 where !journalModes.exists { app.swipeUp() }
        XCTAssertTrue(journalModes.waitForExistence(timeout: 5), "往下滑以后没有出现视图切换")
        XCTAssertFalse(tab("回顾").exists, "视图切换出来时标签还在，成了两行")
        XCTAssertTrue(button(containing: "展开标签栏").exists, "收起后没有“日记”小胶囊")
        app.swipeDown()
        XCTAssertTrue(tab("回顾").waitForExistence(timeout: 5), "往回滑以后标签栏没有恢复")
        XCTAssertFalse(journalModes.exists, "标签栏恢复后视图切换还在")

        // 地图滚不动：在顶部再点“日记”露出视图切换，换视图时它不收回去。
        switchJournal(to: "地图")
        XCTAssertTrue(journalModes.exists, "换到地图后视图切换收回去了")
        tap(button(containing: "展开标签栏"), "日记小胶囊")
        XCTAssertTrue(tab("回顾").waitForExistence(timeout: 5), "点小胶囊没有展开标签栏")
        switchJournal(to: "列表")
        // 别的标签收起时没有视图切换。
        tap(button(containing: "展开标签栏"))
        openTab("回顾")
        for _ in 0..<3 where !button(containing: "展开标签栏").exists { app.swipeUp() }
        XCTAssertFalse(journalModes.exists, "回顾页收起时也有视图切换")
    }

    /// 长按底部的“日记”标签弹出四种视图（浮层），点一颗就换；从回顾长按，选完回到日记。
    @MainActor func testSwitchJournalModeByLongPressingTab() {
        // 在日记页时底部视图切换里也有同名按钮，从回顾长按，浮层里的就是唯一的。
        openTab("回顾")
        tab("日记").press(forDuration: 1.2)
        tap(app.buttons["日历"], "长按菜单里的日历")
        assertJournalMode("日历")
        openTab("回顾")
        // 上一个浮层刚收起时，模拟器偶尔吞掉紧接着的长按（单独连跑 5 次都过，整套跑时偶发）：没弹出就再按一次。
        tab("日记").press(forDuration: 1.2)
        if !app.buttons["列表"].waitForExistence(timeout: 3) { tab("日记").press(forDuration: 1.2) }
        tap(app.buttons["列表"])
        assertJournalMode("列表")
    }

    /// 按住“日记”不松手，往上滑到“日历”那颗上松开，直接换过去（不用再点一下）。
    /// 浮层从下往上是列表、日历、照片、地图，每颗 56 高、间隔 10，最下面一颗离按钮顶边 14：日历中心在按钮中心上方约 134 点。
    @MainActor func testSwitchJournalModeByDraggingFromTab() {
        openTab("回顾")
        let start = tab("日记").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        // 刚切过标签时模拟器偶尔吞掉紧接着的长按（同上一条）：没换过去就再拖一次。
        // 选中后会切回日记标签：还停在回顾就是没成。
        for _ in 0..<2 where !currentTab("日记").exists {
            start.press(forDuration: 1.0, thenDragTo: start.withOffset(CGVector(dx: 20, dy: -134)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 1)
        }
        assertJournalMode("日历")
        switchJournal(to: "列表")
    }

    @MainActor func testCalendarDayOpensEntries() {
        switchJournal(to: "日历")
        // 今天有一篇（银杏）：格子只有一篇时点进去就是详情。
        let day = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "银杏开始黄了")).firstMatch
        tap(day, timeout: 10, "日历里今天的格子")
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "点日历格子没有进入详情")
        switchJournal(to: "列表")
    }

    @MainActor func testDetailShowsTagsAndPlaceAndOpensTag() {
        openEntry("寺里的苔藓")
        XCTAssertTrue(app.buttons["标签“京都”"].exists, "详情页没有京都标签")
        tap(button(containing: "标签“旅行”"), "详情页的旅行标签")
        XCTAssertTrue(app.staticTexts["旅行"].waitForExistence(timeout: 10), "没有进入标签页")
    }

    /// 地点胶囊：照片带位置，地名由反向地理编码得到（要联网；最新的一篇最先查到）。只认地点胶囊，不认同名的标签。
    @MainActor func testDetailShowsPlace() {
        openEntry("银杏开始黄了")
        let place = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "地点：")).firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 30), "详情页没有地点")
    }

    @MainActor func testPhotoViewerOpensAndCloses() {
        openEntry("银杏开始黄了")
        let photo = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "照片")).firstMatch
        tap(photo, "详情页顶部的照片")
        let close = app.buttons["关闭"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "大图没有打开")
        close.tap()
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "关掉大图后没有回到详情页")
    }

    /// 大图下拉（系统 zoom 转场的跟手关闭）：拉一小段松手，弹回来还在；拉一大段，关闭回到详情页。
    @MainActor func testPhotoViewerDragToDismiss() {
        openEntry("银杏开始黄了")
        let photo = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "照片")).firstMatch
        tap(photo, "详情页顶部的照片")
        let close = app.buttons["关闭"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "大图没有打开")

        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        // 慢慢拉 60 点再停住松手：不够远，弹回。
        center.press(forDuration: 0.1, thenDragTo: center.withOffset(CGVector(dx: 0, dy: 60)),
                     withVelocity: .slow, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 1)
        // 拖动时关闭按钮藏起来，弹回后重新出现；大图关了它就不在了。
        XCTAssertTrue(close.waitForExistence(timeout: 5), "拉一小段就关掉了")

        // 拉一大段：关闭。
        center.press(forDuration: 0.1, thenDragTo: center.withOffset(CGVector(dx: 0, dy: 420)),
                     withVelocity: .default, thenHoldForDuration: 0)
        XCTAssertTrue(close.waitForNonExistence(timeout: 10), "下拉一大段没有关闭大图")
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10), "关掉大图后没有回到详情页")
    }

    @MainActor func testShareSheetOpens() {
        openEntry("银杏开始黄了")
        tap(app.buttons["分享"])
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 15) || app.navigationBars["UIActivityContentView"].waitForExistence(timeout: 5),
                      "分享面板没有打开")
        assertAlive()
        // 关掉分享面板。
        let closeShare = app.buttons.matching(NSPredicate(format: "label IN %@", ["关闭", "Close"])).firstMatch
        if closeShare.exists { closeShare.tap() } else { app.swipeDown(velocity: .fast) }
    }

    @MainActor func testRenameTagAndRenameBack() {
        openTags()
        let coffee = button(containing: "标签“咖啡”")
        XCTAssertTrue(coffee.waitForExistence(timeout: 10), "标签页里没有咖啡")

        rename(coffee, to: "咖啡豆")
        XCTAssertTrue(button(containing: "标签“咖啡豆”").waitForExistence(timeout: 15), "改名后没有出现新标签")
        XCTAssertFalse(button(containing: "标签“咖啡”，").exists)

        rename(button(containing: "标签“咖啡豆”"), to: "咖啡")
        XCTAssertTrue(button(containing: "标签“咖啡”，").waitForExistence(timeout: 15), "改回原名失败")
    }

    @MainActor private func rename(_ tag: XCUIElement, to name: String) {
        enterNewName(name, for: tag)
        XCTAssertTrue(note.waitForNonExistence(timeout: 5), "回车以后改名的便笺没有收起")
        allowPhotoChangeIfAsked()
        assertAlive()
    }

    /// 新名字里夹着 #：不动照片，一张“没有完成”的便笺说明为什么；点“好”收起，标签还是原来的名字。
    @MainActor func testRenameTagToAnInvalidNameIsRefused() {
        openTags()
        let coffee = button(containing: "标签“咖啡”")
        XCTAssertTrue(coffee.waitForExistence(timeout: 10), "标签页里没有咖啡")
        enterNewName("咖#啡", for: coffee)
        XCTAssertTrue(app.staticTexts["没有完成"].waitForExistence(timeout: 5), "名字不合规没有提示")
        XCTAssertTrue(text(containing: "不能包含 #").exists, "便笺上没有说为什么")
        tap(app.buttons["好"], "便笺上的“好”")
        XCTAssertTrue(note.waitForNonExistence(timeout: 5), "点“好”便笺没有收起")
        XCTAssertTrue(button(containing: "标签“咖啡”，").exists, "名字不合规，标签却变了")
        assertAlive()
    }

    @MainActor func testSearchByTextAndTag() {
        openTab("搜索")
        let field = app.textFields.firstMatch
        focus(field)
        field.typeText("苔藓\n")
        XCTAssertTrue(button(containing: "寺里的苔藓").waitForExistence(timeout: 10), "按文字搜不到")
        XCTAssertFalse(button(containing: "银杏开始黄了").exists, "搜索结果里混进了不相关的日记")

        tap(app.buttons["清除"])
        focus(field)
        field.typeText("#")
        tap(button(containing: "标签“散步”"), "标签联想里的散步")
        XCTAssertTrue(button(containing: "银杏开始黄了").waitForExistence(timeout: 10), "按标签搜不到")
        XCTAssertFalse(button(containing: "寺里的苔藓").exists, "按标签搜到了没有这个标签的日记")

        leaveSearch()
        XCTAssertTrue(currentTab("日记").waitForExistence(timeout: 10), "没有回到日记")
    }

    /// 搜不到时是一枚空票和“清除条件”，点了回到搜索首页；输入 # 没有匹配的标签时说一句。
    @MainActor func testSearchWithoutResultsClearsConditions() {
        openTab("搜索")
        let field = app.textFields.firstMatch
        focus(field)
        field.typeText("不会有人写过这句\n")
        XCTAssertTrue(app.staticTexts["没有找到"].waitForExistence(timeout: 10), "搜不到时没有空状态")
        tap(app.buttons["清除条件"])
        XCTAssertTrue(app.staticTexts["没有找到"].waitForNonExistence(timeout: 5), "清除条件后还是没有找到")
        XCTAssertEqual(field.value as? String ?? "", field.placeholderValue ?? "", "清除条件后输入还在")

        focus(field)
        field.typeText("#没有这种标签")
        XCTAssertTrue(app.staticTexts["没有这个标签"].waitForExistence(timeout: 5), "没有匹配的标签时是一片空白")
        leaveSearch()
        XCTAssertTrue(currentTab("日记").waitForExistence(timeout: 10), "没有回到日记")
    }

    /// 查询单在页面顶上，标签栏照常在底部；拿到键盘时标签栏让开。有输入时再点“搜索”回到搜索首页，已在首页再点就开始输入。
    @MainActor func testTappingSearchTabAgainReturnsHomeThenStartsTyping() {
        openTab("搜索")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "搜索页没有搜索框")
        XCTAssertTrue(tab("日记").isHittable, "搜索页上没有标签栏")
        XCTAssertLessThan(field.frame.midY, app.frame.height / 3, "搜索框不在页面顶上")
        focus(field)
        XCTAssertTrue(tab("日记").waitForNonExistence(timeout: 5), "键盘出来时标签栏没有让开")
        field.typeText("苔藓\n")
        XCTAssertTrue(button(containing: "寺里的苔藓").waitForExistence(timeout: 10), "按文字搜不到")

        tap(tab("搜索"), "标签栏里的搜索")
        XCTAssertTrue(button(containing: "寺里的苔藓").waitForNonExistence(timeout: 5), "再点“搜索”没有回到搜索首页")
        XCTAssertEqual(field.value as? String ?? "", field.placeholderValue ?? "", "回到首页后输入还在")
        XCTAssertTrue(tab("日记").exists, "回到首页后标签栏没了")

        tap(tab("搜索"), "首页上再点搜索")
        XCTAssertTrue(tab("日记").waitForNonExistence(timeout: 5), "在首页再点“搜索”没有开始输入")
        XCTAssertEqual(field.value(forKey: "hasKeyboardFocus") as? Bool, true, "搜索框没有拿到键盘")

        leaveSearch()
        XCTAssertTrue(currentTab("日记").waitForExistence(timeout: 10), "没有回到日记")
    }

    /// 返回按钮换成了自己画的，系统的返回手势还在：从左边沿往右滑回到上一页；点按钮也一样。
    @MainActor func testSwipeFromEdgeStillGoesBack() {
        for swipes in [true, false] {
            openTags()
            let back = app.buttons["BackButton"]
            XCTAssertFalse(tab("回顾").exists, "子页面上标签栏还在")
            Thread.sleep(forTimeInterval: 1)
            if swipes {
                let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.6))
                edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6)))
            } else {
                back.tap()
            }
            XCTAssertTrue(back.waitForNonExistence(timeout: 5), swipes ? "从左边沿滑不回去" : "点返回没有回去")
            XCTAssertTrue(tab("回顾").waitForExistence(timeout: 5), "回到回顾页后标签栏没有回来")
        }
    }

    @MainActor func testReviewShowsWeekAndMemories() {
        openTab("回顾")
        XCTAssertTrue(app.staticTexts["回顾"].waitForExistence(timeout: 10))
        // 这一周的七天。
        XCTAssertTrue(text(containing: "今天").waitForExistence(timeout: 10), "这一周里没有今天")
        // 那年今日的卡片（种子照片“去年今天的咖啡”按跑测试这天往前推一年），卡片上的“+”打开编辑器，取消后回到回顾。
        XCTAssertTrue(button(containing: "去年今天的咖啡").waitForExistence(timeout: 10), "回顾里没有那年今日的卡片")
        tap(hittable(app.buttons.matching(NSPredicate(format: "label == %@", "追加感想"))), "那年今日卡片上的追加感想")
        XCTAssertTrue(editorText.waitForExistence(timeout: 10), "从那年今日打开编辑器失败")
        tap(app.buttons["取消"])
        XCTAssertTrue(editorText.waitForNonExistence(timeout: 10), "取消后编辑器没有关闭")
        XCTAssertTrue(app.staticTexts["回顾"].waitForExistence(timeout: 5))
        assertAlive()
    }

    /// 种子照片里去年有一篇（#咖啡#）：往年的回顾一直列着。打开、一张张翻到分享图、关掉。
    @MainActor func testYearInReviewSwipesThroughAndCloses() {
        openTab("回顾")
        let year = app.buttons["year-\(lastYear)"]
        for _ in 0..<6 where !year.waitForExistence(timeout: 1) { app.swipeUp() }
        tap(year, "\(lastYear) 年的一年回顾")
        let review = app.buttons["yearReviewClose"]
        XCTAssertTrue(review.waitForExistence(timeout: 10), "一年回顾没有打开")
        XCTAssertTrue(text(containing: String(lastYear)).waitForExistence(timeout: 5), "封面上没有年份")

        // 翻到最后一张（分享图）。卡片数随数据变，最多翻十次。
        let share = app.buttons["分享"]
        for _ in 0..<10 where !(share.exists && share.isHittable) {
            app.swipeLeft()
            Thread.sleep(forTimeInterval: 0.6)
        }
        XCTAssertTrue(share.isHittable, "没有翻到分享图")
        assertAlive()

        tap(review, "关闭按钮")
        XCTAssertTrue(review.waitForNonExistence(timeout: 10), "一年回顾没有关掉")
        XCTAssertTrue(year.waitForExistence(timeout: 5), "关掉后没有回到回顾页")
    }

    @MainActor func testAddFromPhotosListsPhotosAndCloses() {
        tap(button(containing: "从照片写日记"))
        // 半屏：只有最近照片横条，没有照片墙；默认只列还没写的。
        // 横条是横向的 ScrollView，在界面树里是 scrollView 不是 other，不限类型找。
        let strip = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "最近照片")).firstMatch
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "还没写日记的照片")).firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(strip.exists, "半屏时没有最近照片横条")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "已写日记的照片")).firstMatch.exists)
        tap(app.buttons["全部"])
        // 展开：横条换成照片墙，入口变成“收起”。
        tap(app.buttons["展开"])
        XCTAssertTrue(app.buttons["收起"].waitForExistence(timeout: 5), "展开后没有“收起”")
        XCTAssertTrue(strip.waitForNonExistence(timeout: 5), "展开后横条和照片墙同时出现")
        // 真实照片库测试造的照片（日期在 2001 年）排在最后；写过日记的种子照片在前几屏。
        let written = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "已写日记的照片")).firstMatch
        for _ in 0..<8 where !written.isHittable { app.swipeUp() }
        XCTAssertTrue(written.waitForExistence(timeout: 5), "“全部”里没有已写日记的照片")
        // 写过的照片点进去是追加。
        written.tap()
        XCTAssertTrue(editorText.waitForExistence(timeout: 10))
        XCTAssertTrue(text(containing: "追加感想").exists, "写过的照片打开的不是追加感想")
        // 取消回来还是展开的照片墙、还是“全部”，还停在刚才那张照片的位置。
        tap(app.buttons["取消"])
        XCTAssertTrue(written.waitForExistence(timeout: 5), "取消后筛选或位置变了")
        // 照片墙的标题区（有“收起”）跟着照片一起滚：照片库里照片多的时候刚才往上划了好几屏，划回顶上再找。
        let collapse = app.buttons["收起"]
        for _ in 0..<12 where !collapse.isHittable { app.swipeDown() }
        XCTAssertTrue(collapse.waitForExistence(timeout: 5), "取消后没有回到照片墙")
        // 收起：回到横条。
        tap(app.buttons["收起"])
        XCTAssertTrue(strip.waitForExistence(timeout: 5), "收起后没有回到横条")
        XCTAssertTrue(app.buttons["展开"].exists)
        tap(app.buttons["关闭"])
        XCTAssertTrue(tab("日记").waitForExistence(timeout: 5))
    }

    /// 地图：平时底下什么都没有；点图上的一枚票，底下递上来它那一处的一张票，点这张票进去（一篇的进这一篇，几篇的进这个地点）。
    @MainActor func testMapPinHandsUpItsTicket() {
        switchJournal(to: "地图")
        let pin = button(containing: "银杏开始黄了")
        XCTAssertTrue(pin.waitForExistence(timeout: 15), "地图上没有今天的日记")
        let ticket = app.descendants(matching: .any).matching(identifier: "map-ticket").firstMatch
        XCTAssertFalse(ticket.waitForExistence(timeout: 2), "没选地方，底下就有票")
        // 地图上票面在上半、下面是地名，点得到的只有票面。模拟器忙的时候第一下会被吞：没出票再点一次。
        for _ in 0..<3 where !ticket.exists {
            pin.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
            _ = ticket.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(ticket.exists, "点了图上的票，底下没有递上来那一处的票")
        tap(ticket, "底下那张票")
        XCTAssertTrue(app.buttons["BackButton"].waitForExistence(timeout: 10), "点底下的票没有进去")
        goToJournalRoot()
        switchJournal(to: "列表")
    }

    /// 地图：左上角平时什么都不放。把地图拖开、票跑出屏幕以后才出一枚“显示全部地点”的纸钮，
    /// 点它回到刚打开时的范围，今天那枚票又点得到，纸钮也收走。
    @MainActor func testMapShowAllBringsBackAllPlaces() {
        switchJournal(to: "地图")
        let pin = button(containing: "银杏开始黄了")
        XCTAssertTrue(pin.waitForExistence(timeout: 15), "地图上没有今天的日记")
        let ticket = app.buttons["显示全部地点"]
        XCTAssertFalse(ticket.waitForExistence(timeout: 2), "票都在屏幕上，左上角就有“显示全部地点”")
        for _ in 0..<4 where pin.exists && pin.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.45)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.45)))
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertFalse(pin.exists && pin.isHittable, "拖了四次，今天的票还在屏幕上")
        tap(ticket, "显示全部地点")
        let deadline = Date.now.addingTimeInterval(10)
        while Date.now < deadline, !(pin.exists && pin.isHittable) { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertTrue(pin.exists && pin.isHittable, "点了“显示全部地点”没有回到全部地点")
        XCTAssertTrue(ticket.waitForNonExistence(timeout: 5), "回到全部地点以后纸钮还在")
        switchJournal(to: "列表")
    }
}

/// 用真实开屏（不带 -uiTesting）：正中一枚印，日记读好了自己离开，不用人点；每次冷启动都一样。
final class LaunchSplashTests: XCTestCase {
    private let language = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]

    @MainActor private func destination(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label IN %@", ["日记", "允许访问照片", "前往“设置”允许访问照片"])).firstMatch
    }

    @MainActor func testSplashLeavesByItself() {
        let app = XCUIApplication()
        app.launchArguments = language
        app.launch()
        XCTAssertTrue(destination(in: app).waitForExistence(timeout: 12), "开屏没有自己离开")
        XCTAssertEqual(app.state, .runningForeground)

        // 再冷启动一次，一样。
        app.terminate()
        app.launch()
        XCTAssertTrue(destination(in: app).waitForExistence(timeout: 12), "第二次打开开屏没有离开")
    }

    /// 开屏盖着的时候底下的界面点不到、旁白也读不到；离开以后才能用。
    @MainActor func testSplashCoversTheAppWhileItStays() {
        let app = XCUIApplication()
        app.launchArguments = language + ["-holdSplash"]
        app.launch()
        XCTAssertFalse(destination(in: app).waitForExistence(timeout: 2), "开屏还在，底下的界面就露出来了")
        XCTAssertTrue(destination(in: app).waitForExistence(timeout: 15), "停够了时间开屏没有离开")
    }
}
