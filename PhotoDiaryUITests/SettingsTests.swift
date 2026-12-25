import XCTest

/// 设置里的每一项：外观、主题色、印章、语言、晚间提醒、隐藏的说明、说明格式、导出、重建索引；和一周从哪天开始跟系统走。改完都还原。
final class SettingsTests: DiaryUITestCase {
    @MainActor private func closeSettings() {
        tap(app.buttons["完成"], "设置的完成按钮")
        XCTAssertTrue(app.navigationBars["设置"].waitForNonExistence(timeout: 5))
    }

    /// 外观和主题色：一版小邮票默认收起，点“主题色”展开；选色后不收起，能连着比较。关掉再开，颜色还在、票收起。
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

    /// 深浅色三段（图标加名字）：点哪段选中哪段。
    @MainActor func testAppearanceSegments() {
        openSettings()
        for name in ["浅色", "深色", "自动"] {
            tap(app.buttons[name], "外观里的\(name)")
            XCTAssertTrue(app.buttons[name].isSelected, "点了\(name)没有选中")
            for other in ["浅色", "深色", "自动"] where other != name {
                XCTAssertFalse(app.buttons[other].isSelected, "选了\(name)，\(other)还亮着")
            }
        }
        closeSettings()
    }

    /// 说明格式页的“拷贝”：点了变成“已拷贝”，过一会儿变回来。
    @MainActor func testCopyCaptionFormat() {
        openSettings()
        openCaptionFormat()
        let copy = app.buttons["拷贝"]
        for _ in 0..<4 where !(copy.exists && copy.isHittable) { app.swipeUp() }
        tap(copy, "原文下面的拷贝")
        XCTAssertTrue(app.buttons["已拷贝"].waitForExistence(timeout: 3), "点了拷贝按钮没有变")
        XCTAssertTrue(copy.waitForExistence(timeout: 10), "“已拷贝”没有变回来")
        assertAlive()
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

        // 清除键清空输入框，印先不动；再写回来。
        tap(app.buttons["清除"], "印文的清除键")
        XCTAssertTrue(app.buttons["清除"].waitForNonExistence(timeout: 5), "清空后清除键还在")
        XCTAssertTrue((current.value as? String)?.hasPrefix("一二三四") == true, "清空输入框后印换了")
        field.typeText("山")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: NSPredicate(format: "value BEGINSWITH %@", "山"), evaluatedWith: current)], timeout: 5),
                       .completed, "清空后再写，印没有换")

        // 键盘上的“完成”收起键盘，恢复原版式；换回原印，别影响其他测试。
        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "完成后键盘没有收起")
        tap(app.buttons["seal-preset-0"], "预设里的原印")
        tap(app.buttons["BackButton"])
        XCTAssertEqual(app.buttons["settings-seal"].value as? String, "原印", "没有换回原印")
        closeSettings()
    }

    /// 从信箱窗口的“说明格式”进去。
    @MainActor private func openCaptionFormat() {
        scrollTo(button(containing: "说明格式"))
        tap(button(containing: "说明格式"), "说明格式那一行")
        XCTAssertTrue(app.navigationBars["说明格式"].waitForExistence(timeout: 5), "说明格式页没有打开")
    }

    /// 说明格式页：上面是排版，下面是照片说明里的原文。设置顶上的样张只是给人看的，不在旁白里、不能点。
    @MainActor func testCaptionFormatPage() {
        openSettings()
        XCTAssertFalse(app.buttons["示例日记"].exists)
        for name in ["邮票", "收寄"] { XCTAssertTrue(app.staticTexts[name].exists, "没有“\(name)”这个窗口") }
        openCaptionFormat()
        XCTAssertTrue(text(containing: "照片中的说明").exists, "说明格式页没有原文")
        XCTAssertTrue(text(containing: "— 2029.11.02").exists, "原文里没有第二段的日期行")
        XCTAssertTrue(text(containing: "3 年后").exists, "排版里没有两段之间隔了多久")
        XCTAssertTrue(text(containing: "标签“旅行”").exists, "排版里的标签不是荷札")
        XCTAssertTrue(text(containing: "#旅行#").exists, "原文里没有“#旅行#”")
        tap(app.buttons["BackButton"])
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        closeSettings()
    }

    /// App 内切换语言：设置留在原处，整个界面（包括设置自己）立刻换成新语言，切回来也一样。
    @MainActor func testSwitchLanguageAndBack() {
        openSettings()
        // 点开在行下展开，再点收起。
        XCTAssertFalse(app.buttons["English"].exists, "语言的选项默认应该收起")
        tap(button(containing: "界面语言"))
        XCTAssertTrue(app.buttons["English"].waitForExistence(timeout: 5), "点了界面语言没有展开")
        XCTAssertTrue(app.buttons["跟随系统"].isSelected)
        tap(button(containing: "界面语言"))
        XCTAssertTrue(app.buttons["English"].waitForNonExistence(timeout: 5), "再点没有收起")
        tap(button(containing: "界面语言"))
        tap(app.buttons["English"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "切到英文后设置标题没变")
        XCTAssertTrue(app.buttons["Automatic"].exists, "切到英文后外观选项还是旧语言")
        tap(app.buttons["Done"], "英文设置的 Done")
        // 关掉设置停在回顾页：标签栏展开着是 Diary，收起着是 Expand tab bar。
        let bar = app.buttons.matching(NSPredicate(format: "label == %@ OR label CONTAINS %@", "Diary", "Expand tab bar")).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "切到英文后标签栏没变")

        openSettings(tab: "Look Back", door: "Appearance, seal, reminder", title: "Settings")
        tap(button(containing: "Language"))
        tap(app.buttons["简体中文"])
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 10), "切回中文后设置被收起或标题没变")
        XCTAssertTrue(app.buttons["自动"].exists, "切回中文后外观选项还是旧语言")
        closeSettings()
        // 停在回顾页底下，标签栏收起着：展开回到日记，标签是中文的。
        openTab("日记")
        XCTAssertTrue(currentTab("日记").waitForExistence(timeout: 5), "切回中文后标签栏没变")
    }

    /// 一周从哪天开始跟系统走：系统设置里的“每周第一天”是周日就从周日起，是周一就从周一起。App 的设置里没有这一项。
    /// 模拟器会带上这台 Mac 的那一项，所以用启动参数写明，不靠地区。
    @MainActor func testWeekStartFollowsTheSystem() {
        // 只在“从周日起”的这一周里的一天：今天是周日就取明天，否则取上一个周日。
        var sundayFirst = Calendar(identifier: .gregorian)
        sundayFirst.firstWeekday = 1
        let today = Calendar.current.startOfDay(for: .now)
        let isSunday = sundayFirst.component(.weekday, from: today) == 1
        let probe = isSunday ? sundayFirst.date(byAdding: .day, value: 1, to: today)!
                             : sundayFirst.dateInterval(of: .weekOfYear, for: today)!.start
        // 本周那一排的格子以日期开头；“给 12月20日 的照片写日记”这类按钮里也有日期，不算。
        // 没写的照片角上也写着日期（种子照片里有一张 5 天前的，周五跑正好是上个周日），是文字，不算。
        let probeDay = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ AND elementType != %d", shortDate(probe), XCUIElement.ElementType.staticText.rawValue)).firstMatch

        relaunch(with: ["-AppleFirstWeekday", "<dict><key>gregorian</key><integer>1</integer></dict>"])
        openTab("回顾")
        XCTAssertTrue(probeDay.waitForExistence(timeout: 10), "系统说从周日起，本周没有从周日开始")
        openTab("日记")
        openSettings()
        XCTAssertFalse(app.buttons["周日"].exists, "设置里还有一周从哪天开始")
        closeSettings()

        relaunch(with: ["-AppleFirstWeekday", "<dict><key>gregorian</key><integer>2</integer></dict>"])
        openTab("回顾")
        XCTAssertTrue(app.staticTexts["回顾"].waitForExistence(timeout: 10))
        XCTAssertTrue(probeDay.waitForNonExistence(timeout: 10), "系统说从周一起，本周没有从周一开始")
        openTab("日记")
        switchJournal(to: "日历")
        assertAlive()
        switchJournal(to: "列表")
    }

    /// 晚间提醒：打开时问通知权限，允许后出现时间；再关掉，不影响别的测试。
    @MainActor func testEveningReminderToggle() {
        openSettings()
        let toggle = app.switches["晚间提醒"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "找不到晚间提醒")
        for _ in 0..<3 where !toggle.isHittable { app.swipeUp() }
        flip(toggle)
        // 设置刚弹出来时模拟器偶尔吞掉紧接着的点按：开关没动就再点一次。
        let on = NSPredicate(format: "value == '1'")
        if XCTWaiter.wait(for: [expectation(for: on, evaluatedWith: toggle)], timeout: 3) != .completed { flip(toggle) }
        let time = app.buttons["reminder-time"]
        // 机器忙的时候系统的弹窗出来得慢。
        for _ in 0..<3 where !time.exists { allowNotificationsIfAsked() }
        XCTAssertTrue(time.waitForExistence(timeout: 10), "打开提醒后没有出现时间")
        XCTAssertEqual(toggle.value as? String, "1", "允许通知后开关没有打开")
        XCTAssertEqual(toggle.elementType, .switch)

        // 点开时间那一行：两列滚轮。滑一下时那一列，停稳后上面的时间跟着变；再点收起。
        let before = time.value as? String
        let hour = app.descendants(matching: .any)["reminder-hour"], minute = app.descendants(matching: .any)["reminder-minute"]
        XCTAssertFalse(hour.exists, "滚轮默认应该收起")
        tap(time, "提醒时间那一行")
        XCTAssertTrue(hour.waitForExistence(timeout: 5), "点了提醒时间没有展开滚轮")
        for _ in 0..<3 where !hour.isHittable { app.swipeUp() }
        XCTAssertEqual("\(hour.value ?? ""):\(minute.value ?? "")", before, "滚轮没有停在现在的时间上")
        hour.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: hour.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        let moved = NSPredicate(format: "value != %@", before ?? "")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: moved, evaluatedWith: time)], timeout: 5), .completed, "滑了时的滚轮，时间没变")
        XCTAssertEqual("\(hour.value ?? ""):\(minute.value ?? "")", time.value as? String)
        tap(time, "提醒时间那一行")
        XCTAssertTrue(hour.waitForNonExistence(timeout: 5), "再点没有收起滚轮")
        assertAlive()

        flip(toggle)
        XCTAssertTrue(time.waitForNonExistence(timeout: 5), "关掉提醒后时间还在")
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
        let field = app.textFields["caption-draft"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "点了添加没有变成输入框")
        let submit = app.buttons.matching(NSPredicate(format: "label == %@", "隐藏")).firstMatch
        XCTAssertFalse(submit.isEnabled, "没写字就能提交")
        field.typeText(" 0 ")
        XCTAssertFalse(submit.isEnabled, "重复的规则还能提交")
        // 清除键：有字才有，点了清空。
        tap(app.buttons["清除"], "输入框的清除键")
        XCTAssertTrue(app.buttons["清除"].waitForNonExistence(timeout: 5), "清空后清除键还在")

        // 写一条新的，加进去；行尾的乂再去掉它。
        field.typeText("测试用的说明")
        tap(submit, "输入框旁边的隐藏")
        let added = app.buttons["取消隐藏“测试用的说明”"]
        XCTAssertTrue(added.waitForExistence(timeout: 5), "写的规则没有加进去")
        XCTAssertTrue(button(containing: "添加…").waitForExistence(timeout: 5), "加完没有变回添加")
        tap(added)
        XCTAssertTrue(added.waitForNonExistence(timeout: 5))

        tap(hidden, "行尾的乂")
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5), "取消隐藏后它们没有回到日记里")
        XCTAssertFalse(hidden.exists)
        XCTAssertTrue(app.staticTexts["没有隐藏的说明"].waitForExistence(timeout: 5), "一条都没有时“已隐藏”下面是空的")
        assertAlive()
    }

    @MainActor func testExportOpensShareSheet() {
        openSettings()
        // 上面几个窗口行数多，小屏上导出在屏幕外，先滚到它。
        let export = button(containing: "导出全部日记")
        for _ in 0..<4 where !(export.exists && export.isHittable) { app.swipeUp() }
        tap(export)
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 15)
                      || app.navigationBars["UIActivityContentView"].waitForExistence(timeout: 5), "导出没有打开分享面板")
        assertAlive()
    }

    /// 重建索引平时不出现，出过错才有（测试里用参数叫出来）：重新读整个照片库，日记都还在。
    @MainActor func testRebuildIndex() {
        openSettings()
        scrollTo(button(containing: "导出诊断日志"))
        XCTAssertFalse(button(containing: "重建索引").exists, "没出过错，不该列出重建索引")
        XCTAssertFalse(button(containing: "Apple Watch").exists, "没配手表，不该有手表那一行")
        relaunch(with: ["-showRebuildIndex"])
        openSettings()
        let rebuild = button(containing: "重建索引")
        for _ in 0..<5 where !rebuild.isHittable { app.swipeUp() }
        // 取消：便笺盖在设置上面，收起后设置还开着。
        tap(rebuild)
        XCTAssertTrue(note.waitForExistence(timeout: 5), "没有问要不要重建")
        tap(note.buttons["取消"])
        XCTAssertTrue(note.waitForNonExistence(timeout: 5), "取消后便笺没有收起")
        XCTAssertTrue(rebuild.exists, "取消后设置被关掉了")
        tap(rebuild)
        tap(note.buttons["重新读取整个照片库"])
        // 设置是从回顾页进的：回到日记列表看。
        if app.navigationBars["设置"].waitForExistence(timeout: 3) { closeSettings() }
        goToJournalRoot()
        XCTAssertTrue(button(containing: "银杏开始黄了").waitForExistence(timeout: 30), "重建索引后日记不见了")
        assertAlive()
    }
}
