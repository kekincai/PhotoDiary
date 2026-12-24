import Testing
import Foundation
@testable import PhotoDiary

struct CaptionFormatTests {
    let sample = """
    风很舒服，第一次用新镜头拍日落 #旅行# #镜头测试#
    — 2026.10.31

    三年后再看，还是喜欢这张
    — 2029.11.02
    """

    @Test func parsesSegmentsAndDates() {
        let parsed = CaptionFormat.parse(sample)
        #expect(parsed.segments.count == 2)
        #expect(parsed.segments[0].date == DayStamp(year: 2026, month: 10, day: 31))
        #expect(parsed.segments[1].text == "三年后再看，还是喜欢这张")
        #expect(parsed.tags == ["旅行", "镜头测试"])
        #expect(parsed.segments.contains { $0.date != nil })
    }

    @Test func externalCaptionHasNoDate() {
        let parsed = CaptionFormat.parse("Sunset at Kamakura beach")
        #expect(parsed.segments.count == 1)
        #expect(parsed.segments[0].date == nil)
        #expect(!parsed.segments.contains { $0.date != nil })
    }

    @Test func malformedDateLineIsBodyText() {
        let parsed = CaptionFormat.parse("今天\n— 2026.13.40")
        #expect(parsed.segments.count == 1)
        #expect(parsed.segments[0].text == "今天\n— 2026.13.40")
        #expect(parsed.segments[0].date == nil)
    }

    @Test func tagRules() {
        #expect(CaptionFormat.tags(in: "和＃朋友＃去看#展览#") == ["朋友", "展览"])
        #expect(CaptionFormat.tags(in: "单个 # 不是标签") == [])
        #expect(CaptionFormat.tags(in: "我有#3 个苹果 #旅行#") == ["旅行"])
        #expect(CaptionFormat.tags(in: "#" + String(repeating: "长", count: 21) + "#") == [])
        #expect(CaptionFormat.tags(in: "#a\nb#") == [])
    }

    @Test func appendAddsDateLineAndBlankLine() {
        let day = DayStamp(year: 2026, month: 10, day: 31)!
        #expect(CaptionFormat.appending("第一次 ＃旅行＃", to: nil, on: day) == "第一次 #旅行#\n— 2026.10.31")
        let two = CaptionFormat.appending("再看", to: "第一次\n— 2026.10.20\n", on: day)
        #expect(two == "第一次\n— 2026.10.20\n\n再看\n— 2026.10.31")
    }

    @Test func finalizeEdit() {
        let day = DayStamp(year: 2026, month: 10, day: 31)!
        #expect(CaptionFormat.finalizingEdit("Sunset", on: day) == "Sunset\n— 2026.10.31")
        #expect(CaptionFormat.finalizingEdit("a\n— 2026.10.20", on: day) == "a\n— 2026.10.20")
        #expect(CaptionFormat.finalizingEdit("  \n ", on: day) == nil)
    }

    /// 整篇编辑时光标落在哪：最后一行是写作时间行，就落在它前面的正文末尾，不落在时间行后面。
    @Test func writingContinuesBeforeTheTrailingDateLine() {
        let caption = "江之岛的海。 #旅行#\n— 2026.10.24"
        let offset = CaptionFormat.writingOffset(in: caption)
        #expect((caption as NSString).substring(to: offset) == "江之岛的海。 #旅行#")
        // 时间行后面多出来的空行不算
        #expect(CaptionFormat.writingOffset(in: caption + "\n\n") == offset)
        // 两段：落在第二段正文末尾
        let two = "第一次\n— 2026.10.20\n\n再看\n— 2026.10.31"
        #expect((two as NSString).substring(to: CaptionFormat.writingOffset(in: two)) == "第一次\n— 2026.10.20\n\n再看")
        // 没有时间行（新写、追加、草稿）：全文末尾，写到一半的空格也留着
        #expect(CaptionFormat.writingOffset(in: "写到一半 ") == 5)
        #expect(CaptionFormat.writingOffset(in: "") == 0)
        // 只有一行时间行，没有正文可接：全文末尾
        #expect(CaptionFormat.writingOffset(in: "— 2026.10.24") == 12)
    }

    /// 采纳建议的标签：整篇编辑时接在时间行前面，这一段的日期还在。
    @Test func adoptedTagStaysOutOfTheDateLine() {
        let edited = CaptionFormat.adoptingTag("日常", in: "江之岛的海。 #旅行#\n— 2026.10.24")
        #expect(edited.text == "江之岛的海。 #旅行# #日常#\n— 2026.10.24")
        #expect((edited.text as NSString).substring(to: edited.caret) == "江之岛的海。 #旅行# #日常#")
        let parsed = CaptionFormat.parse(edited.text)
        #expect(parsed.segments.map(\.date) == [DayStamp(year: 2026, month: 10, day: 24)])
        #expect(parsed.tags == ["旅行", "日常"])
        // 新写、追加：和以前一样接在末尾，后面留一个空格
        let fresh = CaptionFormat.adoptingTag("日常", in: "今天的云 ")
        #expect(fresh.text == "今天的云 #日常# ")
        #expect(fresh.caret == (fresh.text as NSString).length)
        #expect(CaptionFormat.adoptingTag("日常", in: "").text == "#日常# ")
    }

    @Test func titleSplit() {
        let s = CaptionFormat.splitTitle("和朋友去看展，出口那面墙的颜色一直记得。墙是一种说不上来的绿。")
        #expect(s.title == "和朋友去看展，出口那面墙的颜色一直记得。")
        #expect(s.rest == "墙是一种说不上来的绿。")
        #expect(CaptionFormat.splitTitle("没有标点").title == "没有标点")
    }

    @Test func trailingTagsAreHiddenForDisplay() {
        #expect(CaptionFormat.strippingTrailingTags("风很舒服 #旅行# #镜头测试#") == "风很舒服")
        #expect(CaptionFormat.strippingTrailingTags("和#朋友#吃饭") == "和#朋友#吃饭")
    }

    @Test func renameAndMerge() {
        #expect(CaptionFormat.renamingTag("朋友", to: "好友", in: "和#朋友#吃饭 #朋友#") == "和#好友#吃饭")
        #expect(CaptionFormat.renamingTag("朋友", to: "日常", in: "吃饭 #日常# #朋友#") == "吃饭 #日常#")
        #expect(CaptionFormat.isValidTagName("旅行"))
        #expect(!CaptionFormat.isValidTagName(" 旅行"))
    }

    @Test func addingTagGoesBeforeDateLine() {
        #expect(CaptionFormat.addingTag("散步", to: "今天走了很远\n— 2026.10.31") == "今天走了很远 #散步#\n— 2026.10.31")
        #expect(CaptionFormat.addingTag("散步", to: sample) == sample.replacingOccurrences(of: "喜欢这张", with: "喜欢这张 #散步#"))
        #expect(CaptionFormat.addingTag("散步", to: "没有日期行 ") == "没有日期行 #散步#")
        #expect(CaptionFormat.addingTag("散步", to: "风很舒服 #旅行#\n— 2026.10.31") == "风很舒服 #旅行# #散步#\n— 2026.10.31")
        #expect(CaptionFormat.addingTag("旅行", to: "风很舒服 #旅行#") == "风很舒服 #旅行#")
        #expect(CaptionFormat.addingTag(" 坏名字", to: "风很舒服") == "风很舒服")
        #expect(CaptionFormat.addingTag("散步", to: "") == "#散步#")
        #expect(CaptionFormat.tags(in: CaptionFormat.addingTag("散步", to: sample)) == ["旅行", "镜头测试", "散步"])
    }

    @Test func cameraBoilerplateIsIgnored() {
        for s in ["FUJIFILM DIGITAL CAMERA GFX100RF", "OLYMPUS DIGITAL CAMERA", "SONY DSC", "LEICA CAMERA AG",
                  "RICOH GR III", "SAMSUNG CAMERA PICTURES", "  Default  ", "KONICA MINOLTA DIGITAL CAMERA"] {
            #expect(CaptionFormat.isCameraBoilerplate(s), "\(s)")
        }
        for s in ["Fujifilm X100 test shot in Kyoto", "第一次用 FUJIFILM 拍日落", "SONY DSC\n今天很冷",
                  "Kamakura, Japan. Shot on Fujifilm X-T5", "LOVE"] {
            #expect(!CaptionFormat.isCameraBoilerplate(s), "\(s)")
        }
    }

    @Test func writingOverwritesCameraBoilerplate() {
        let day = DayStamp(year: 2026, month: 10, day: 31)!
        #expect(CaptionFormat.appending("夕阳", to: "FUJIFILM DIGITAL CAMERA GFX100RF", on: day) == "夕阳\n— 2026.10.31")
    }

    @Test func entryDisplay() {
        let entry = DiaryEntry(id: "1", caption: sample, keywords: [], creationDate: nil, latitude: nil,
                               longitude: nil, mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3)
        #expect(entry.title == "风很舒服，第一次用新镜头拍日落")
        #expect(entry.preview == "三年后再看，还是喜欢这张")
        #expect(entry.tagLine == "#旅行#  #镜头测试#")
    }

    @Test func hiddenCaptionsMatchExactlyAndGetOverwritten() {
        let defaults = isolatedDefaults()
        defaults.set(["0", " IMG "], forKey: CaptionFilter.defaultsKey)
        let hides = CaptionFilter.matcher(defaults: defaults)
        #expect(hides("0"))
        #expect(hides(" 0\n"))
        #expect(hides("img"))
        #expect(!hides("10"))
        #expect(!hides("0 号线"))
        let day = DayStamp(year: 2026, month: 10, day: 31)!
        #expect(CaptionFormat.appending("夕阳", to: "0", on: day, hidden: hides) == "夕阳\n— 2026.10.31")
    }

    @Test func timeZoneChangesPhotoDay() {
        var entry = DiaryEntry(id: "1", caption: sample, keywords: [], creationDate: Date(timeIntervalSince1970: 1_792_000_000),
                               latitude: nil, longitude: nil, mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3)
        #expect(entry.title == "风很舒服，第一次用新镜头拍日落")
        #expect(entry.tags == ["旅行", "镜头测试"])

        // 时区变了，照片日期跟着变。
        entry.timeZoneID = "Pacific/Kiritimati"
        let kiritimati = entry.day
        entry.timeZoneID = "Pacific/Pago_Pago"
        #expect(entry.day != kiritimati)
    }
}
