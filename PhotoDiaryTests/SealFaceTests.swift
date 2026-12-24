import SealKit
import Testing
import CoreGraphics
import CoreText
import Foundation
@testable import PhotoDiary

/// 印面：清理、排字、按印面出的印蜕、存取。
@Suite(.serialized)
nonisolated struct SealFaceTests {
    @Test func codableRoundTrip() throws {
        for face in SealFace.presets + [SealFace(text: "林深处", cut: .red, shape: .round)] {
            let data = try JSONEncoder().encode(face)
            #expect(try JSONDecoder().decode(SealFace.self, from: data) == face)
        }
    }

    @Test func textIsCleanedAndCappedAtFourCharacters() throws {
        #expect(SealFace(text: " 一期 一会 ").text == "一期一会")
        #expect(SealFace(text: "一期一会好").text == "一期一会")
        // 按字素算：带变体选择符的字和组合字符都是一个。
        #expect(SealFace(text: "e\u{301}e\u{301}e\u{301}e\u{301}e\u{301}").characters.count == 4)
        #expect(SealFace(text: "  \n") == .original)
        #expect(SealFace(text: "", cut: .red, shape: .round) == .original)
        #expect(SealFace.original.cut == .white && SealFace.original.shape == .square)
        // 解码也清理。
        let raw = Data(#"{"text":"  一二三四五 ","cut":"red","shape":"square"}"#.utf8)
        #expect(try JSONDecoder().decode(SealFace.self, from: raw).text == "一二三四")
    }

    /// 没有汉字、假名、谚文的印文横排读：1–3 个排一行，4 个 2×2 从左到右、从上到下。含一个汉字就按姓名印读法。
    @Test func latinTextReadsHorizontally() {
        #expect(SealFace(text: "KC").readsHorizontally)
        #expect(SealFace(text: "2026").readsHorizontally)
        #expect(!SealFace(text: "K記").readsHorizontally)
        #expect(!SealFace(text: "ゆき").readsHorizontally)
        #expect(!SealFace(text: "봄").readsHorizontally)

        let kc = SealFace(text: "KC").cells()
        #expect(kc.count == 2)
        #expect(kc[0].rect.maxX <= kc[1].rect.minX + 0.001, "K 在左、C 在右")
        #expect(abs(kc[0].rect.midY - kc[1].rect.midY) < 0.001)

        let abc = SealFace(text: "ABC").cells()
        #expect(abc.count == 3)
        #expect(abc[0].rect.maxX <= abc[1].rect.minX + 0.001 && abc[1].rect.maxX <= abc[2].rect.minX + 0.001)
        #expect(abc.allSatisfy { $0.stretch })

        let year = SealFace(text: "2026").cells()
        #expect(year.count == 4)
        // 上“20”下“26”。
        #expect(year[0].rect.maxX <= year[1].rect.minX + 0.001 && abs(year[0].rect.midY - year[1].rect.midY) < 0.001)
        #expect(year[1].rect.maxY <= year[2].rect.minY + 0.001)
        #expect(year[2].rect.maxX <= year[3].rect.minX + 0.001 && abs(year[2].rect.midX - year[0].rect.midX) < 0.001)

        // 圆印的两个字母也横排，范围是横长方。
        let round = SealFace(text: "KC", shape: .round)
        #expect(round.layoutShape == .round)
        #expect(round.contentBox().width > round.contentBox().height)
        #expect(round.cells()[0].rect.maxX <= round.cells()[1].rect.minX + 0.001)
    }

    @Test func roundSealOnlyForUpToTwoCharacters() {
        #expect(SealFace(text: "小满", shape: .round).layoutShape == .round)
        #expect(SealFace(text: "林深处", shape: .round).layoutShape == .square)
    }

    @Test func cellsFollowTheReadingOrder() {
        let one = SealFace(text: "晴").cells()
        #expect(one.count == 1)
        #expect(abs(one[0].rect.midX - 0.5) < 0.001 && abs(one[0].rect.midY - 0.5) < 0.001)

        let two = SealFace(text: "小满").cells()
        #expect(two.count == 2)
        #expect(two[0].rect.maxY <= two[1].rect.minY + 0.001, "上下排")
        #expect(abs(two[0].rect.midX - two[1].rect.midX) < 0.001)

        let three = SealFace(text: "林深处").cells()
        #expect(three.count == 3)
        #expect(three[0].stretch && three[0].rect.minX >= 0.5 - 0.001, "第一个字独占右列")
        #expect(three[0].rect.height > three[1].rect.height * 1.9)
        #expect(three[1].rect.maxX <= 0.5 + 0.001 && three[1].rect.maxY <= three[2].rect.minY + 0.001, "左列上下两字")

        let four = SealFace(text: "一期一会").cells()
        #expect(four.count == 4)
        // 右上、右下、左上、左下。
        #expect(four[0].rect.minX >= 0.5 - 0.001 && four[1].rect.minX >= 0.5 - 0.001)
        #expect(four[0].rect.maxY <= four[1].rect.minY + 0.001)
        #expect(four[2].rect.maxX <= 0.5 + 0.001 && four[3].rect.maxX <= 0.5 + 0.001)
        #expect(four[2].rect.maxY <= four[3].rect.minY + 0.001)

        for face in [SealFace(text: "晴"), SealFace(text: "一期一会", cut: .red), SealFace(text: "小满", shape: .round),
                     SealFace(text: "ABC", cut: .red), SealFace(text: "KC", shape: .round)] {
            for cell in face.cells() {
                #expect(cell.rect.minX >= 0 && cell.rect.minY >= 0 && cell.rect.maxX <= 1 && cell.rect.maxY <= 1)
            }
        }
    }

    // MARK: - 印蜕

    @Test func sameFaceSameBytesDifferentFaceDifferentBytes() throws {
        let style = SealInk.Style(seed: 20261218, face: SealFace(text: "小满"))
        let a = try SealInkTests.pixels(try #require(SealInk.impression(pixels: 160, style: style)))
        let b = try SealInkTests.pixels(try #require(SealInk.impression(pixels: 160, style: style)))
        #expect(a == b)
        var other = style
        other.face = SealFace(text: "小满", cut: .red)
        #expect(a != (try SealInkTests.pixels(try #require(SealInk.impression(pixels: 160, style: other)))))
        other.face = .original
        #expect(a != (try SealInkTests.pixels(try #require(SealInk.impression(pixels: 160, style: other)))))
    }

    /// scale 取大：印面算成不到 28 pt，不做针孔，透明的只有字口和印外。
    private func render(_ face: SealFace, side: Int = 240) throws -> [UInt8] {
        try SealInkTests.pixels(try #require(SealInk.impression(pixels: side, style: .init(pressure: 1, face: face), scale: 10)))
    }

    /// “一”是一道横，压在格子正中附近；各家字体横的粗细、位置（明朝体右端还有个三角）不一样，
    /// 所以在中间一条里逐行找：最空的一行（白文）或最满的一行（朱文）就是那道横。
    private func rowCoverages(_ bytes: [UInt8]) -> [Double] {
        stride(from: 0.30, to: 0.70, by: 0.01).map {
            SealInkTests.coverage(bytes, side: 240, u: 0.40...0.60, v: $0...($0 + 0.01))
        }
    }

    @Test func whiteCutCarvesTheCharacterOut() throws {
        // 白文：那道横是透明的，上下是朱砂。
        let bytes = try render(SealFace(text: "一"))
        let stroke = rowCoverages(bytes).min() ?? 1
        let above = SealInkTests.coverage(bytes, side: 240, u: 0.40...0.60, v: 0.20...0.30)
        #expect(stroke < 0.2, "字口 \(stroke)")
        #expect(above > 0.8, "字外 \(above)")
    }

    @Test func redCutInksTheCharacterAndTheFrame() throws {
        let bytes = try render(SealFace(text: "一", cut: .red))
        let stroke = rowCoverages(bytes).max() ?? 0
        let above = SealInkTests.coverage(bytes, side: 240, u: 0.40...0.60, v: 0.20...0.30)
        let frame = SealInkTests.coverage(bytes, side: 240, u: 0.40...0.60, v: 0.01...0.05)
        #expect(stroke > 0.8, "字 \(stroke)")
        #expect(above < 0.2, "框内的纸 \(above)")
        #expect(frame > 0.8, "外框 \(frame)")
    }

    @Test func roundSealLeavesTheCornersEmpty() throws {
        for cut in [SealFace.Cut.white, .red] {
            let bytes = try render(SealFace(text: "晴", cut: cut, shape: .round))
            for (u, v) in [(0.0...0.06, 0.0...0.06), (0.94...1.0, 0.0...0.06), (0.0...0.06, 0.94...1.0), (0.94...1.0, 0.94...1.0)] {
                #expect(SealInkTests.coverage(bytes, side: 240, u: u, v: v) < 0.05, "\(cut) 角 \(u) \(v)")
            }
            // 圆边贴着外接方的四条边中点。
            #expect(SealInkTests.coverage(bytes, side: 240, u: 0.47...0.53, v: 0.005...0.03) > 0.7)
        }
    }

    // MARK: - 字体

    /// 宋体是按需下载的：没到之前用系统衬线最粗一档，出得了图，也不是宋体。
    @Test func fallbackFontStillDrawsTheFace() throws {
        print("SEAL-FONT STSongti-SC-Black installed: \(SealInk.hasSongtiBlack)")
        let fallback = SealInk.serifFallback(size: 40)
        #expect(CTFontCopyPostScriptName(fallback) as String != SealInk.songtiBlack)
        SealInk.ignoresSongtiForTesting = true
        defer { SealInk.ignoresSongtiForTesting = false }
        #expect(CTFontCopyPostScriptName(SealInk.faceFont(size: 40)) as String != SealInk.songtiBlack)
        let bytes = try render(SealFace(text: "一"))
        #expect((rowCoverages(bytes).min() ?? 1) < 0.2, "回退字体也刻得出字")
        #expect(SealInkTests.coverage(bytes, side: 240, u: 0.40...0.60, v: 0.20...0.30) > 0.8)
    }

    /// 字体到了换一代：文字印面的缓存键变了（重画），原印、日期印不变。
    @Test func fontGenerationChangesTextFaceKeysOnly() {
        let text = SealInkCache.Request(pixels: 100, style: .init(face: SealFace(text: "晴")), scale: 3)
        let original = SealInkCache.Request(pixels: 100, style: .init(), scale: 3)
        let date = SealInkCache.Request(pixels: 100, style: .init(face: SealFace(text: "晴")), scale: 3, text: "18")
        _ = SealInkCache.shared.fontsDidChange()
        #expect(SealInkCache.Request(pixels: 100, style: .init(face: SealFace(text: "晴")), scale: 3) != text)
        #expect(SealInkCache.Request(pixels: 100, style: .init(), scale: 3) == original)
        #expect(SealInkCache.Request(pixels: 100, style: .init(face: SealFace(text: "晴")), scale: 3, text: "18") == date)
    }

    // MARK: - 存取

    @Test func preferenceStoresAndFallsBack() throws {
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: SealPreference.storageKey)
        defer { defaults.set(saved, forKey: SealPreference.storageKey) }

        defaults.removeObject(forKey: SealPreference.storageKey)
        #expect(SealPreference.current == .original)
        let face = SealFace(text: "小满", cut: .red, shape: .round)
        SealPreference.current = face
        #expect(SealPreference.current == face)
        SealPreference.current = .original
        #expect(SealPreference.current == .original)

        defaults.set(Data("不是 JSON".utf8), forKey: SealPreference.storageKey)
        #expect(SealPreference.current == .original)
        defaults.set("字符串", forKey: SealPreference.storageKey)
        #expect(SealPreference.current == .original)
    }
}
