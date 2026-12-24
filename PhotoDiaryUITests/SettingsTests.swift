import XCTest

/// 设置里的每一项：外观、主题色、语言、一周起始日、晚间提醒、隐藏的说明、导出、重建索引。改完都还原。
final class SettingsTests: DiaryUITestCase {
    @MainActor private func openSettings() {
        tap(button(containing: "更多选项"))
        tap(app.buttons["设置"])
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 10), "设置没有打开")
    }

    @MainActor private func closeSettings() {
        tap(app.buttons["完成"], "设置的完成按钮")
        XCTAssertTrue(app.navigationBars["设置"].waitForNonExistence(timeout: 5))
    }

    /// 外观和主题色：色板默认收起，点“主题色”展开；选色后色板不收起，能连着比较。关掉再开，颜色还在、色板收起。
    @MainActor func testAppearanceAndThemeColor() {
        openSettings()
        tap(app.buttons["深色"], "外观里的深色")
        XCTAssertFalse(app.buttons["胭脂"].exists, "色板默认应该收起")
        tap(button(containing: "主题色"), "主题色那一行")
        tap(app.buttons["胭脂"], timeout: 5, "主题色胭脂")
        XCTAssertTrue(app.buttons["胭脂"].isSelected)
        XCTAssertTrue(app.buttons["湖蓝"].exists, "选色后色板不该收起")
        assertAlive()
        tap(app.buttons["自动"], "外观里的自动")
        tap(app.buttons["湖蓝"])
        XCTAssertTrue(app.buttons["湖蓝"].isSelected)
        closeSettings()

        openSettings()
        XCTAssertFalse(app.buttons["胭脂"].exists, "重新打开设置时色板应该收起")
        XCTAssertTrue(button(containing: "主题色").value as? String == "湖蓝"
                      || text(containing: "湖蓝").exists, "重新打开后主题色不是湖蓝")
        closeSettings()
    }

    /// 印章：选一个预设，返回后那一行的值变了，重启 App 还在；自己的字最多 4 个，多打的截掉。最后换回原印。
    @MainActor func testChooseSealFace() {
        openSettings()
        let row = app.buttons["settings-seal"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "设置里没有“印章”那一行")
        let before = row.value as? String
        tap(row, "印章那一行")
        XCTAssertTrue(app.navigationBars["印章"].waitForExistence(timeout: 5), "没有进印章页")
        XCTAssertTrue(app.buttons["seal-current"].exists, "印章页没有当前的印")
        tap(app.buttons["seal-preset-1"], "预设里的朱文“記”")
        XCTAssertTrue(app.buttons["seal-preset-1"].isSelected, "选中的预设没有选中态")
        XCTAssertFalse(app.textFields["seal-text"].exists, "没选“自己的字”就出现了输入框")
        tap(app.buttons["BackButton"])
        let chosen = row.value as? String
        XCTAssertNotNil(chosen)
        XCTAssertNotEqual(chosen, before, "选了预设，回来那一行的值没变")
        XCTAssertTrue(chosen?.contains("朱文") == true, "那一行的值不是朱文：\(chosen ?? "nil")")
        closeSettings()

        relaunch(with: [])
        openSettings()
        XCTAssertEqual(app.buttons["settings-seal"].value as? String, chosen, "重启后印章没留住")

        // 自己的字：打 5 个字只留 4 个。
        tap(app.buttons["settings-seal"], "印章那一行")
        tap(app.buttons["seal-custom"], "自己的字")
        let field = app.textFields["seal-text"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "选了自己的字没有输入框")
        // 还没打字：印面不动，还是刚才选的朱文“記”。
        XCTAssertTrue((app.buttons["seal-current"].value as? String)?.contains("朱文") == true, "还没打字印就换了")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "键盘没有弹出来")
        // 键盘弹着：正在刻的印、输入框、两个分段选择都在键盘上方，点得到。
        let settled = NSPredicate(format: "isHittable == true")
        for (element, name) in [(field, "输入框"), (app.buttons["seal-current"], "当前的印"),
                                (app.buttons["白文"], "白文"), (app.buttons["方"], "方")] {
            XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: settled, evaluatedWith: element)], timeout: 5), .completed,
                           "键盘弹出后\(name)被挡住了")
        }
        field.typeText("一二三四五")
        let four = NSPredicate(format: "value == %@", "一二三四")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: four, evaluatedWith: field)], timeout: 5), .completed,
                       "印文没有截到 4 个字：\(field.value as? String ?? "nil")")
        // 防抖 300 ms 后刻进去：当前的印读出来是这四个字。
        let current = app.buttons["seal-current"]
        let carved = NSPredicate(format: "value BEGINSWITH %@", "一二三四")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: carved, evaluatedWith: current)], timeout: 5), .completed,
                       "打完字当前的印没有换")

        // 键盘上的“完成”收起键盘，恢复原版式；换回原印，别影响其他测试。
        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "完成后键盘没有收起")
        tap(app.buttons["seal-preset-0"], "预设里的原印")
        tap(app.buttons["BackButton"])
        XCTAssertEqual(app.buttons["settings-seal"].value as? String, "原印", "没有换回原印")
        closeSettings()
    }

    /// 顶上的示例日记进说明格式页：上面是排版，下面是照片说明里的原文。
    @MainActor func testSampleEntryOpensCaptionFormat() {
        openSettings()
        tap(app.buttons["示例日记"], "设置顶上的示例日记")
        XCTAssertTrue(app.navigationBars["说明格式"].waitForExistence(timeout: 5), "示例日记没有打开说明格式")
        XCTAssertTrue(text(containing: "照片中的说明").exists, "说明格式页没有原文")
        XCTAssertTrue(text(containing: "— 2029.11.02").exists, "原文里没有第二段的日期行")
        XCTAssertTrue(text(containing: "3 年后").exists, "排版里没有两段之间隔了多久")
        tap(app.buttons["BackButton"])
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        closeSettings()
    }

    /// App 内切换语言：设置留在原处，整个界面（包括设置自己）立刻换成新语言，切回来也一样。
    @MainActor func testSwitchLanguageAndBack() {
        openSettings()
        tap(button(containing: "界面语言"))
        tap(app.buttons["English"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "切到英文后设置标题没变")
        XCTAssertTrue(app.buttons["Automatic"].exists, "切到英文后外观选项还是旧语言")
        tap(app.buttons["Done"], "英文设置的 Done")
        XCTAssertTrue(tab("Diary").waitForExistence(timeout: 10), "切到英文后标签栏没变")

        tap(button(containing: "More"))
        tap(app.buttons["Settings"])
        tap(button(containing: "Language"))
        tap(app.buttons["简体中文"])
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 10), "切回中文后设置被收起或标题没变")
        XCTAssertTrue(app.buttons["自动"].exists, "切回中文后外观选项还是旧语言")
        closeSettings()
        XCTAssertTrue(tab("日记").exists)
    }

    /// 一周从周日开始：回顾里的本周换成从周日起的七天；改回周一再换回来。
    @MainActor func testWeekStartChangesCalendar() {
        // 只在“从周日起”的这一周里的一天：今天是周日就取明天，否则取上一个周日。
        var sundayFirst = Calendar(identifier: .gregorian)
        sundayFirst.firstWeekday = 1
        let today = Calendar.current.startOfDay(for: .now)
        let isSunday = sundayFirst.component(.weekday, from: today) == 1
        let probe = isSunday ? sundayFirst.date(byAdding: .day, value: 1, to: today)!
                             : sundayFirst.dateInterval(of: .weekOfYear, for: today)!.start
        // 本周那一排的格子以日期开头；“给 12月20日 的照片写日记”这类按钮里也有日期，不算。
        let probeDay = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", shortDate(probe))).firstMatch

        openTab("回顾")
        XCTAssertTrue(app.staticTexts["回顾"].waitForExistence(timeout: 10))
        XCTAssertFalse(probeDay.exists, "一周从周一开始时不该有这一天")

        // 设置在日记页的 ⋯ 菜单里。
        openTab("日记")
        openSettings()
        tap(button(containing: "一周从"))
        tap(app.buttons["周日"])
        closeSettings()
        openTab("回顾")
        XCTAssertTrue(probeDay.waitForExistence(timeout: 10), "改成周日开始后，本周没有换成从周日起的七天")
        openTab("日记")
        switchJournal(to: "日历")
        assertAlive()

        openSettings()
        tap(button(containing: "一周从"))
        tap(app.buttons["周一"])
        closeSettings()
        switchJournal(to: "列表")
        openTab("回顾")
        XCTAssertTrue(probeDay.waitForNonExistence(timeout: 10), "改回周一后本周没有换回来")
    }

    /// 晚间提醒：打开时问通知权限，允许后出现时间；再关掉，不影响别的测试。
    @MainActor func testEveningReminderToggle() {
        openSettings()
        let toggle = app.switches["晚间提醒"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "找不到晚间提醒")
        for _ in 0..<3 where !toggle.isHittable { app.swipeUp() }
        flip(toggle)
        allowNotificationsIfAsked()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 10), "打开提醒后没有出现时间")
        XCTAssertEqual(toggle.value as? String, "1", "允许通知后开关没有打开")
        assertAlive()

        flip(toggle)
        XCTAssertTrue(app.datePickers.firstMatch.waitForNonExistence(timeout: 5), "关掉提醒后时间还在")
        XCTAssertEqual(toggle.value as? String, "0")
        closeSettings()
    }

    /// 点开关本身（点整行的标签部分不会切换）。
    @MainActor private func flip(_ toggle: XCUIElement) {
        let knob = toggle.switches.firstMatch
        (knob.exists ? knob : toggle).tap()
    }

    /// 隐藏一段说明后它不再算日记，取消隐藏后回来。
    /// 种子照片里有两张说明只有“0”的（导入工具留下的那种）：它们在“常见的短说明”里；隐藏后从建议里消失，取消隐藏后回来。
    @MainActor func testHideCaptionAndShowAgain() {
        openSettings()
        scrollTo(button(containing: "隐藏的说明"))
        tap(button(containing: "隐藏的说明"))
        let suggestion = app.buttons["隐藏“0”，2 张照片"]
        tap(suggestion, timeout: 10, "常见短说明里的 0")
        let hidden = app.buttons["取消隐藏“0”"]
        XCTAssertTrue(hidden.waitForExistence(timeout: 5), "隐藏后没有出现在已隐藏里")
        XCTAssertTrue(suggestion.waitForNonExistence(timeout: 5), "隐藏后它们还算日记（还在常见的短说明里）")

        // 已经隐藏的不能再添加一次（大小写、空白不同也算同一条）。
        tap(button(containing: "添加…"))
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "添加弹窗没有出现")
        field.typeText(" 0 ")
        XCTAssertFalse(app.alerts.buttons["隐藏"].isEnabled, "重复的规则还能提交")
        tap(app.alerts.buttons["取消"])

        tap(hidden)
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5), "取消隐藏后它们没有回到日记里")
        XCTAssertFalse(hidden.exists)
        XCTAssertTrue(app.staticTexts["没有隐藏的说明"].waitForExistence(timeout: 5), "一条都没有时“已隐藏”下面是空的")
        assertAlive()
    }

    @MainActor func testExportOpensShareSheet() {
        openSettings()
        // “日记”组行数多，小屏上导出在屏幕外，先滚到它。
        let export = button(containing: "导出全部日记")
        for _ in 0..<4 where !(export.exists && export.isHittable) { app.swipeUp() }
        tap(export)
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 15)
                      || app.navigationBars["UIActivityContentView"].waitForExistence(timeout: 5), "导出没有打开分享面板")
        assertAlive()
    }

    /// 重建索引：重新读整个照片库，日记都还在。
    @MainActor func testRebuildIndex() {
        openSettings()
        let rebuild = button(containing: "重建索引")
        for _ in 0..<5 where !rebuild.isHittable { app.swipeUp() }
        tap(rebuild)
        tap(app.buttons["重新读取整个照片库"])
        XCTAssertTrue(button(containing: "银杏开始黄了").waitForExistence(timeout: 30), "重建索引后日记不见了")
        assertAlive()
    }
}
