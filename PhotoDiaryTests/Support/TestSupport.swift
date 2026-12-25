import Foundation
import CoreLocation
@testable import PhotoDiary

/// 按坐标返回预设地名，并记下查询次数和用的语言。
final class FakePlaceNamer: PlaceNaming {
    var results: [String: FoundPlace] = [:]
    private(set) var lookups = 0
    private(set) var languages: [String] = []
    /// 依次问过哪些坐标（“纬度,经度”，两位小数）。
    private(set) var asked: [String] = []
    /// 每次查询前等这么久（真实的地理编码要几百毫秒），用来在查到一半时插入操作。
    var delay: Duration = .zero

    func set(_ name: String?, timeZone: String? = nil, postal: PostalCode = PostalCode(country: nil, code: nil), latitude: Double, longitude: Double) {
        results[Self.key(latitude, longitude)] = (name, timeZone, postal)
    }

    func place(for coordinate: CLLocationCoordinate2D, language: String) async -> FoundPlace? {
        lookups += 1
        languages.append(language)
        asked.append(Self.key(coordinate.latitude, coordinate.longitude))
        if delay > .zero { try? await Task.sleep(for: delay) }
        return results[Self.key(coordinate.latitude, coordinate.longitude)]
    }

    private static func key(_ lat: Double, _ lon: Double) -> String { String(format: "%.2f,%.2f", lat, lon) }
}

/// 测试用的固定“现在”：2026-10-31 正午。
let fixedNow = Calendar.diary.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 12))!

nonisolated func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    Calendar.diary.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
}

/// 每次一个新的空目录。名字里带空格，和真实的 Application Support 一样（路径的百分号编码问题只在这时出现）。
nonisolated func temporaryDirectory() -> URL {
    URL.temporaryDirectory.appending(path: "PhotoDiary Tests \(UUID().uuidString)")
}

/// 每次一个独立的 UserDefaults，测试并行时互不干扰。
func isolatedDefaults() -> UserDefaults {
    UserDefaults(suiteName: "PhotoDiaryTests-\(UUID().uuidString)")!
}

/// 可以拨动的时钟，测试跨天。
final class TestClock {
    var now: Date
    init(_ now: Date = fixedNow) { self.now = now }
}

func makeStore(library: FakeLibrary, places: FakePlaceNamer = FakePlaceNamer(),
               directory: URL = temporaryDirectory(), defaults: UserDefaults = isolatedDefaults(),
               clock: TestClock = TestClock(), saveDelay: Duration = .zero, language: String = "zh-Hans") -> DiaryStore {
    DiaryStore(.init(library: library, indexDirectory: directory, placeNamer: places,
                     defaults: defaults, now: { clock.now }, saveDelay: saveDelay, changeDelay: .zero,
                     geocodeInterval: .zero, placeLanguage: { language }))
}

/// 启动并等第一次同步结束。
func startedStore(_ library: FakeLibrary, places: FakePlaceNamer = FakePlaceNamer(),
                  directory: URL = temporaryDirectory(), defaults: UserDefaults = isolatedDefaults(),
                  clock: TestClock = TestClock(), language: String = "zh-Hans") async -> DiaryStore {
    let store = makeStore(library: library, places: places, directory: directory, defaults: defaults, clock: clock, language: language)
    await store.start()
    _ = await eventually { store.hasSynced && store.syncState == .idle }
    return store
}

/// 同步、保存都在后台任务里，等条件成立（最多 2 秒）。
func eventually(timeout: Duration = .seconds(2), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        if ContinuousClock.now > deadline { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

/// 另开一个连接读出 directory 里的索引数据库。
func loadIndex(_ directory: URL) async -> IndexDatabase.Loaded {
    await IndexDatabase.open(directory: directory).load()
}

func indexFolder(_ directory: URL) -> URL { directory.appending(path: "Index", directoryHint: .isDirectory) }
