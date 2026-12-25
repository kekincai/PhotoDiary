import MapKit
import SwiftUI
import Testing
import UIKit
@testable import PhotoDiary

/// 日记的列表和地图里画出来的纸件：版铭、地图上的票。版面的算法在 JournalLayoutTests。
@Suite(.serialized)
@MainActor
struct JournalPostcardsTests {
    private static let brand = Color(hex: "#2F6690")
    /// 四周多垫一圈绿：没有纸的地方就是绿的。
    private static let pad: CGFloat = 16
    private static let isGround: (Int, Int, Int) -> Bool = { r, g, b in g > r + 60 && g > b + 60 }
    private static let isWhite: (Int, Int, Int) -> Bool = { r, g, b in min(r, g, b) > 235 }

    private struct Picture {
        let bytes: [UInt8], width: Int, height: Int
        var size: CGSize { CGSize(width: CGFloat(width) / 3 - JournalPostcardsTests.pad * 2, height: CGFloat(height) / 3 - JournalPostcardsTests.pad * 2) }
        /// 视图自己的坐标，单位是点。
        func rgb(_ x: CGFloat, _ y: CGFloat) -> (r: Int, g: Int, b: Int) {
            let i = (Int((y + JournalPostcardsTests.pad) * 3) * width + Int((x + JournalPostcardsTests.pad) * 3)) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
        /// 这一块里符合条件的像素占几成。
        func share(_ rect: CGRect, where match: (Int, Int, Int) -> Bool) -> Double {
            var all = 0, found = 0
            for y in stride(from: rect.minY, to: rect.maxY, by: 1 / 3) {
                for x in stride(from: rect.minX, to: rect.maxX, by: 1 / 3) {
                    let c = rgb(x, y)
                    all += 1
                    if match(c.r, c.g, c.b) { found += 1 }
                }
            }
            return Double(found) / Double(max(all, 1))
        }
    }

    private func draw(_ view: some View, dark: Bool = false) throws -> Picture {
        let renderer = ImageRenderer(content: view.padding(Self.pad).background(Color(red: 0, green: 0.8, blue: 0))
            .environment(\.brand, Self.brand).environment(\.colorScheme, dark ? .dark : .light).environment(\.displayScale, 3)
            .environment(\.locale, AppLanguage.current.locale))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return Picture(bytes: try SealInkTests.pixels(image), width: image.width, height: image.height)
    }

    private func entry(day: Int = 24, width: Int = 4032, height: Int = 3024, place: String? = "京都市", caption: String = "银杏") -> DiaryEntry {
        DiaryEntry(id: "e\(day)", caption: caption, keywords: [], creationDate: date(2026, 12, day), latitude: 35, longitude: 135.7,
                   mediaKind: .photo, isCloudShared: false, pixelWidth: width, pixelHeight: height, placeName: place)
    }
    private let inks = PaperInks(brand: JournalPostcardsTests.brand, dark: false, high: false)

    // MARK: 版铭

    /// 月份标题底下不画线，月份之间靠留白分开；篇数是一枚水色的小票根，左边是撕开的一边。
    @Test func plateHasStubAndNoRule() throws {
        let picture = try draw(MonthPlate(date: date(2026, 12, 1), count: 12).frame(width: 350).background(Color.canvas)), size = picture.size
        let ground = picture.rgb(348, 1)
        #expect(picture.share(CGRect(x: 0, y: 0, width: 60, height: size.height)) { r, _, b in r < 80 && b > r } > 0.05, "没有月份")
        #expect(picture.share(CGRect(x: 0, y: size.height - 2, width: 60, height: 2)) { r, g, b in abs(r - ground.r) + abs(g - ground.g) + abs(b - ground.b) < 9 } > 0.99, "月份底下画了线")
        // 票根跟在年份后面，不贴在最右边。
        #expect(picture.share(CGRect(x: 250, y: 0, width: 98, height: size.height)) { r, g, b in abs(r - ground.r) + abs(g - ground.g) + abs(b - ground.b) < 9 } > 0.99, "右边不是空的")

        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        UIColor(inks.stub).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r, green: &g, blue: &b, alpha: nil)
        let water = (Int(r * 255), Int(g * 255), Int(b * 255))
        let stub = try draw(CountStub(count: 12))
        #expect(stub.share(CGRect(origin: .zero, size: stub.size).insetBy(dx: 2, dy: 2)) { abs($0 - water.0) + abs($1 - water.1) + abs($2 - water.2) < 12 } > 0.4, "票根的底不是水色")
        let marks = CountStubDrawing(inks: inks, pixel: 1 / 3).marks(in: CGSize(width: 44, height: 24)).map(\.name)
        #expect(marks == ["side", "paper", "edge", "tear"])
    }

    // MARK: 地图

    private func cluster(_ count: Int) -> MapCluster {
        MapCluster(lead: entry(), count: count, rect: MKMapRect(x: 0, y: 0, width: 0, height: 0), place: nil)
    }

    /// 一篇是一枚，两篇底下露一枚，三篇起露两枚；都打着齿孔，下面的纸边上有字。
    @Test func mapStampsPileUp() throws {
        #expect([1, 2, 3, 40].map { MapStampLayout.under($0).count } == [0, 1, 2, 2])
        let size = MapStampLayout.size, one = try draw(MapStamp(cluster: cluster(1), namespace: nil)), many = try draw(MapStamp(cluster: cluster(8), namespace: nil))
        let foot = CGRect(x: 8, y: size.height - 12, width: size.width - 16, height: 9), ink: (Int, Int, Int) -> Bool = { r, g, _ in r < 110 && g < 110 }
        #expect(one.share(foot, where: ink) > 0.04 && many.share(foot, where: ink) > 0.04, "纸边上没有字")
        let holes = stride(from: 1.0, to: size.width - 1, by: 0.34).map { Self.isGround(one.rgb($0, 0.7).r, one.rgb($0, 0.7).g, one.rgb($0, 0.7).b) }
        #expect(zip(holes, holes.dropFirst()).filter { $0 != $1 }.count >= 14, "没有齿孔")
        // 叠着的往外多露出一圈纸。
        let outside = CGRect(x: -3, y: 10, width: 2, height: size.height - 20)
        #expect(many.share(outside, where: Self.isWhite) > one.share(outside, where: Self.isWhite) + 0.1)
    }

    /// 深色下票纸比地图亮，看得出是一枚票。
    @Test func mapStampShowsInTheDark() throws {
        let paper = try draw(MapStamp(cluster: cluster(1), namespace: nil), dark: true).rgb(2.5, 30)
        #expect(paper.r >= 75 && paper.b >= 105, "\(paper)")
    }
}
