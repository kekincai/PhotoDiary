import Testing
import Foundation
@testable import PhotoDiary

/// 地名和邮编：查、补、排队、查不到、换语言、写库。都从 DiaryStore 的外面看（问了几次、条目上是什么、库里是什么），
/// 不碰里面怎么分工：里面重新分工以后这一组原样通过。
struct PlaceLookupTests {
    let dir = temporaryDirectory()
    let defaults = isolatedDefaults()
    let library = FakeLibrary()
    let places = FakePlaceNamer()

    /// 第 i 个地方：纬度 30+i，经度 130。日期一天比一天新，列表里 i 大的在前。
    private func key(_ i: Int) -> String { String(format: "%.2f,%.2f", 30 + Double(i), 130.0) }

    /// 旧版本留下的索引：有地名，邮编是 `postal`（那时还不查，或者只记了一道“那里没有”）。照片库里是同样的几张。
    private func seedOldIndex(_ count: Int, postal: String? = nil) async throws {
        defaults.set("zh-Hans", forKey: DiaryStore.placeLanguageKey)
        var rows: [DiaryEntry] = [], names: [String: (name: String, timeZone: String?, postal: String?)] = [:]
        for i in 0..<count {
            let id = "p\(i)", day = date(2026, 10, 1 + i), latitude = 30 + Double(i)
            library.seed(id, caption: "第 \(i) 篇", date: day, latitude: latitude, longitude: 130)
            rows.append(DiaryEntry(id: id, caption: "第 \(i) 篇", keywords: [], creationDate: day, latitude: latitude, longitude: 130,
                                   mediaKind: .photo, isCloudShared: false, pixelWidth: 4, pixelHeight: 3, placeName: "旧名\(i)", postalCode: postal))
            names[key(i)] = ("旧名\(i)", nil, postal)
        }
        let db = await IndexDatabase.open(directory: dir)
        try await db.apply(.init(upserts: rows, places: names))
    }

    private func start() async -> DiaryStore {
        await startedStore(library, places: places, directory: dir, defaults: defaults)
    }

    /// 问完以后不再有新的查询：等一小会儿，次数不变。
    private func settled(at lookups: Int) async -> Bool {
        try? await Task.sleep(for: .milliseconds(60))
        return places.lookups == lookups
    }

    // MARK: 地名和邮编是同一次查来的

    @Test func postalCodeComesWithThePlaceNameAndIsStored() async throws {
        library.seed("a", caption: "海", date: date(2026, 10, 1), latitude: 35.32, longitude: 139.55)
        places.set("镰仓", timeZone: "Asia/Tokyo", postal: PostalCode(country: "JP", code: "248-0006"), latitude: 35.32, longitude: 139.55)
        let store = await start()
        #expect(await eventually { store.entry("a")?.postalCode == "JP 248-0006" })
        #expect(store.entry("a")?.placeName == "镰仓")
        #expect(await settled(at: 1), "不为邮编再问一次")
        await store.saveNow()
        #expect(await loadIndex(dir).places.postalCodes == ["35.32,139.55": "JP 248-0006"])

        // 下次启动：库里现成的，不再查。
        let offline = FakePlaceNamer()
        let second = await startedStore(library, places: offline, directory: dir, defaults: defaults)
        #expect(await eventually { second.entry("a")?.postalCode == "JP 248-0006" && second.entry("a")?.placeName == "镰仓" })
        try? await Task.sleep(for: .milliseconds(60))
        #expect(offline.lookups == 0)
    }

    /// 同一个坐标（两位小数以内）只问一次，几篇都填上。
    @Test func entriesAtTheSameSpotShareOneLookup() async {
        library.seed("a", caption: "一", date: date(2026, 10, 1), latitude: 35.321, longitude: 139.551)
        library.seed("b", caption: "二", date: date(2026, 10, 2), latitude: 35.324, longitude: 139.554)
        places.set("镰仓", postal: PostalCode(country: "JP", code: "248-0006"), latitude: 35.32, longitude: 139.55)
        let store = await start()
        #expect(await eventually { store.diaries.allSatisfy { $0.placeName == "镰仓" && $0.postalCode == "JP 248-0006" } })
        #expect(await settled(at: 1))
    }

    /// 查到了地名、那里没有邮编（山里、海上）：记一道杠，这一篇再出现在列表里也不再去问；下次启动也不问。
    @Test func placeWithoutPostalCodeIsSettledNotAskedAgain() async throws {
        library.seed("a", caption: "山", date: date(2026, 10, 1), latitude: 36.2, longitude: 137.6)
        places.set("山里", postal: PostalCode(country: "JP", code: nil), latitude: 36.2, longitude: 137.6)
        let store = await start()
        #expect(await eventually { store.entry("a")?.postalCode == "JP --" })
        store.needsPostalCode(try #require(store.entry("a")))
        #expect(await settled(at: 1))
        await store.saveNow()

        let again = FakePlaceNamer()
        again.set("山里", postal: PostalCode(country: "JP", code: "390-0000"), latitude: 36.2, longitude: 137.6)
        let second = await startedStore(library, places: again, directory: dir, defaults: defaults)
        #expect(await eventually { second.entry("a")?.postalCode == "JP --" })
        try? await Task.sleep(for: .milliseconds(60))
        #expect(again.lookups == 0)
    }

    // MARK: 补邮编

    /// 有地名、没邮编的（加邮编以前查的）：启动后在后台全部补上，新的先查；地名不动，补上的写进库。
    @Test func missingPostalCodesAreFilledNewestFirstAndStored() async throws {
        try await seedOldIndex(3)
        for i in 0..<3 { places.set("新名\(i)", postal: PostalCode(country: "JP", code: "10\(i)-0000"), latitude: 30 + Double(i), longitude: 130) }
        let store = await start()
        #expect(await eventually { store.diaries.allSatisfy { $0.postalCode != nil } })
        #expect(places.asked == [key(2), key(1), key(0)])
        #expect(store.diaries.map(\.postalCode) == ["JP 102-0000", "JP 101-0000", "JP 100-0000"])
        #expect(store.diaries.map(\.placeName) == ["旧名2", "旧名1", "旧名0"], "补邮编不改地名")
        #expect(await settled(at: 3))
        await store.saveNow()
        let saved = await loadIndex(dir).places
        #expect(saved.postalCodes == [key(0): "JP 100-0000", key(1): "JP 101-0000", key(2): "JP 102-0000"])
        #expect(saved.names == [key(0): "旧名0", key(1): "旧名1", key(2): "旧名2"])
    }

    /// 旧版本记下的“那里没有”（一道杠，那时只查拍摄的那一点）不算数，要重新查。
    @Test func legacyDashIsLookedUpAgain() async throws {
        try await seedOldIndex(1, postal: "JP -")
        places.set("新名0", postal: PostalCode(country: "JP", code: "100-0000"), latitude: 30, longitude: 130)
        let store = await start()
        #expect(await eventually { store.entry("p0")?.postalCode == "JP 100-0000" })
        #expect(await settled(at: 1))
    }

    /// 列表里正在看的那一篇插到前面：不等前面排着的都查完。
    @Test func entryOnScreenJumpsTheQueue() async throws {
        try await seedOldIndex(3)
        for i in 0..<3 { places.set("新名\(i)", postal: PostalCode(country: "JP", code: "10\(i)-0000"), latitude: 30 + Double(i), longitude: 130) }
        places.delay = .milliseconds(200)
        let store = await start()
        #expect(await eventually { places.asked.count == 1 })
        try #require(places.asked == [key(2)])
        store.needsPostalCode(try #require(store.entry("p0")))
        #expect(await eventually(timeout: .seconds(4)) { store.diaries.allSatisfy { $0.postalCode != nil } })
        #expect(places.asked == [key(2), key(0), key(1)])
    }

    /// 查不到（没有网络、超了频率）：连着三次就停，这次运行里不再试那几个；没轮到的看到了还会去查。
    @Test func postalLookupStopsAfterThreeMissesInARow() async throws {
        try await seedOldIndex(5)
        let store = await start()
        #expect(await eventually { places.lookups == 3 })
        #expect(await settled(at: 3))
        #expect(places.asked == [key(4), key(3), key(2)])
        #expect(store.diaries.allSatisfy { $0.postalCode == nil })

        // 试过的那一个：再看到也不查。
        store.needsPostalCode(try #require(store.entry("p4")))
        #expect(await settled(at: 3))
        // 没轮到的：看到了就去查，这回查到了。
        places.set("新名0", postal: PostalCode(country: "JP", code: "100-0000"), latitude: 30, longitude: 130)
        store.needsPostalCode(try #require(store.entry("p0")))
        #expect(await eventually { store.entry("p0")?.postalCode == "JP 100-0000" })
        #expect(places.asked.last == key(0))
        #expect(await settled(at: 4))
    }

    // MARK: 查不到地名

    /// 这次运行里查不到的不再试（LibraryWriteTests 里有）；下次启动再试一次。
    @Test func failedPlaceLookupIsTriedAgainOnNextLaunch() async {
        library.seed("a", caption: "某处", date: date(2026, 10, 1), latitude: 10, longitude: 10)
        let store = await start()
        #expect(await eventually { places.lookups == 1 })
        #expect(store.entry("a")?.placeName == nil && store.entry("a")?.postalCode == nil)
        await store.saveNow()

        let online = FakePlaceNamer()
        online.set("某地", postal: PostalCode(country: "FR", code: "75001"), latitude: 10, longitude: 10)
        let second = await startedStore(library, places: online, directory: dir, defaults: defaults)
        #expect(await eventually { second.entry("a")?.placeName == "某地" && second.entry("a")?.postalCode == "FR 75001" })
        try? await Task.sleep(for: .milliseconds(60))
        #expect(online.lookups == 1)
    }

    // MARK: 换语言

    /// 换了界面语言：地名清掉重查，邮编一直在（和语言无关），时区也在；重查回来的邮编照样写上。
    @Test func languageChangeKeepsPostalCodesWhileNamesAreRequeried() async throws {
        library.seed("a", caption: "港口", date: date(2026, 10, 1), latitude: 35.44, longitude: 139.64)
        places.set("横滨", timeZone: "Asia/Tokyo", postal: PostalCode(country: "JP", code: "220-0012"), latitude: 35.44, longitude: 139.64)
        var language = "zh-Hans"
        let store = DiaryStore(.init(library: library, indexDirectory: dir, placeNamer: places,
                                     defaults: defaults, now: { fixedNow }, saveDelay: .zero, changeDelay: .zero,
                                     geocodeInterval: .zero, placeLanguage: { language }))
        await store.start()
        #expect(await eventually { store.entry("a")?.placeName == "横滨" && store.entry("a")?.postalCode == "JP 220-0012" })

        places.set("Yokohama", timeZone: "Asia/Tokyo", postal: PostalCode(country: "JP", code: "220-0012"), latitude: 35.44, longitude: 139.64)
        places.delay = .milliseconds(80)
        language = "en"
        store.placeLanguageChanged()
        // 还没查回来的这一会儿：地名空着，邮编和时区还在。
        #expect(store.entry("a")?.placeName == nil)
        #expect(store.entry("a")?.postalCode == "JP 220-0012")
        #expect(store.entry("a")?.timeZoneID == "Asia/Tokyo")
        #expect(await eventually { store.entry("a")?.placeName == "Yokohama" })
        #expect(store.entry("a")?.postalCode == "JP 220-0012")
        #expect(places.languages == ["zh-Hans", "en"])
        await store.saveNow()
        let saved = await loadIndex(dir).places
        #expect(saved.names == ["35.44,139.64": "Yokohama"])
        #expect(saved.postalCodes == ["35.44,139.64": "JP 220-0012"])
    }
}
