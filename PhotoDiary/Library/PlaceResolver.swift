import CoreLocation
import Foundation
import OSLog

/// 地名这一块向日记库要的三样。日记本身（entries）还是 DiaryStore 的：这里只读要查的那些，把查到的写回去。
protocol PlaceHost: AnyObject {
    /// 列表里的日记，新的在前：要查地名、补邮编的就是这些。
    var diaries: [DiaryEntry] { get }
    /// 改写条目（查到的地名、时区、邮编写回去；换语言时清掉地名）。一次调用界面只重算一次。
    func updateEntries(_ change: (inout [String: DiaryEntry]) -> Void)
    /// 有变化要写库了（防抖）。
    func scheduleSave()
}

/// 照片的坐标 → 地名、当地时区、邮编：查、记着查到的和查不到的、排队补邮编、换语言重查、攒着等写库的变化，都在这里。
/// 坐标取两位小数当钥匙（约一公里），同一处只问一次。真去问的是 `PlaceNaming`（PlaceNamer）。
final class PlaceResolver {
    typealias Stored = (name: String, timeZone: String?, postal: String?)

    /// 等写库的一批：新查到的地方，和“旧语言的地名要从库里清掉”（值是新的语言）。
    struct Batch {
        var places: [String: Stored] = [:]
        var clearedFor: String?
    }

    /// 已有地名是用哪种语言查的。开始查之前就写入：查到一半被结束，下次启动接着查缺的，不当作换了语言全部重查。
    static let languageKey = "placeLanguage"

    weak var host: (any PlaceHost)?
    private let namer: any PlaceNaming
    private let defaults: UserDefaults
    /// 两次反向地理编码之间的间隔（频率限制）。
    private let interval: Duration
    /// 地名用的语言（界面语言）。
    private let language: () -> String

    private var names: [String: String] = [:]
    private var timeZones: [String: String] = [:]
    private var postalCodes: [String: String] = [:]
    /// 反向地理编码失败过的照片，本次运行不再重试。
    private var failures = Set<String>()
    /// 界面语言变了就加一，旧语言那一轮查到的地名不再写回。
    private var generation = 0
    private var task: Task<Void, Never>?
    /// 自上次保存以来新查到的地方。
    private var dirty: [String: Stored] = [:]
    /// 换了界面语言、旧地名已经从内存里清掉，还没从库里清掉：值是新的语言。库里清掉了（saved）才把它记成“地名的语言”——
    /// 先记语言的话，没写进去就被结束，下次启动库里还是旧语言的地名，却不会再重查了。
    private var clearedFor: String?

    init(namer: any PlaceNaming, defaults: UserDefaults, interval: Duration, language: @escaping () -> String) {
        self.namer = namer
        self.defaults = defaults
        self.interval = interval
        self.language = language
    }

    private static func key(_ e: DiaryEntry) -> String? {
        guard let lat = e.latitude, let lon = e.longitude else { return nil }
        return String(format: "%.2f,%.2f", lat, lon)
    }

    // MARK: 现成的

    /// 库里读出来的。
    func load(_ cache: PlaceCache) {
        names = cache.names
        timeZones = cache.timeZones
        postalCodes = cache.postalCodes
    }

    /// 刚从照片库读来的一篇：这一处以前查过的话，把地名、时区、邮编填上。
    func fill(_ entry: inout DiaryEntry) {
        guard let key = Self.key(entry) else { return }
        if entry.placeName == nil {
            entry.placeName = names[key]
            entry.timeZoneID = timeZones[key]
        }
        if entry.postalCode == nil { entry.postalCode = postalCodes[key] }
    }

    // MARK: 地名

    /// 地名跟着界面语言：语言和查地名时用的不一样时，丢掉旧地名，按新语言重新查（时区、邮编不变）。
    /// `anyNamed`：现在有没有哪一篇带着地名。
    func languageChanged(anyNamed: Bool) {
        let language = language()
        // 正在换的那种语言算数：换到一半又换回去，也要重查。
        let stored = clearedFor ?? defaults.string(forKey: Self.languageKey)
        guard stored != language else { return }
        // 还没记过语言（第一次查、或旧版本查到一半）：已有的地名就是按现在的语言查的，记下来，不重查。
        guard let stored else {
            defaults.set(language, forKey: Self.languageKey)
            return
        }
        guard !names.isEmpty || anyNamed else {
            defaults.set(language, forKey: Self.languageKey)
            return
        }
        Log.places.info("地名从 \(stored, privacy: .public) 改用 \(language, privacy: .public) 重新查询")
        generation += 1
        task?.cancel()
        task = nil
        names.removeAll()
        failures.removeAll()
        // 库里的也要清：没重查到的地方（断网、查到一半被结束）不能留着旧语言的名字，下次启动会被当成现成的补回去。
        dirty.removeAll()
        clearedFor = language
        host?.updateEntries { entries in
            for id in entries.keys { entries[id]?.placeName = nil }
        }
        host?.scheduleSave()
        resolve()
    }

    /// 把还缺地名的都查一遍（已经在查就不重复开）。同步完、条目有增减之后调用。
    func resolve() {
        guard task == nil, let host else { return }
        let generation = generation
        // 先记下这一轮按哪种语言查：中途被结束，下次启动只补查缺的。换语言的那一轮等旧地名从库里清掉了再记（见 saved）。
        let language = language()
        if clearedFor == nil { defaults.set(language, forKey: Self.languageKey) }
        task = Task {
            // 一次列出还缺地名的坐标；同一坐标只查一次。
            var pending: [String: CLLocationCoordinate2D] = [:]
            var order: [String] = []
            for e in host.diaries where e.placeName == nil && !failures.contains(e.id) {
                guard let key = Self.key(e), let coordinate = e.coordinate, pending[key] == nil else { continue }
                pending[key] = coordinate
                order.append(key)
            }
            // 查到的地名攒一批再写回：每写一次 entries，所有界面都会重算。
            var resolved: [String: Stored] = [:]
            var lastFlush = ContinuousClock.now
            var looked = 0, missed = 0, filled = 0
            if !order.isEmpty { Log.places.info("待解析地名：\(order.count) 个坐标") }
            for key in order {
                guard !Task.isCancelled else { break }
                if let cached = names[key] {
                    filled += 1
                    resolved[key] = (cached, timeZones[key], postalCodes[key])
                } else if let coordinate = pending[key], let place = await namer.place(for: coordinate, language: language), let name = place.name {
                    guard generation == self.generation else { break }
                    looked += 1
                    filled += 1
                    names[key] = name
                    timeZones[key] = place.timeZone
                    let postal = Self.settled(place.postal)
                    postalCodes[key] = postal
                    dirty[key] = (name, place.timeZone, postal)
                    resolved[key] = (name, place.timeZone, postal)
                    try? await Task.sleep(for: interval) // 遵守地理编码的频率限制
                } else {
                    looked += 1
                    missed += 1
                    Log.places.debug("地名解析失败：\(key)")
                    for e in host.diaries where Self.key(e) == key { failures.insert(e.id) }
                }
                if !resolved.isEmpty, ContinuousClock.now - lastFlush > .seconds(3) {
                    apply(resolved)
                    resolved.removeAll()
                    lastFlush = .now
                }
            }
            guard generation == self.generation else { return }
            apply(resolved)
            if looked > 0 { Log.places.info("地名解析结束：查询 \(looked) 次，失败 \(missed) 次") }
            task = nil
            // 有条目补上了地名才需要保存。
            if filled > 0 { host.scheduleSave() }
            // 地名齐了，接着把还缺邮编的都补上：不等用户翻到那一篇。
            queueMissingPostalCodes()
            // 查的时候又来了没地名的条目（新写的日记）：再查一轮。
            if !Task.isCancelled, host.diaries.contains(where: { $0.placeName == nil && $0.coordinate != nil && !failures.contains($0.id) }) {
                resolve()
            }
        }
    }

    private func apply(_ resolved: [String: Stored]) {
        guard !resolved.isEmpty else { return }
        host?.updateEntries { entries in
            for e in entries.values where e.placeName == nil {
                guard let key = Self.key(e), let place = resolved[key] else { continue }
                entries[e.id]?.placeName = place.name
                entries[e.id]?.timeZoneID = place.timeZone
                if let postal = place.postal { entries[e.id]?.postalCode = postal }
            }
        }
    }

    // MARK: 邮编

    /// 等着补邮编的坐标，最后看到的排在最后。邮编和地名是同一次查来的；缺的（加邮编以前查的地名、当时没查到的）
    /// 启动后在后台全部补上，列表里正在看的那几篇插到前面。
    private var postalQueue: [(key: String, coordinate: CLLocationCoordinate2D)] = []
    private var postalTask: Task<Void, Never>?
    /// 这次运行里没查到的（没有网络、超了频率），下次启动再试。
    private var postalFailures = Set<String>()

    /// 还没有邮编：没查过，或者是旧版本记下的“那里没有”（那时只查拍摄的那一点，山里、水边常常没有）。
    private static func lacksPostal(_ stored: String?) -> Bool { stored.map { ["", "-"].contains(PostalCode(stored: $0).code) } ?? true }
    /// 查过了：附近也找不到的记一道杠，不再反复去查。
    private static func settled(_ postal: PostalCode) -> String {
        var postal = postal
        if postal.code.isEmpty { postal.code = "--" }
        return postal.stored
    }

    /// 把所有有地名、还缺邮编的都排进去，新的先查。
    private func queueMissingPostalCodes() {
        var seen = Set(postalQueue.map(\.key)), added: [(key: String, coordinate: CLLocationCoordinate2D)] = []
        for e in host?.diaries ?? [] where e.placeName != nil && Self.lacksPostal(e.postalCode) {
            guard let key = Self.key(e), let coordinate = e.coordinate, !postalFailures.contains(key), seen.insert(key).inserted else { continue }
            added.append((key, coordinate))
        }
        guard !added.isEmpty else { return }
        // 队列从尾上取：旧的垫在底下。
        postalQueue.insert(contentsOf: added.reversed(), at: 0)
        startPostalTask()
    }

    private func startPostalTask() {
        guard postalTask == nil else { return }
        postalTask = Task {
            await fillPostalCodes()
            postalTask = nil
        }
    }

    /// 列表里出现了一篇还没有邮编的。
    func needsPostalCode(_ entry: DiaryEntry) {
        guard Self.lacksPostal(entry.postalCode), entry.placeName != nil, let key = Self.key(entry), let coordinate = entry.coordinate, !postalFailures.contains(key) else { return }
        postalQueue.removeAll { $0.key == key }
        postalQueue.append((key, coordinate))
        startPostalTask()
    }

    private func fillPostalCodes() async {
        // 等滑动停一停；地名还在查的话先让它查完，两边不同时发请求。
        try? await Task.sleep(for: interval)
        await task?.value
        var found: [String: String] = [:], missed = 0, lastFlush = ContinuousClock.now
        while let next = postalQueue.popLast(), missed < 3 {
            if let cached = postalCodes[next.key], !Self.lacksPostal(cached) {
                found[next.key] = cached
            } else {
                if let place = await namer.place(for: next.coordinate, language: language()) {
                    let postal = Self.settled(place.postal)
                    postalCodes[next.key] = postal
                    found[next.key] = postal
                    if let name = names[next.key] ?? place.name {
                        dirty[next.key] = (name, timeZones[next.key] ?? place.timeZone, postal)
                    }
                    missed = 0
                } else {
                    postalFailures.insert(next.key)
                    missed += 1
                }
                try? await Task.sleep(for: interval)
            }
            if postalQueue.isEmpty || ContinuousClock.now - lastFlush > .seconds(3) {
                applyPostalCodes(found)
                found.removeAll()
                lastFlush = .now
            }
        }
        applyPostalCodes(found)
        postalQueue.removeAll()
    }

    private func applyPostalCodes(_ found: [String: String]) {
        guard !found.isEmpty else { return }
        host?.updateEntries { entries in
            for e in entries.values where Self.lacksPostal(e.postalCode) {
                if let key = Self.key(e), let postal = found[key] { entries[e.id]?.postalCode = postal }
            }
        }
        host?.scheduleSave()
        Log.places.info("补上邮编：\(found.count) 个坐标")
    }

    // MARK: 写库

    var hasPendingChanges: Bool { !dirty.isEmpty || clearedFor != nil }

    /// 取走等写库的这一批。写成了调 `saved`，没写成调 `restore`。
    func takeChanges() -> Batch {
        defer { dirty.removeAll() }
        return Batch(places: dirty, clearedFor: clearedFor)
    }

    /// 旧语言的地名确实不在库里了，这时才记下新语言。写的时候又换了语言的话留着，下一次保存再清一遍。
    func saved(_ batch: Batch) {
        guard let cleared = batch.clearedFor, clearedFor == cleared else { return }
        clearedFor = nil
        defaults.set(cleared, forKey: Self.languageKey)
    }

    /// 没写进去的放回去（期间又查到的以新的为准）。
    func restore(_ batch: Batch) {
        dirty.merge(batch.places) { new, _ in new }
    }
}
