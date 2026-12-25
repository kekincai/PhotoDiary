import Testing
import Foundation
import MapKit
@testable import PhotoDiary

/// 地图上离得近的日记并成一个点；点一下放大，放大后分开。
nonisolated struct MapClusterTests {
    static func entry(_ id: String, _ lat: Double, _ lon: Double, daysAgo: Double = 0, place: String? = nil) -> DiaryEntry {
        DiaryEntry(id: id, caption: "第 \(id) 篇\n— 2026.10.01", keywords: [],
                   creationDate: Date(timeIntervalSince1970: 1_790_000_000 - daysAgo * 86_400),
                   latitude: lat, longitude: lon, mediaKind: .photo, isCloudShared: false,
                   pixelWidth: 4000, pixelHeight: 3000, placeName: place)
    }

    // 东京三篇（几公里内），京都一篇，冰岛一篇。
    static let tokyo = [entry("t1", 35.6716, 139.7100, daysAgo: 3, place: "涩谷区"),
                        entry("t2", 35.6580, 139.7016, daysAgo: 0, place: "涩谷区"),
                        entry("t3", 35.6895, 139.6917, daysAgo: 9, place: "新宿区")]
    static let kyoto = entry("k1", 35.0116, 135.7681, daysAgo: 12, place: "京都市")
    static let iceland = entry("i1", 64.2508, -14.9744, daysAgo: 400, place: "Höfn")
    static let all = tokyo + [kyoto, iceland]

    @Test func nearbyEntriesShareOnePointShowingTheNewest() throws {
        let clusters = MapClustering.clusters(Self.all, visible: MapClustering.initialRect(Self.all), columns: 6)
        #expect(clusters.map(\.count).reduce(0, +) == 5)
        // 看得到冰岛和日本的时候，东京和京都只隔几度，并成一个点。
        let japan = try #require(clusters.first { $0.count == 4 })
        #expect(japan.lead.id == "t2", "照片应该是最新的那篇")
        #expect(japan.place == nil, "不是同一个地名")
        #expect(clusters.contains { $0.lead.id == "i1" && $0.count == 1 })
    }

    @Test func closeEntriesOnEitherSideOfACellEdgeStayTogether() {
        // 看到的范围横向 6 格，两篇日记一左一右贴着第 3 格和第 4 格的分界，相隔不到一格的百分之一。
        let visible = MKMapRect(x: 100_000_000, y: 90_000_000, width: 600_000, height: 600_000)
        let edge = visible.minX + 300_000
        let left = MKMapPoint(x: edge - 2_000, y: visible.midY).coordinate
        let right = MKMapPoint(x: edge + 2_000, y: visible.midY).coordinate
        let pair = [Self.entry("l", left.latitude, left.longitude, daysAgo: 1),
                    Self.entry("r", right.latitude, right.longitude)]
        let clusters = MapClustering.clusters(pair, visible: visible, columns: 6)
        #expect(clusters.count == 1)
        #expect(clusters.first?.lead.id == "r")
    }

    @Test func onlyPointsNearTheVisibleAreaAreBuilt() {
        // 只看东京：冰岛那篇不建标注。
        let tokyoView = MapClustering.initialRect(Self.tokyo)
        let clusters = MapClustering.clusters(Self.all, visible: tokyoView, columns: 6)
        #expect(!clusters.contains { $0.lead.id == "i1" })
        #expect(clusters.map(\.count).reduce(0, +) == 3)
    }

    @Test func manyEntriesBecomeAFewPoints() {
        let many = (0..<2000).map { i in
            Self.entry("m\(i)", 35 + Double(i % 50) / 100, 139 + Double(i / 50) / 100, daysAgo: Double(i))
        }
        let clusters = MapClustering.clusters(many, visible: MapClustering.initialRect(many), columns: 6)
        #expect(clusters.count <= 49, "6 格宽的地图上不该有上千个点")
        #expect(clusters.map(\.count).reduce(0, +) == 2000)
    }

    @Test func tappingASingleEntryOpensIt() {
        let one = MapClustering.clusters([Self.kyoto], visible: MapClustering.initialRect([Self.kyoto]), columns: 6)
        #expect(one.map(\.action) == [.open("k1")])
    }

    @Test func tappingAGroupZoomsInUntilTheyAreApart() throws {
        var visible = MapClustering.initialRect(Self.all)
        for _ in 0..<6 {
            let clusters = MapClustering.clusters(Self.all, visible: visible, columns: 6)
            guard let group = clusters.first(where: { $0.count > 1 }) else { break }
            guard case .zoom(let rect) = group.action else {
                Issue.record("几篇分得开的点应该放大，实际是 \(group.action)")
                return
            }
            for member in Self.tokyo { #expect(rect.contains(MKMapPoint(member.coordinate!))) }
            visible = rect
        }
        let tokyo = MapClustering.clusters(Self.all, visible: visible, columns: 6)
        #expect(Set(tokyo.filter { $0.count == 1 }.map(\.lead.id)).isSuperset(of: ["t1", "t2", "t3"]), "放大几次后东京三篇应该分开")
    }

    @Test func entriesAtTheSameSpotOpenThePlaceOrTheNewest() {
        let samePlace = [Self.entry("a", 35.6762, 139.6503, daysAgo: 2, place: "杉并区"),
                         Self.entry("b", 35.6762, 139.6503, daysAgo: 1, place: "杉并区")]
        let clusters = MapClustering.clusters(samePlace, visible: MapClustering.initialRect(samePlace), columns: 6)
        #expect(clusters.map(\.action) == [.place("杉并区")])

        let unnamed = [Self.entry("a", 35.6762, 139.6503, daysAgo: 2), Self.entry("b", 35.6762, 139.6503, daysAgo: 1)]
        let fallback = MapClustering.clusters(unnamed, visible: MapClustering.initialRect(unnamed), columns: 6)
        #expect(fallback.map(\.action) == [.open("b")])
    }

    @Test func opensOnTheLatestEntryWhenTheWorldDoesNotFit() throws {
        // 手机竖屏放不下日本到冰岛：先看最新那篇（东京）一带，京都一起进来，冰岛不在里面。
        let phone = CGSize(width: 390, height: 844)
        let rect = try #require(MapClustering.openingRect(Self.all, viewSize: phone))
        for member in Self.tokyo + [Self.kyoto] { #expect(rect.contains(MKMapPoint(member.coordinate!))) }
        #expect(!rect.contains(MKMapPoint(Self.iceland.coordinate!)))
        let clusters = MapClustering.clusters(Self.all, visible: rect, columns: 6)
        #expect(clusters.contains { $0.lead.id == "t2" }, "开场就看得到最新那篇")

        // 最新的在冰岛：就看冰岛。
        let back = Self.tokyo + [Self.kyoto, Self.entry("i2", 64.2508, -14.9744, daysAgo: -1, place: "Höfn")]
        let iceland = try #require(MapClustering.openingRect(back, viewSize: phone))
        #expect(iceland.contains(MKMapPoint(back.last!.coordinate!)))
        #expect(!iceland.contains(MKMapPoint(Self.kyoto.coordinate!)))
    }

    @Test func leavesFramingToTheMapWhenEverythingFits() {
        let phone = CGSize(width: 390, height: 844)
        #expect(MapClustering.openingRect(Self.tokyo + [Self.kyoto], viewSize: phone) == nil)
        #expect(MapClustering.openingRect([Self.kyoto], viewSize: phone) == nil)
        #expect(MapClustering.openingRect([], viewSize: phone) == nil)
        #expect(MapClustering.openingRect(Self.all, viewSize: .zero) == nil)
    }

    @Test func entriesWithoutLocationAreSkipped() {
        var noLocation = Self.kyoto
        noLocation.latitude = nil
        noLocation.longitude = nil
        #expect(MapClustering.clusters([noLocation], visible: .world, columns: 6).isEmpty)
        #expect(MKMapRectEqualToRect(MapClustering.initialRect([noLocation]), .world))
    }

    /// “显示全部地点”：刚打开时看得到的标注有跑出屏幕的才出现，回到的就是刚打开时的范围。
    @Test func homeButtonShowsOnlyWhenSomethingIsOffScreen() throws {
        let phone = CGSize(width: 390, height: 844), japan = Self.tokyo + [Self.kyoto]
        let home = MapClustering.homeRect(japan, viewSize: phone)
        #expect(!MapClustering.isAway(japan, visible: home, viewSize: phone))
        // 开场就框在日本这一带，四周留着放得下照片的边，不是看着整个世界。
        #expect(home.size.width < MKMapRect.world.size.width / 20)
        for entry in japan { #expect(home.insetBy(dx: home.size.width * 0.12, dy: home.size.height * 0.12).contains(MKMapPoint(entry.coordinate!))) }
        #expect(MapClustering.isAway(japan, visible: MapClustering.initialRect(Self.tokyo), viewSize: phone), "放大到东京，京都看不到了")
        #expect(!MapClustering.isAway(japan, visible: .world, viewSize: phone), "缩小了标注都还在")
        // 冰岛太远，本来就不在开场范围里，不算跑出去。
        #expect(!MapClustering.isAway(Self.all, visible: MapClustering.homeRect(Self.all, viewSize: phone), viewSize: phone))
        #expect(MapClustering.isAway(Self.all, visible: try #require(MapClustering.focusRect(Self.iceland)), viewSize: phone))
        #expect(!MapClustering.isAway([], visible: home, viewSize: phone))
    }
}
