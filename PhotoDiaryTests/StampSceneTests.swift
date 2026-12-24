import SealKit
import Testing
import CoreGraphics
import UIKit
@testable import PhotoDiary

/// 回顾页那幅画、自己画的图标、字体设置。
struct StampSceneTests {
    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        Calendar.diary.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    @Test func climbFollowsTheYear() {
        #expect(SceneCard.Moment(date(2026, 1, 1)).yearProgress == 0)
        #expect(SceneCard.Moment(date(2026, 12, 31)).yearProgress == 1)
        let july = SceneCard.Moment(date(2026, 7, 2)).yearProgress
        #expect(abs(july - 0.5) < 0.01)
        // 登山道从山脚到山顶：起点在下，终点在上，一路不往回掉太多。
        let foot = StampScene.climbPoint(0), summit = StampScene.climbPoint(1)
        #expect(foot.y > summit.y + 0.3)
        #expect(StampScene.climbPoint(0.5).y < foot.y)
        #expect(StampScene.climbPoint(0.5).y > summit.y)
        #expect(StampScene.climbPoint(-1) == foot)
        #expect(StampScene.climbPoint(2) == summit)
    }

    @Test func skyFollowsTheClock() {
        #expect(!SceneCard.Moment(date(2026, 6, 1, hour: 6)).night)
        #expect(!SceneCard.Moment(date(2026, 6, 1, hour: 12)).night)
        #expect(!SceneCard.Moment(date(2026, 6, 1, hour: 17)).night)
        #expect(SceneCard.Moment(date(2026, 6, 1, hour: 23)).night)
        #expect(SceneCard.Moment(date(2026, 6, 1, hour: 3)).night)
    }

    /// 太阳只在写了的那天升起来：升到位时圆心是朱红，没升时那里是天。
    @Test func sunRisesOnlyWhenWritten() throws {
        func redAtSun(rise: CGFloat) throws -> Bool {
            let side = 200
            var bytes = [UInt8](repeating: 0, count: side * side * 4)
            try bytes.withUnsafeMutableBytes { buffer in
                let cg = try #require(CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                cg.translateBy(x: 0, y: CGFloat(side))
                cg.scaleBy(x: 1, y: -1)
                StampScene.draw(in: cg, window: CGRect(x: 0, y: 0, width: side, height: side), unit: CGFloat(side) / 0.76, look: .noon,
                                live: StampScene.Live(rise: rise, sun: nil, vermilion: MarkPalette.rgb(MarkPalette.light.vermilion), climb: 0.5, night: false))
            }
            let x = Int(StampScene.sunCenter.x * CGFloat(side)), y = Int(StampScene.sunCenter.y * CGFloat(side))
            let i = (y * side + x) * 4
            return bytes[i] > 180 && bytes[i + 2] < 120
        }
        #expect(try redAtSun(rise: 1))
        #expect(try !redAtSun(rise: 0))
    }

    /// 界面上用到的图标都在资源里（名字写错的话界面上是一块空白，编译不会报错）。
    @Test func glyphsExist() {
        let names = ["journal", "review", "search", "list", "list.small", "calendar", "photos", "photos.small", "map", "plus", "xmark",
                     "checkmark", "chevron.right", "chevron.down", "chevron.up", "more", "collapse", "arrow.out", "edit", "pencil",
                     "share", "trash", "append", "refresh", "eye", "keyboard.down", "tag", "hashtag", "place", "settings", "camera",
                     "album", "mic", "mic.fill", "people", "suggestion", "doc", "video", "live", "phone", "cloud", "circle",
                     "check.circle", "check.circle.fill", "xmark.circle.fill", "calendar.plus", "write", "onthisday", "send", "alert",
                     "empty.photo", "empty.search", "sun", "moon", "auto"]
        for name in names {
            #expect(UIImage(named: "glyph.\(name)", in: .main, with: nil) != nil, "glyph.\(name)")
        }
        for tab in [AppTab.journal, .review, .search] {
            #expect(UIImage(named: tab.symbol, in: .main, with: nil) != nil)
        }
        for appearance in Appearance.allCases {
            #expect(UIImage(named: appearance.symbol, in: .main, with: nil) != nil, "\(appearance.symbol)")
        }
    }

    /// 日记正文的字体：默认系统字体，换了以后记住，字形跟着变。
    @Test func typefaceSetting() {
        let fonts = DiaryFonts.shared, before = fonts.typeface
        defer { fonts.typeface = before }
        fonts.typeface = .system
        let system = fonts.uiFont(size: 17, bold: false, textStyle: .body).fontName
        fonts.typeface = .rounded
        #expect(UserDefaults.standard.string(forKey: DiaryTypeface.storageKey) == DiaryTypeface.rounded.rawValue)
        #expect(fonts.uiFont(size: 17, bold: false, textStyle: .body).fontName != system)
        fonts.typeface = .serif
        #expect(fonts.uiFont(size: 17, bold: false, textStyle: .body).fontName != system)
    }
}
