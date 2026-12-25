import XCTest

/// 真的走到每一页，截下按钮自己的那一块数像素：浅色、深色下图标都和底色分得开。
/// 单元测试（ToolbarGlyphTests）排不出来的在这里：从照片添加、标签页的选择模式、全屏看图、一年回顾。
final class GlyphVisibilityTests: DiaryUITestCase {
    @MainActor func testGlyphsStandOutInLight() { walk() }
}

final class DarkGlyphVisibilityTests: DiaryUITestCase {
    override var extraLaunchArguments: [String] { ["-appearance", "dark"] }

    @MainActor func testGlyphsStandOutInDark() { walk() }
}

private extension DiaryUITestCase {
    @MainActor func walk() {
        assertGlyph(button(containing: "更多选项"), "日记的更多")
        tap(app.buttons["从照片写日记"])
        assertGlyph(app.buttons["关闭"], "从照片添加的关闭")
        tap(app.buttons["关闭"])

        revealJournalModes()
        for mode in ["列表", "日历", "照片", "地图"] { assertGlyph(journalModes.buttons[mode], "视图切换的\(mode)", atLeast: 3) }

        tap(button(containing: "更多选项"))
        tap(app.buttons["设置"])
        for name in ["浅色", "深色", "自动"] { assertGlyph(app.buttons[name], "深浅色的\(name)", atLeast: 3) }
        scrollTo(button(containing: "隐藏的说明"))
        tap(button(containing: "隐藏的说明"))
        tap(app.buttons["隐藏“0”，2 张照片"], "常见短说明里的 0")
        let hidden = app.buttons["取消隐藏“0”"]
        XCTAssertTrue(hidden.waitForExistence(timeout: 5))
        assertGlyph(hidden, "行尾的取消隐藏")
        tap(hidden)
        tap(app.buttons["BackButton"])
        tap(app.buttons["完成"], "设置的完成按钮")

        openEntry("银杏开始黄了")
        assertGlyph(app.buttons["编辑"], "详情的编辑")
        assertGlyph(button(containing: "更多选项"), "详情的更多")
        assertGlyph(app.buttons["分享"], "详情的分享")
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "照片")).firstMatch, "详情页顶部的照片")
        assertGlyph(app.buttons["关闭"], "看图的关闭")
        tap(app.buttons["关闭"])
        XCTAssertTrue(app.buttons["追加感想"].waitForExistence(timeout: 10))
        goToJournalRoot()

        tap(button(containing: "更多选项"))
        tap(app.buttons["标签"])
        assertGlyph(app.buttons["选择"], "标签页的选择")
        tap(app.buttons["选择"])
        tap(button(containing: "标签“旅行”"))
        assertGlyph(app.buttons["完成"], "标签页的完成", atLeast: 2.5)
        assertGlyph(app.buttons["改名"], "标签页底部的改名", atLeast: 2.5)
        tap(app.buttons["完成"])
        goToJournalRoot()

        openTab("回顾")
        let year = app.buttons["year-\(Calendar.current.component(.year, from: .now) - 1)"]
        for _ in 0..<6 where !year.waitForExistence(timeout: 1) { app.swipeUp() }
        tap(year, "一年回顾")
        assertGlyph(app.buttons["yearReviewClose"], "一年回顾的关闭")
        tap(app.buttons["yearReviewClose"])
    }

    /// 按钮正中那一块里最亮和最暗的像素的对比度。主题色的图标本来就淡一些，单给下限。
    @MainActor func assertGlyph(_ element: XCUIElement, _ name: String, atLeast limit: Double = 4.5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "找不到：\(name)", file: file, line: line)
        // 等转场走完，截到的才是停下来的样子。
        Thread.sleep(forTimeInterval: 0.8)
        let contrast = Self.contrast(element.screenshot().image)
        // 一页不对也接着走，一次把看不清的都列出来。
        continueAfterFailure = true
        XCTAssertGreaterThan(contrast, limit, "\(name)：图标和底色分不开", file: file, line: line)
        continueAfterFailure = false
        print("GLYPH \(name) \(contrast)")
    }

    static func contrast(_ image: UIImage) -> Double {
        guard let whole = image.cgImage else { return 0 }
        // 只看正中图标那么大的一块：不碰玻璃的亮边和按钮外面的内容。
        let side = Int(22 * image.scale), w = min(side, whole.width), h = min(side, whole.height)
        guard let crop = whole.cropping(to: CGRect(x: (whole.width - w) / 2, y: (whole.height - h) / 2, width: w, height: h)) else { return 0 }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return 0 }
        func linear(_ v: UInt8) -> Double {
            let c = Double(v) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        var low = 1.0, high = 0.0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let l = 0.2126 * linear(bytes[i]) + 0.7152 * linear(bytes[i + 1]) + 0.0722 * linear(bytes[i + 2])
            low = min(low, l)
            high = max(high, l)
        }
        return (high + 0.05) / (low + 0.05)
    }
}
