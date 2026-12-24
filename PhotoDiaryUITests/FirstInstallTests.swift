import XCTest

/// 全新安装（照片权限还没问过）后第一次打开：开屏盖章 → 权限页 → 点按钮，这时才弹系统的授权框。
/// 回归：启动时取图缓存就注册了照片库观察者，系统的授权框自己弹出来，压在还没盖章的开屏上。
///
/// 这条测试会把测试模拟器的照片权限重置掉，别的界面测试都依赖已授权：结尾在系统弹框上选“允许完全访问”，
/// 并确认进到了日记页（权限真的恢复了）；中途失败时 tearDown 再补一次。万一还是没恢复，
/// DiaryUITestCase 启动时看到权限页也会自己点按钮授权（见 UITestSupport.swift）。
final class FirstInstallTests: XCTestCase {
    private let language = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
    nonisolated(unsafe) private var app: XCUIApplication!

    @MainActor private var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }
    @MainActor private var permissionButton: XCUIElement { app.buttons["允许访问照片"] }
    @MainActor private var journalTab: XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", "日记")).firstMatch }
    private static let allowTitles = ["允许完全访问", "Allow Full Access", "允许访问所有照片", "Allow Access to All Photos"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        nonisolated(unsafe) let test = self
        MainActor.assumeIsolated { test.restorePhotoAccess() }
    }

    @MainActor func testPhotoPermissionIsAskedOnlyFromThePermissionPage() {
        app = XCUIApplication()
        // 上一次跑失败留下的授权框会一直挂在 SpringBoard 上（App 重启了也不走），先关掉，免得算到这一次头上。
        let leftover = springboard.alerts.firstMatch
        if leftover.waitForExistence(timeout: 1) {
            Self.allowTitles.lazy.map { leftover.buttons[$0].firstMatch }.first { $0.exists }?.tap()
        }
        // 回到“照片权限还没问过”（notDetermined），和全新安装一样。
        app.resetAuthorizationStatus(for: .photos)
        // 不带 -uiTesting：按真实的第一次打开走（放开屏故事、等盖章）。
        app.launchArguments = language + ["-launch.seal.storySeen", "NO"]
        app.launch()

        let entry = app.buttons["launch-enter"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30), "第一次打开没有等盖章")
        // 开屏故事已经放了几秒：启动路径上要是碰了照片库，授权框这时早就弹出来了。
        XCTAssertFalse(springboard.alerts.firstMatch.exists,
                       "还没盖章就弹出了系统弹框：\(springboard.alerts.firstMatch.label)")

        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: entry)
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 10), .completed, "石头的位置点不到")
        entry.press(forDuration: 0.6)

        XCTAssertTrue(permissionButton.waitForExistence(timeout: 20), "盖章后没有进到权限页")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: permissionButton)
        XCTAssertEqual(XCTWaiter().wait(for: [ready], timeout: 10), .completed, "权限页的按钮点不到")
        XCTAssertFalse(springboard.alerts.firstMatch.exists,
                       "还没点“允许访问照片”就弹出了系统弹框：\(springboard.alerts.firstMatch.label)")

        permissionButton.tap()
        let alert = springboard.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 15), "点了“允许访问照片”没有弹出系统的授权框")
        let allow = Self.allowTitles.lazy.map { alert.buttons[$0].firstMatch }.first { $0.exists }
        XCTAssertNotNil(allow, "授权框上没有“允许完全访问”，按钮：\(alert.buttons.allElementsBoundByIndex.map(\.label))")
        allow?.tap()

        // 权限恢复了：进到日记页（别的界面测试都靠这个）。
        XCTAssertTrue(journalTab.waitForExistence(timeout: 30), "允许访问后没有进到日记页")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// 中途失败时把权限恢复：授权框还开着就选“允许完全访问”；停在权限页就点按钮再允许。
    @MainActor private func restorePhotoAccess() {
        guard let app, !journalTab.exists else { return }
        if app.state != .runningForeground {
            app.launchArguments = language + ["-launch.seal.storySeen", "YES"]
            app.launch()
        }
        let alert = springboard.alerts.firstMatch
        if !alert.waitForExistence(timeout: 2) {
            guard permissionButton.waitForExistence(timeout: 15) else { return }
            _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"),
                                                                 object: permissionButton)], timeout: 10)
            permissionButton.tap()
            guard alert.waitForExistence(timeout: 15) else { return }
        }
        Self.allowTitles.lazy.map { alert.buttons[$0].firstMatch }.first { $0.exists }?.tap()
        _ = journalTab.waitForExistence(timeout: 30)
    }
}
