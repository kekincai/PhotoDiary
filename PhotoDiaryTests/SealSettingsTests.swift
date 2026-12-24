import SealKit
import Testing
import Foundation
@testable import PhotoDiary

/// 设置 → 印章：存取、坏数据回退、输入框截字、预设和“自己的字”、圆印能不能选、旁白读的值。
@Suite(.serialized)
@MainActor
struct SealSettingsTests {
    @Test func storedFaceDecodesOrFallsBackToOriginal() throws {
        #expect(SealSettings.face(from: nil) == .original)
        #expect(SealSettings.face(from: Data("not json".utf8)) == .original)
        let face = SealFace(text: "日記", cut: .red, shape: .round)
        let data = try JSONEncoder().encode(face)
        #expect(SealSettings.face(from: data) == face)
        // 手改过的数据也只排 4 个字。
        let long = Data(#"{"text":"一二三四五","cut":"white","shape":"square"}"#.utf8)
        #expect(SealSettings.face(from: long).text == "一二三四")
    }

    @Test func textFieldKeepsAtMostFourCharacters() {
        #expect(SealSettings.limited("日 記") == "日記")
        #expect(SealSettings.limited("一二三四五六") == "一二三四")
        #expect(SealSettings.limited("ab cdef") == "abcd")
        // 按字素算：一个 emoji 是一个字。
        #expect(SealSettings.limited("👨‍👩‍👧花鸟风月") == "👨‍👩‍👧花鸟风")
        #expect(SealSettings.limited("   ") == "")
    }

    @Test func presetsAndCustom() {
        for (index, preset) in SealFace.presets.enumerated() {
            #expect(SealSettings.presetIndex(of: preset) == index)
        }
        #expect(SealSettings.presetIndex(of: .original) == 0)
        #expect(SealSettings.presetIndex(of: SealFace(text: "小王")) == nil)
        // 空的自己的字退回原印，也就是第一个预设。
        #expect(SealSettings.presetIndex(of: SealFace(text: "  ")) == 0)
    }

    /// 选了预设再点“自己的字”、输入框还空着：不刻（印面不动）；打出第一个字才换。
    @Test func emptyDraftKeepsTheCurrentFace() {
        #expect(SealSettings.carved("", cut: .white, shape: .square) == nil)
        #expect(SealSettings.carved("  ", cut: .red, shape: .round) == nil)
        #expect(SealSettings.carved("林", cut: .red, shape: .round) == SealFace(text: "林", cut: .red, shape: .round))
        #expect(SealSettings.carved("一二三四五", cut: .white, shape: .square)?.text == "一二三四")
    }

    /// 键盘弹着时：放得下就留预设一排、印 84 pt；放不下先收起预设，再缩印，印最小 44 pt。不打字时是原版式。
    @Test func editingLayoutFitsAboveTheKeyboard() {
        #expect(SealSettings.EditingLayout.regular.sealSide == 120)
        #expect(SealSettings.EditingLayout.regular.showsPresets)
        let roomy = SealSettings.editingLayout(visibleHeight: 520)
        #expect(roomy.showsPresets && roomy.sealSide == 84)
        let air = SealSettings.editingLayout(visibleHeight: 420)
        #expect(!air.showsPresets && air.sealSide == 84)
        let small = SealSettings.editingLayout(visibleHeight: 300)
        #expect(!small.showsPresets && small.sealSide < 84 && small.sealSide >= 44)
        #expect(SealSettings.editingLayout(visibleHeight: 150).sealSide == 44)
        // 印、控件、间距加起来不超过可见高度（最小印以上的情况）。
        for height in stride(from: 300 as CGFloat, through: 700, by: 20) {
            let layout = SealSettings.editingLayout(visibleHeight: height)
            let used = layout.sealSide * 1.2 + layout.paperPadding * 2 + 156 + (layout.showsPresets ? 104 + 80 : 60)
            #expect(used <= height + 0.5, "可见 \(height) pt 时放不下：\(used)")
        }
    }

    @Test func roundOnlyForOneOrTwoCharacters() {
        #expect(SealSettings.roundAllowed(for: "記"))
        #expect(SealSettings.roundAllowed(for: "日記"))
        #expect(!SealSettings.roundAllowed(for: "三个字"))
        #expect(!SealSettings.roundAllowed(for: "四个字了"))
    }

    @Test func spokenValueNamesTheFace() {
        #expect(SealSettings.spoken(.original) == String(localized: "原印", bundle: .app, locale: .app))
        let red = SealSettings.spoken(SealFace(text: "記", cut: .red))
        #expect(red == ["記", String(localized: "朱文", bundle: .app, locale: .app),
                        String(localized: "方", bundle: .app, locale: .app)].joined(separator: ", "))
        // 圆印超过 2 个字按方印排，读的也是方。
        let three = SealSettings.spoken(SealFace(text: "三个字", shape: .round))
        #expect(three.hasSuffix(String(localized: "方", bundle: .app, locale: .app)))
        #expect(SealSettings.spoken(SealFace.presets[1]) != SealSettings.spoken(.original))
    }

    /// 设置页改的是 `SealPreference.current`，根视图注入读的是同一个键：两边对得上，原印不留数据。
    @Test func preferenceRoundTripsThroughTheStoredKey() {
        let saved = UserDefaults.standard.data(forKey: SealPreference.storageKey)
        defer { UserDefaults.standard.set(saved, forKey: SealPreference.storageKey) }

        SealPreference.current = SealFace.presets[3]
        #expect(SealSettings.face(from: UserDefaults.standard.data(forKey: SealPreference.storageKey)) == SealFace.presets[3])
        #expect(SealPreference.current == SealFace.presets[3])

        SealPreference.current = .original
        #expect(UserDefaults.standard.data(forKey: SealPreference.storageKey) == nil)
        #expect(SealPreference.current == .original)

        UserDefaults.standard.set(Data("坏的".utf8), forKey: SealPreference.storageKey)
        #expect(SealPreference.current == .original)
    }
}
