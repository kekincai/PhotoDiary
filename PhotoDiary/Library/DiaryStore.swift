import Foundation
import Observation
import Photos
import CoreLocation
import UIKit
import OSLog

/// App 的单一数据源：本地索引 + 照片库同步。
@Observable
final class DiaryStore {
    enum SyncState: Equatable {
        case idle
        case scanning(processed: Int, total: Int)
    }

    /// 外部依赖。默认值就是真实实现；测试换成假照片库、临时目录和固定时间。
    struct Dependencies {
        var library: any PhotoLibraryClient = PhotoKitLibrary()
        /// 索引数据库放在这个目录下的 Index/ 里。
        var indexDirectory: URL = .applicationSupportDirectory
        var placeNamer: any PlaceNaming = PlaceNamer()
        /// 说明过滤规则存在这里。
        var defaults: UserDefaults = .standard
        var now: () -> Date = { .now }
        /// 索引写盘前的防抖。
        var saveDelay: Duration = .seconds(1)
        /// 照片库变更通知的防抖。
        var changeDelay: Duration = .milliseconds(350)
        /// 两次反向地理编码之间的间隔（频率限制）。
        var geocodeInterval: Duration = .milliseconds(600)
        /// 地名用的语言（界面语言）。
        var placeLanguage: () -> String = { AppLanguage.current.rawValue }
    }

    private let deps: Dependencies
    private var library: any PhotoLibraryClient { deps.library }

    private(set) var authorization: PHAuthorizationStatus
    private(set) var syncState: SyncState = .idle
    private(set) var hasLoaded = false
    /// 至少完成过一次同步。之前列表为空不代表真的没有日记。
    private(set) var hasSynced = false

    /// 索引可能不对：本次运行里读取出过错，或照片权限刚变过。设置里这时才列出“重建索引”；重建一次就清掉。
    private(set) var indexDoubtful = false

    /// 所有带说明的照片，按 localIdentifier 索引。
    private var entries: [String: DiaryEntry] = [:] {
        didSet {
            trackChanges(from: oldValue)
            rebuildDerived()
        }
    }

    /// 所有写了说明的照片，按照片日期倒序。
    private(set) var diaries: [DiaryEntry] = [] {
        didSet { diariesVersion += 1 }
    }
    @ObservationIgnored private var diariesVersion = 0
    /// 一年回顾按“日记 + 今天”缓存：回顾页每次重绘都要，算一遍要把每一年的日记挑一遍。
    @ObservationIgnored private var yearCache: (version: Int, day: DayStamp, reviews: [YearInReview])?
    /// 标签及数量，按数量排序。
    private(set) var tagCounts: [TagCount] = []

    // 下面这些都由 diaries 派生，在数据变化时算一次，界面直接读，不在每次刷新时遍历全部日记。
    /// 按月分组（列表的月份标题）。
    private(set) var months: [MonthGroup] = []
    /// 日历要显示的月份：写过日记的月份加上本月，倒序。
    private(set) var calendarMonths: [Date] = []
    /// 写过日记的地点，按篇数排列；封面是最近一篇。
    private(set) var places: [PlaceGroup] = []
    /// 那年今日：往年同月同日的照片日记。
    private(set) var onThisDay: [DiaryEntry] = []
    /// 本周（从系统的一周起始日起）每一天是否写过日记。
    private(set) var weekWriting: [WeekDay] = []
    /// 本周写了几段（按说明里的写作日期行计数：一篇里这周追加了两段算两次）。
    private(set) var writtenThisWeek = 0
    /// 本周写过的日记（按说明里的写作日期），给本周回顾用。
    private(set) var weekEntries: [DiaryEntry] = []
    /// 本月写了几段（同上，按写作日期行计数）。
    private(set) var writtenThisMonth = 0
    /// 今年有几天写过（按写作日期，一天写几段也只算一天）。回顾页那幅画下面的数。
    private(set) var daysWrittenThisYear = 0
    /// 今天写了没有：写了，回顾页的太阳才升起来。
    private(set) var wroteToday = false
    private var byDay: [DayStamp: [DiaryEntry]] = [:]
    private var byPlace: [String: [DiaryEntry]] = [:]
    /// 每篇在 diaries 里的位置（列表预取后面几张时用，不必每次从头找）。
    @ObservationIgnored private var positions: [String: Int] = [:]
    private var byTag: [String: [DiaryEntry]] = [:]
    /// 被设置里的说明过滤规则隐藏的照片。
    private var hiddenIDs: Set<String> = []
    /// 派生数据是按哪一天算的；跨天回到前台时重算“那年今日”和本周。
    private var derivedDay: DayStamp

    struct TagCount: Hashable {
        var name: String
        var count: Int
    }

    struct MonthGroup: Hashable, Identifiable {
        var id: String
        var start: Date
        var entries: [DiaryEntry]

        /// 按拍摄的月份（entry.day）分组。给进来的已经从新到旧排好；日记列表和找出来的日记（搜索、标签、地点）都从这里分。
        static func groups(of entries: [DiaryEntry]) -> [MonthGroup] {
            let cal = Calendar.diary
            var months: [MonthGroup] = []
            for entry in entries {
                let d = entry.day, key = "\(d.year)-\(d.month)"
                if months.last?.id == key {
                    months[months.count - 1].entries.append(entry)
                } else {
                    let start = cal.date(from: DateComponents(year: d.year, month: d.month, day: 1)) ?? entry.displayDate
                    months.append(MonthGroup(id: key, start: start, entries: [entry]))
                }
            }
            return months
        }
    }

    struct PlaceGroup: Hashable, Identifiable {
        var name: String
        var count: Int
        var cover: String
        var id: String { name }
    }

    struct WeekDay: Hashable {
        var day: DayStamp
        var wrote: Bool
    }

    private var changeToken: Data? {
        didSet { if changeToken != oldValue { tokenDirty = true } }
    }
    /// changeToken 是在哪种照片权限下拿到的。权限变了（有限 → 完整），之前看不到的照片不会出现在增量里，要全库重读。
    private var tokenAccess: PHAuthorizationStatus? {
        didSet { if tokenAccess != oldValue { tokenDirty = true } }
    }
    private var writtenInApp: Set<String> = []
    /// 本次运行里按哪组标签改写过哪张照片的关键词（防止来回改）。
    private var reconciledTags: [String: Set<String>] = [:]
    /// 地名和邮编：查、缓存、补、换语言重查都在它里面；条目还是这里的（PlaceHost）。
    @ObservationIgnored private let placeResolver: PlaceResolver
    private var observer: AnyObject?
    private var syncTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var pendingIncremental = false
    /// 本 App 写过的照片 → 写入序号。同步是先读、过一会儿才交回主线程的：
    /// 读的时候还没写、交回来时已经写过的照片，同步的结果是旧的，要按照片库现在的内容重读。
    private var localWrites: [String: Int] = [:]
    private var writeSequence = 0
    /// 已有地名是用哪种语言查的（UserDefaults 的键，见 PlaceResolver）。
    static var placeLanguageKey: String { PlaceResolver.languageKey }

    private var database: IndexDatabase?
    private var preparing: Task<(IndexDatabase, IndexDatabase.Loaded), Never>?
    // 自上次保存以来变化的行。保存时只写这些。
    private var dirtyIDs = Set<String>()
    private var removedIDs = Set<String>()
    private var tokenDirty = false
    /// 最近一次保存写了多少行（测试用来确认只写了变化的行；日志在 IndexDatabase.apply 里）。
    private(set) var lastSaveStats: IndexDatabase.Stats?

    init(_ dependencies: Dependencies = Dependencies()) {
        deps = dependencies
        placeResolver = PlaceResolver(namer: dependencies.placeNamer, defaults: dependencies.defaults,
                               interval: dependencies.geocodeInterval, language: dependencies.placeLanguage)
        authorization = dependencies.library.authorizationStatus()
        derivedDay = DayStamp(dependencies.now())
        placeResolver.host = self
    }

    /// 今天是哪一天。
    var today: DayStamp { DayStamp(deps.now()) }

    /// 过了零点：那年今日、本周这些派生数据按新的一天重算。回前台时调用；在后台被叫醒、要拿派生数据出快照之前也调用，
    /// 不然快照是新的日期配昨天的那年今日。
    func refreshDay() {
        if today != derivedDay { rebuildDerived() }
    }

    var isLimited: Bool { authorization == .limited }

    /// 第一次全库读取进行中（没有本地索引时）。之后的启动走增量同步，不算。
    var isFirstScan: Bool {
        guard !hasSynced, case .scanning = syncState else { return false }
        return true
    }
    var canRead: Bool { authorization == .authorized || authorization == .limited }

    // MARK: 启动

    /// App 一启动就在后台打开并读入索引，和第一帧界面的绘制同时进行；start() 直接接着用。
    /// 数据库第一次查询要几百毫秒建立连接，不提前开始就会全算在开屏等待里。
    func prepare() {
        guard preparing == nil else { return }
        let directory = deps.indexDirectory
        // detached：不等主线程有空才开始。
        preparing = Task.detached(priority: .userInitiated) {
            let database = await IndexDatabase.open(directory: directory)
            return (database, await database.load())
        }
    }

    func start() async {
        authorization = library.authorizationStatus()
        Log.app.notice("启动，照片权限 \(self.authorization.rawValue, privacy: .public)")
        guard canRead else { return }
        if !hasLoaded {
            // 打开、读取都在数据库自己的线程上，一次回到主线程。
            prepare()
            guard let (database, loaded) = await preparing?.value else { return }
            // 两处同时调 start()（启动和权限变化）：先回来的那个已经读进来了，后一个不再读一遍。
            guard !hasLoaded else { return }
            self.database = database
            placeResolver.load(loaded.places)
            writtenInApp = Set(loaded.entries.lazy.filter(\.writtenInApp).map(\.id))
            changeToken = loaded.changeToken
            tokenAccess = loaded.tokenAccess.flatMap(PHAuthorizationStatus.init(rawValue:))
            if loaded.failed { indexDoubtful = true }
            entries = Dictionary(loaded.entries.map { ($0.id, $0) }, uniquingKeysWith: { _, b in b })
            // 刚从库里读出来的不算变化。
            clearDirty()
            placeLanguageChanged()
        }
        hasLoaded = true
        registerObserver()
        sync()
    }

    func requestAccess() async {
        authorization = await library.requestAuthorization()
        await start()
    }

    func refreshAuthorization() {
        refreshDay()
        let status = library.authorizationStatus()
        guard status != authorization else { return }
        Log.app.notice("照片权限变为 \(status.rawValue, privacy: .public)")
        authorization = status
        if canRead { Task { await start() } }
    }

    private func registerObserver() {
        guard observer == nil else { return }
        observer = library.observeChanges { [weak self] in self?.scheduleIncremental() }
    }

    // MARK: 同步

    /// 有 token 走增量，否则（或 token 失效）全库重建。同一时刻只有一个同步任务；
    /// 进行中再调用只记下“结束后再增量一次”。
    func sync() {
        guard syncTask == nil else { pendingIncremental = true; return }
        let started = writeSequence
        syncTask = Task {
            if let token = changeToken, tokenAccess == authorization {
                Log.sync.debug("增量同步开始")
                let state = Log.signposter.beginInterval("sync.incremental")
                do {
                    let result = try await library.incremental(since: token)
                    Log.signposter.endInterval("sync.incremental", state)
                    guard !Task.isCancelled else { return }
                    Log.sync.info("增量同步：更新 \(result.updated.count)，移除 \(result.removed.count)")
                    apply(result, writesSince: started)
                } catch {
                    Log.signposter.endInterval("sync.incremental", state)
                    guard !Task.isCancelled else { return }
                    Log.sync.notice("增量同步失败，改为全量读取：\(error, privacy: .public)")
                    indexDoubtful = true
                    await fullScan()
                }
            } else {
                if changeToken != nil {
                    Log.sync.notice("照片权限变了（\(self.tokenAccess?.rawValue ?? -1, privacy: .public) → \(self.authorization.rawValue, privacy: .public)），全量读取")
                    indexDoubtful = true
                }
                await fullScan()
            }
            // 被 rebuildIndex 取消的任务已经被新任务取代，不能再动任何状态（包括 syncTask）。
            guard !Task.isCancelled else { return }
            syncTask = nil
            hasSynced = true
            // 这次同步开始前的写入已经不会再被旧结果盖掉了。
            localWrites = localWrites.filter { $0.value > started }
            if pendingIncremental {
                pendingIncremental = false
                sync()
            }
        }
    }

    func rebuildIndex() {
        Log.sync.notice("手动重建索引")
        indexDoubtful = false
        syncTask?.cancel()
        syncTask = nil
        changeToken = nil
        sync()
    }

    private var incrementalDebounce: Task<Void, Never>?

    private func scheduleIncremental() {
        incrementalDebounce?.cancel()
        incrementalDebounce = Task {
            try? await Task.sleep(for: deps.changeDelay)
            guard !Task.isCancelled else { return }
            sync()
        }
    }

    private func fullScan() async {
        let state = Log.signposter.beginInterval("sync.fullScan")
        defer { Log.signposter.endInterval("sync.fullScan", state) }
        let access = authorization
        let started = writeSequence
        var fresh: [String: DiaryEntry] = [:]
        for await event in library.fullScan() {
            switch event {
            case .started(let total):
                Log.sync.info("全量读取开始：\(total) 张照片")
                syncState = .scanning(processed: 0, total: total)
            case .batch(let processed, let found):
                var decorated: [(String, DiaryEntry)] = []
                for var entry in found {
                    decorate(&entry)
                    fresh[entry.id] = entry
                    decorated.append((entry.id, entry))
                }
                if case .scanning(_, let total) = syncState {
                    syncState = .scanning(processed: processed, total: total)
                }
                // 建好的部分先可用。读取开始后本 App 写过的照片不拿旧结果盖掉；和索引里一样的不再写一遍
                // （重建索引时大多一样，每批都赋值会让整个列表、日历跟着重算）。
                let written = writes(since: started)
                decorated.removeAll { written.contains($0.0) || entries[$0.0] == $0.1 }
                if !decorated.isEmpty {
                    entries.merge(decorated, uniquingKeysWith: { _, b in b })
                }
            case .finished(let token):
                if let token {
                    Log.sync.info("全量读取完成：\(fresh.count) 篇日记")
                    reread(writes(since: started), into: &fresh)
                    if fresh != entries { entries = fresh }
                    changeToken = token
                    tokenAccess = access
                }
            }
        }
        // 被取消：读到一半的结果不保存、不改写关键词，进度由接手的新任务更新。
        guard !Task.isCancelled else {
            Log.sync.notice("全量读取被取消，已读到 \(fresh.count) 篇")
            return
        }
        syncState = .idle
        scheduleSave()
        afterSync(ids: Array(entries.keys))
    }

    private func apply(_ result: LibraryScanner.IncrementalResult, writesSince started: Int) {
        var copy = entries
        for id in result.removed { copy.removeValue(forKey: id) }
        for var entry in result.updated {
            decorate(&entry)
            copy[entry.id] = entry
        }
        reread(writes(since: started), into: &copy)
        // 没有变化时不重写索引（每次启动都会走一遍增量）；地名补查照常进行。
        let entriesChanged = copy != entries
        let changed = entriesChanged || result.token != changeToken
        if entriesChanged { entries = copy }
        changeToken = result.token
        if changed { scheduleSave() }
        afterSync(ids: result.updated.map(\.id))
    }

    /// 同步开始之后本 App 写过的照片。
    private func writes(since started: Int) -> Set<String> {
        Set(localWrites.compactMap { $0.value > started ? $0.key : nil })
    }

    /// 同步读到的可能是写入之前的样子：这些照片按照片库现在的内容重读（不是简单跳过，免得漏掉同一时间在别处的修改）。
    private func reread(_ ids: Set<String>, into copy: inout [String: DiaryEntry]) {
        guard !ids.isEmpty else { return }
        let fetched = library.fetchEntries(ids: Array(ids))
        for id in ids { copy.removeValue(forKey: id) }
        for var entry in fetched {
            decorate(&entry)
            copy[entry.id] = entry
        }
        Log.sync.debug("同步期间本 App 写过 \(ids.count) 张，按现在的照片库重读")
    }

    private func noteLocalWrite(_ ids: some Sequence<String>) {
        writeSequence += 1
        for id in ids { localWrites[id] = writeSequence }
    }

    /// 补上本地才有的信息：曾在本 App 写过、地点名称。
    private func decorate(_ entry: inout DiaryEntry) {
        entry.writtenInApp = writtenInApp.contains(entry.id)
        if let old = entries[entry.id], old.latitude == entry.latitude, old.longitude == entry.longitude {
            entry.placeName = old.placeName
            entry.postalCode = old.postalCode
            entry.timeZoneID = old.timeZoneID
        }
        placeResolver.fill(&entry)
    }

    private func afterSync(ids: [String]) {
        // 关键词由说明里的标签生成。说明里没有标签、也没在本 App 写过的照片不动，
        // 以免抹掉 Lightroom 等导入时自带的关键词。
        // 同一张照片按同一组标签只改一次：万一照片库把关键词规范化了（大小写、全角），两边永远对不上，不能来回改个没完。
        let mismatched = ids.compactMap { entries[$0] }.filter {
            (!$0.tags.isEmpty || $0.writtenInApp) && Set($0.keywords) != Set($0.tags)
                && reconciledTags.updateValue(Set($0.tags), forKey: $0.id) != Set($0.tags)
        }.map(\.id)
        if !mismatched.isEmpty {
            Log.library.info("按标签改写关键词：\(mismatched.count) 张")
            Task { [library] in
                do {
                    try await library.reconcileKeywords(ids: mismatched)
                } catch {
                    Log.library.error("改写关键词失败：\(error, privacy: .public)")
                }
            }
        }
        placeResolver.resolve()
    }

    // MARK: 写入

    enum WriteMode: Equatable {
        case new, append, edit
    }

    /// 写日记 / 追加感想 / 编辑整条说明。成功后立即更新索引。
    /// 追加时以照片库里现在的说明为准：索引可能还是旧的（在 Mac 上刚改过、增量同步还没回来），拿旧的拼接会盖掉别处的修改。
    func save(text: String, mode: WriteMode, for id: String) async throws {
        let caption: String?
        switch mode {
        case .new, .append:
            let existing = await library.currentCaption(for: id)
            caption = CaptionFormat.appending(text, to: existing, on: today,
                                              hidden: CaptionFilter.matcher(defaults: deps.defaults))
        case .edit:
            caption = CaptionFormat.finalizingEdit(text, on: today)
        }
        do {
            try await library.write([id: caption])
        } catch {
            Log.library.error("写入说明失败（\(String(describing: mode), privacy: .public)）：\(error, privacy: .public)")
            throw error
        }
        Log.library.info("写入说明（\(String(describing: mode), privacy: .public)）\(id)")
        if caption != nil { writtenInApp.insert(id) } else { writtenInApp.remove(id) }
        refresh(ids: [id])
    }

    /// 给一篇日记补一个标签（采纳建议）。写在最后一段末尾，关键词随后照常同步。以照片库里现在的说明为准。
    func addTag(_ tag: String, to id: String) async throws {
        guard let existing = await library.currentCaption(for: id) else { return }
        let caption = CaptionFormat.addingTag(tag, to: existing)
        guard caption != existing else { return }
        do {
            try await library.write([id: caption])
        } catch {
            Log.library.error("补标签失败：\(error, privacy: .public)")
            throw error
        }
        Log.library.info("补标签 \(id)")
        writtenInApp.insert(id)
        refresh(ids: [id])
    }

    /// 标签改名或合并：一次修改所有相关照片。按照片库里现在的说明改；改不了的（共享相簿里别人的照片）、已经删掉的跳过，其余照改。
    func renameTags(_ olds: Set<String>, to new: String) async throws {
        let affected = diaries.filter { !olds.isDisjoint(with: $0.tags) }.map(\.id)
        var captions: [String: String?] = [:]
        for entry in library.fetchEntries(ids: affected) {
            var caption = entry.caption
            for old in olds { caption = CaptionFormat.renamingTag(old, to: new, in: caption) }
            if caption != entry.caption { captions[entry.id] = caption }
        }
        do {
            do {
                try await library.write(captions)
            } catch let error as LibraryScanner.WriteError {
                let skipped: Set<String>
                switch error {
                case .missing(let ids), .notEditable(let ids): skipped = ids
                }
                captions = captions.filter { !skipped.contains($0.key) }
                guard !captions.isEmpty else { throw error }
                Log.library.notice("标签改名跳过 \(skipped.count) 张写不了的照片")
                try await library.write(captions)
            }
        } catch {
            Log.library.error("标签改名失败（\(captions.count) 张）：\(error, privacy: .public)")
            throw error
        }
        Log.library.info("标签改名：\(olds.count) 个标签，\(captions.count) 张照片")
        refresh(ids: Array(Set(affected)))
    }

    func delete(id: String) async throws {
        do {
            try await library.delete(ids: [id])
        } catch {
            Log.library.error("删除照片失败：\(error, privacy: .public)")
            throw error
        }
        Log.library.info("删除照片 \(id)")
        noteLocalWrite([id])
        entries.removeValue(forKey: id)
        scheduleSave()
    }

    private func refresh(ids: [String]) {
        noteLocalWrite(ids)
        var copy = entries
        let fetched = library.fetchEntries(ids: ids)
        let found = Set(fetched.map(\.id))
        for id in ids where !found.contains(id) { copy.removeValue(forKey: id) }
        for var entry in fetched {
            decorate(&entry)
            copy[entry.id] = entry
        }
        entries = copy
        scheduleSave()
        placeResolver.resolve()
    }

    /// 照片库里现在的说明（不经过索引，在后台读）。
    func currentCaption(for id: String) async -> String? {
        await library.currentCaption(for: id)
    }

    // MARK: 派生数据

    private func rebuildDerived() {
        let signpost = Log.signposter.beginInterval("store.rebuildDerived")
        defer { Log.signposter.endInterval("store.rebuildDerived", signpost) }
        let now = deps.now()
        let today = DayStamp(now)
        derivedDay = today
        let hidden = CaptionFilter.matcher(defaults: deps.defaults)
        var hiddenIDs = Set<String>()
        var visible: [DiaryEntry] = []
        visible.reserveCapacity(entries.count)
        for entry in entries.values {
            if hidden(entry.caption) { hiddenIDs.insert(entry.id) } else { visible.append(entry) }
        }
        visible.sort(by: DiaryEntry.newestFirst)

        var counts: [String: Int] = [:]
        var byTag: [String: [DiaryEntry]] = [:]
        var byDay: [DayStamp: [DiaryEntry]] = [:]
        var byPlace: [String: [DiaryEntry]] = [:]
        let months = MonthGroup.groups(of: visible)
        var placeCounts: [String: (count: Int, cover: String)] = [:]
        var placeOrder: [String] = []
        var writing = Set<DayStamp>()
        var onThisDay: [DiaryEntry] = []
        var writtenThisMonth = 0
        let cal = Calendar.diary

        for entry in visible {
            for tag in entry.tags {
                counts[tag, default: 0] += 1
                byTag[tag, default: []].append(entry)
            }
            let d = entry.day
            byDay[d, default: []].append(entry)
            if let place = entry.placeName {
                byPlace[place, default: []].append(entry)
                if let p = placeCounts[place] { placeCounts[place] = (p.count + 1, p.cover) }
                else { placeCounts[place] = (1, entry.id); placeOrder.append(place) }
            }
            if d.isOnThisDay(of: today) { onThisDay.append(entry) }
            for w in entry.writingDays {
                writing.insert(w)
                if w.year == today.year && w.month == today.month { writtenThisMonth += 1 }
            }
        }

        let week = cal.week(containing: now).map { WeekDay(day: $0, wrote: writing.contains($0)) }
        let weekDays = Set(week.map(\.day))
        let writtenThisWeek = visible.reduce(0) { $0 + $1.writingDays.filter(weekDays.contains).count }
        let weekEntries = visible.filter { $0.writingDays.contains(where: weekDays.contains) }

        let thisMonth = cal.dateInterval(of: .month, for: now)?.start ?? now
        var calendarMonths = months.map(\.start)
        if !calendarMonths.contains(thisMonth) { calendarMonths.append(thisMonth) }
        calendarMonths.sort(by: >)

        // 只在真的变了时才赋值：Observation 每次赋值都会让读它的界面重新计算。
        func update<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<DiaryStore, T>, _ value: T) {
            if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
        }
        update(\.diaries, visible)
        update(\.tagCounts, counts.map { TagCount(name: $0.key, count: $0.value) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) })
        update(\.byTag, byTag)
        update(\.byDay, byDay)
        update(\.byPlace, byPlace)
        positions = Dictionary(visible.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        update(\.months, months)
        update(\.calendarMonths, calendarMonths)
        update(\.places, placeOrder.map { PlaceGroup(name: $0, count: placeCounts[$0]!.count, cover: placeCounts[$0]!.cover) }
            .sorted { $0.count > $1.count })
        update(\.onThisDay, onThisDay)
        update(\.weekWriting, week)
        update(\.weekEntries, weekEntries)
        update(\.writtenThisWeek, writtenThisWeek)
        update(\.writtenThisMonth, writtenThisMonth)
        update(\.daysWrittenThisYear, writing.count { $0.year == today.year })
        update(\.wroteToday, writing.contains(today))
        update(\.hiddenIDs, hiddenIDs)
    }

    /// 被设置里的说明过滤规则隐藏的照片不算日记。
    func entry(_ id: String) -> DiaryEntry? {
        guard let entry = entries[id], !hiddenIDs.contains(id) else { return nil }
        return entry
    }

    /// 给这张照片写：还没有日记是新写，有了是追加感想。
    func writeMode(for id: String) -> WriteMode { entry(id) == nil ? .new : .append }

    /// 设置里改了说明过滤规则后，重新整理列表。
    func captionFilterChanged() { rebuildDerived() }

    /// 系统的一周起始日变了，本周写作要按新的一周重算。
    func weekStartChanged() { rebuildDerived() }

    /// 系统时区变了（旅行时 App 留在后台）：照片日期按新时区重算，“今天”、那年今日、本周跟着重算。
    func timeZoneChanged() {
        var copy = entries
        for id in copy.keys where copy[id]?.timeZoneID == nil { copy[id]?.timeZoneChanged() }
        if copy != entries { entries = copy } else { rebuildDerived() }
    }

    /// 索引里出现多次的短说明（不像日记的那种），给设置里的过滤规则做建议。
    ///
    /// 按隐藏规则的匹配方式（忽略首尾空白和大小写）归并：“IMG”和“img”是同一条，张数是隐藏后真正会少掉的照片数；
    /// 显示用其中最常见的写法。
    func frequentShortCaptions(limit: Int = 8) -> [(caption: String, count: Int)] {
        var groups: [String: (total: Int, spellings: [String: Int])] = [:]
        for entry in entries.values where !hiddenIDs.contains(entry.id) {
            let text = entry.caption.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.count <= 12, !text.contains("\n"), entry.writingDays.isEmpty else { continue }
            let key = CaptionFilter.normalized(text)
            groups[key, default: (0, [:])].total += 1
            groups[key]!.spellings[text, default: 0] += 1
        }
        return groups.values.filter { $0.total >= 2 }
            .map { group in
                let spelling = group.spellings.max { ($0.value, $1.key) < ($1.value, $0.key) }!.key
                return (caption: spelling, count: group.total)
            }
            .sorted { ($0.count, $1.caption) > ($1.count, $0.caption) }
            .prefix(limit)
            .map { $0 }
    }

    /// 每条隐藏规则各隐藏了几张照片，按规则的规范化文字索引。
    func hiddenCaptionCounts() -> [String: Int] {
        var counts: [String: Int] = [:]
        for id in hiddenIDs {
            guard let caption = entries[id]?.caption else { continue }
            counts[CaptionFilter.normalized(caption), default: 0] += 1
        }
        return counts
    }

    var allTags: [String] { tagCounts.map(\.name) }

    /// 所有可以打开的一年回顾（见 YearInReview.all），日记没变就用上次算好的。
    func yearReviews(today: DayStamp = .today) -> [YearInReview] {
        let diaries = self.diaries  // 读一下，界面才会在日记变了时跟着更新
        if let cache = yearCache, cache.version == diariesVersion, cache.day == today { return cache.reviews }
        let reviews = YearInReview.all(entries: diaries, today: today)
        yearCache = (diariesVersion, today, reviews)
        return reviews
    }

    /// 这篇是当年的第几篇（分享图上的面值）：按时间从早到晚数，第一篇是 1。
    func numberInYear(_ id: String) -> Int? {
        guard let index = positions[id] else { return nil }
        // 新的在前：当年的连在一起，数到这一年的最后一篇（最早的那篇）为止。
        let year = diaries[index].day.year
        return diaries[index...].prefix { $0.day.year == year }.count
    }

    func entries(tagged tag: String) -> [DiaryEntry] { byTag[tag] ?? [] }

    func entries(on day: DayStamp) -> [DiaryEntry] { byDay[day] ?? [] }

    func entries(at place: String) -> [DiaryEntry] { byPlace[place] ?? [] }

    /// 列表里排在这一篇后面的几篇。
    func entries(after id: String, count: Int) -> [DiaryEntry] {
        guard let index = positions[id] else { return [] }
        return Array(diaries[(index + 1)..<min(index + 1 + count, diaries.count)])
    }

    /// 按日期筛，筛的是显示的那一天（`day`，拍摄地的日历日）：卡片和邮戳上写着 11 月 1 日的，筛 11 月 1 日就有它。两头的日子都算在内。
    func search(text: String, tags: [String], days: ClosedRange<DayStamp>?) -> [DiaryEntry] {
        let needle = text.trimmingCharacters(in: .whitespaces)
        return diaries.filter { e in
            if !tags.allSatisfy(e.tags.contains) { return false }
            if let days, !days.contains(e.day) { return false }
            if needle.isEmpty { return true }
            return e.caption.containsLoosely(needle) || e.placeName?.containsLoosely(needle) == true
        }
    }

    /// 模型拆出来的条件：关键词任一命中即可，标签都要有，地点、日期照旧。
    func search(_ filter: SearchFilter) -> [DiaryEntry] {
        diaries.filter { e in
            if !filter.tags.allSatisfy(e.tags.contains) { return false }
            if let place = filter.place, e.placeName != place { return false }
            if let days = filter.days, !days.contains(e.day) { return false }
            if filter.keywords.isEmpty { return true }
            return filter.keywords.contains { word in
                e.caption.containsLoosely(word) || e.placeName?.containsLoosely(word) == true
            }
        }
    }

    // MARK: 地名和邮编（PlaceResolver）

    /// 地名跟着界面语言：换了就丢掉旧地名，按新语言重新查。
    func placeLanguageChanged() {
        placeResolver.languageChanged(anyNamed: entries.values.contains { $0.placeName != nil })
    }

    /// 列表里出现了一篇还没有邮编的。
    func needsPostalCode(_ entry: DiaryEntry) { placeResolver.needsPostalCode(entry) }

    // MARK: 持久化

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: deps.saveDelay)
            guard !Task.isCancelled else { return }
            await persist()
        }
    }

    /// 不等防抖立即保存。进入后台时调用：之后随时可能被系统结束。
    func saveNow() async {
        guard hasLoaded else { return }
        saveTask?.cancel()
        saveTask = nil
        await persist()
    }

    /// 正在写库的那一批。
    private var writing: Task<Void, Never>?

    /// 只把上次保存以来变化的行写进数据库。一次只写一批：上一批还在写，就等它写完再取这一批的变化。
    /// 两批交错的话，后一批取变化时前一批的结果还没回来——换语言后“清掉旧地名”会被带两次，第二次把第一次刚写进去的新地名删掉。
    private func persist() async {
        while let writing { await writing.value }
        guard let database, hasPendingChanges else { return }
        // 写库的那一段不跟着调用方取消：防抖的保存被新的一次顶掉时，已经开始写的要写完。
        let batch = Task {
            await write(to: database)
            writing = nil
        }
        writing = batch
        await batch.value
    }

    private func write(to database: IndexDatabase) async {
        let found = placeResolver.takeChanges()
        var changes = IndexDatabase.Changes(changeToken: changeToken, tokenAccess: tokenAccess?.rawValue, places: found.places)
        changes.upserts = dirtyIDs.compactMap { entries[$0] }
        changes.deletions = removedIDs
        changes.clearsPlaces = found.clearedFor != nil
        clearDirty()
        do {
            lastSaveStats = try await database.apply(changes)
            placeResolver.saved(found)
        } catch {
            Log.index.error("保存索引失败，下次再试：\(error, privacy: .public)")
            // 没写进去的变化放回去（期间又有新变化的以新的为准）。
            for entry in changes.upserts where !removedIDs.contains(entry.id) { dirtyIDs.insert(entry.id) }
            removedIDs.formUnion(changes.deletions.subtracting(dirtyIDs))
            placeResolver.restore(found)
            tokenDirty = true
        }
    }

    private var hasPendingChanges: Bool {
        !dirtyIDs.isEmpty || !removedIDs.isEmpty || tokenDirty || placeResolver.hasPendingChanges
    }

    private func clearDirty() {
        dirtyIDs.removeAll()
        removedIDs.removeAll()
        tokenDirty = false
    }

    /// entries 每次赋值后找出变了的行：新增和修改的记进 dirtyIDs，没了的记进 removedIDs。
    private func trackChanges(from old: [String: DiaryEntry]) {
        for (id, entry) in entries where old[id] != entry {
            dirtyIDs.insert(id)
            removedIDs.remove(id)
        }
        for id in old.keys where entries[id] == nil {
            removedIDs.insert(id)
            dirtyIDs.remove(id)
        }
    }

    // MARK: 导出

    func markdownExport() -> String {
        var out = "# \(String(localized: "照片日记", bundle: .app, locale: .app))\n\n"
        for e in diaries.reversed() {
            var title = DiaryDates.fullWithWeekday(e.displayDate)
            if let place = e.placeName { title += " · \(place)" }
            out += "## \(title)\n\n\(e.caption)\n\n"
        }
        return out
    }
}

extension DiaryStore: PlaceHost {
    func updateEntries(_ change: (inout [String: DiaryEntry]) -> Void) {
        var copy = entries
        change(&copy)
        entries = copy
    }
}
