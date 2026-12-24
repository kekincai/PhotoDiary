import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 详情、全屏看图、编辑器、从照片添加里能单独算、单独画的部分。
@Suite(.serialized)
@MainActor
struct WritingViewsTests {
    // MARK: 字数

    /// 一个看得见的字符算一个；空白、段尾的标签、写作时间行不算。
    @Test func countsVisibleCharacters() {
        #expect(CaptionFormat.characterCount(in: "") == 0)
        #expect(CaptionFormat.characterCount(in: " \n\t　") == 0)
        #expect(CaptionFormat.characterCount(in: "风很舒服，第一次。") == 9)
        #expect(CaptionFormat.characterCount(in: "さくらが 咲いた") == 7)
        #expect(CaptionFormat.characterCount(in: "a quiet day") == 9)
        // 一个表情由好几个码位拼成，也只算一个。
        #expect(CaptionFormat.characterCount(in: "👨‍👩‍👧 回家") == 3)
    }

    @Test func countSkipsTrailingTagsAndDateLines() {
        #expect(CaptionFormat.characterCount(in: "风很舒服 #旅行# #京都#") == 4)
        #expect(CaptionFormat.characterCount(in: "#旅行#") == 0)
        // 写在句子中间的标签是句子的一部分；还没闭合的也先算着。
        #expect(CaptionFormat.characterCount(in: "在 #京都# 看苔藓") == 8)
        #expect(CaptionFormat.characterCount(in: "苔藓 #京") == 4)
        // 编辑整条说明：几段加起来，不算日期行。
        #expect(CaptionFormat.characterCount(in: "风很舒服 #旅行#\n— 2026.10.31\n\n还是喜欢\n— 2029.11.02") == 8)
    }

    @Test func countAppearsFromThirty() {
        #expect(EditorView.shownCount(for: "") == nil)
        #expect(EditorView.shownCount(for: String(repeating: "字", count: 29)) == nil)
        #expect(EditorView.shownCount(for: String(repeating: "字", count: 29) + " #旅行#\n") == nil)
        #expect(EditorView.shownCount(for: String(repeating: "字", count: 30)) == 30)
        #expect(EditorView.shownCount(for: String(repeating: "字", count: 128)) == 128)
    }

    // MARK: 编辑器的四种模式

    @Test func editorHeadingTellsTheFourModesApart() {
        #expect(EditorHeading(mode: .new, hasEntry: false) == .new)
        #expect(EditorHeading(mode: .new, hasEntry: true) == .backfill)
        #expect(EditorHeading(mode: .append, hasEntry: true) == .append)
        #expect(EditorHeading(mode: .edit, hasEntry: true) == .edit)
        #expect(EditorHeading.allCases.map(\.glyph) == ["plus", "calendar", "append", "edit"])
        #expect(Set(EditorHeading.allCases.map(\.title)).count == 4)
    }

    /// 顶栏里的小图标真的画出来了：副标题左边那一小块里有图标的像素，和字一行高。
    /// 导航栏里 `Image("glyph.xxx")` 是一块空白，编译不报错。
    @Test func editorHeadingDrawsItsGlyph() async throws {
        for heading in EditorHeading.allCases {
            let page = NavigationStack {
                Color.white
                    .toolbar { ToolbarItem(placement: .principal) { EditorTitle(day: DayStamp(date(2026, 10, 31)), heading: heading) } }
                    .navigationBarTitleDisplayMode(.inline)
            }
            let host = try await Host(page, settle: .milliseconds(500))
            defer { host.close() }
            let title = try #require(host.title, "\(heading)：没有导航栏标题")
            // 上半是日期，下半是副标题。
            let row = CGRect(x: title.minX, y: title.minY + title.height * 0.6, width: title.width, height: title.height * 0.4)
            let shot = host.shot()
            let subtitle = try #require(shot.bounds(in: row) { r, _, _ in r < 190 }, "\(heading)：副标题没画出来")
            // 字有多宽是算得出来的：右边这么宽是字，再往左就是图标。
            let font = UIFont.systemFont(ofSize: 12, weight: .medium)
            let words = (heading.title as NSString).size(withAttributes: [.font: font]).width
            let left = CGRect(x: title.minX, y: row.minY, width: subtitle.maxX - words - 1 - title.minX, height: row.height)
            let glyph = try #require(shot.bounds(in: left) { r, _, _ in r < 190 }, "\(heading)：副标题前面没有图标")
            #expect(glyph.width > 5 && glyph.height > 7 && glyph.height < 15, "\(heading)：图标大小不对 \(glyph)")
            // meta 色，不是黑的。
            #expect(shot.darkest(in: left).r > 90, "\(heading)：图标不是 meta 色")
            // 图标和字的中线差不多齐，没有掉下去或飘上来。
            let text = try #require(shot.bounds(in: CGRect(x: left.maxX, y: row.minY, width: words + 2, height: row.height)) { r, _, _ in r < 190 })
            #expect(abs(glyph.midY - text.midY) < 1.5, "\(heading)：图标和字不在一行 \(glyph) \(text)")
        }
    }

    /// 写了字，完成按钮是主题色实心，里面的 ✓ 是白的；没写字时不是实心的主题色，✓ 不跟着变白。
    @Test func doneCheckmarkIsWhiteOnBrand() async throws {
        let library = FakeLibrary()
        library.seed("a", caption: "风很舒服\n— 2026.10.31", date: date(2026, 10, 31))
        let store = await startedStore(library)
        for seed in ["写了字", nil] {
            let host = try await Host(NavigationStack { EditorView(assetID: "a", mode: .append, existingCaption: "风很舒服", seed: seed) { _ in } }
                .environment(store).environment(Router()).environment(Intelligence())
                .environment(\.brand, Color(hex: "#2F6690")).environment(\.locale, AppLanguage.current.locale))
            defer { host.close() }
            // 取消在前，完成在后。
            #expect(host.barButtons.count == 2)
            let done = try #require(host.barButtons.last)
            let inside = CGRect(x: done.midX - 11, y: done.midY - 11, width: 22, height: 22)
            let shot = host.shot()
            let blue = shot.pixels(in: inside) { r, _, b in b > r + 60 }.count
            let white = shot.pixels(in: inside) { r, g, b in r > 220 && g > 220 && b > 220 }.count
            let dark = shot.pixels(in: inside) { r, g, b in r < 40 && g < 50 && b < 70 }.count
            if seed != nil {
                #expect(blue > 1000, "写了字，按钮不是主题色实心的（\(blue)）")
                #expect(white > 200, "主题色按钮上没有白色的 ✓（\(white)）")
                #expect(dark == 0, "主题色按钮上的 ✓ 还是墨色（\(dark)）")
            } else {
                #expect(blue < 1000, "没写字，按钮已经是实心的（\(blue)）")
            }
        }
    }

    // MARK: 全屏看图读不出来

    private static let dot = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }

    /// 一次都没给图就结束：算没读出来；点一下重试，这回来了就显示。
    @Test func fullPhotoFailsThenRetries() async {
        var loads = 0
        let photo = FullPhoto { _ in
            loads += 1
            let arrives = loads > 2
            return AsyncStream { if arrives { $0.yield(Self.dot) }; $0.finish() }
        }
        #expect(!photo.failed)
        await photo.load("a")
        #expect(photo.failed && photo.image == nil && photo.failures == 1)

        photo.retry()
        #expect(!photo.failed, "重试时要先回到转圈")
        #expect(photo.attempt == 1)
        // 转着的时候再点不叠。
        photo.retry()
        #expect(photo.attempt == 1)

        await photo.load("a")
        #expect(photo.failed && photo.failures == 2)
        photo.retry()
        await photo.load("a")
        #expect(!photo.failed && photo.image != nil && photo.failures == 2)
    }

    /// 图还没来就关掉了：不算没读出来，不震。
    @Test func closingWhileLoadingIsNotAFailure() async {
        let photo = FullPhoto { _ in AsyncStream { _ in } }
        let task = Task { await photo.load("a") }
        try? await Task.sleep(for: .milliseconds(20))
        task.cancel()
        await task.value
        #expect(!photo.failed && photo.failures == 0)
    }

    /// 照片库里没有这张：黑底上是白色的图标和一句话，不是一直转着的圈。
    @Test func missingPhotoShowsFailure() async throws {
        let host = try await Host(PhotoViewer(id: "没有这张").environment(\.locale, AppLanguage.current.locale))
        defer { host.close() }
        let area = host.window.bounds.insetBy(dx: 40, dy: 200)
        let white = try #require(host.shot().bounds(in: area) { r, _, _ in r > 200 }, "什么都没画")
        // 转圈只有 34 宽；图标加一句话宽得多。
        #expect(white.width > 100, "没有出现“没能读出这张照片”（\(white)）")
        #expect(abs(white.midX - host.safeMidX) < 3)
    }

    // MARK: 资源和文字

    @Test func glyphsAndStringsExist() throws {
        for name in ["plus", "calendar", "append", "edit", "hashtag", "people", "live", "empty.photo", "camera", "album", "photos", "collapse"] {
            #expect(UIImage(named: "glyph.\(name)") != nil, "glyph.\(name)")
        }
        for language in ["en", "ja"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in ["没能读出这张照片", "重试", "%lld 个字"] {
                #expect(bundle.localizedString(forKey: key, value: "缺", table: nil) != "缺", "\(language)：\(key)")
            }
        }
        let path = try #require(Bundle.main.path(forResource: "en", ofType: "lproj"))
        let english = try #require(Bundle(path: path)), locale = Locale(identifier: "en")
        #expect(String(localized: "\(1) 个字", bundle: english, locale: locale) == "1 character")
        #expect(String(localized: "\(30) 个字", bundle: english, locale: locale) == "30 characters")
    }
}
