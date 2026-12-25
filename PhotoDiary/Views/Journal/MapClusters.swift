import MapKit

/// 地图上的一个点：离得近的几篇并成一个，显示最新那篇的照片，下面的纸边上印着篇数（`MapStamp`）。
///
/// 每篇一个标注的话，切到地图时要一次建出全部标注、取全部缩略图，几百篇就卡半秒；
/// 并起来以后屏幕上最多几十个点。放大地图时按新的范围重新分，点就散开了。
nonisolated struct MapCluster: Identifiable, Sendable {
    /// 最新的那篇：照片显示它，只有一篇时点进去就是它。
    let lead: DiaryEntry
    let count: Int
    /// 这几篇占的范围：点一下放大到这里，它们就分开了。
    let rect: MKMapRect
    /// 这几篇都在同一个地名时是那个地名。
    let place: String?
    /// 并进来的是哪几篇：连票按它找自己的那枚票。
    var members: [String] = []

    var id: String { lead.id }
    var coordinate: CLLocationCoordinate2D { lead.coordinate ?? CLLocationCoordinate2D() }

    /// 点这个点该做什么。
    enum Action: Equatable {
        case open(String)
        case place(String)
        case zoom(MKMapRect)

        static func == (a: Action, b: Action) -> Bool {
            switch (a, b) {
            case (.open(let x), .open(let y)), (.place(let x), .place(let y)): x == y
            case (.zoom(let x), .zoom(let y)): MKMapRectEqualToRect(x, y)
            default: false
            }
        }
    }

    /// 一篇：打开它。几篇挤在一处（放大也分不开）：有共同的地名就打开这个地点的列表，没有就打开最新那篇。
    /// 其余：放大到它们占的范围，四周留出余地，最小也有几百米见方。
    var action: Action {
        if count == 1 { return .open(lead.id) }
        let minSide = MKMapPointsPerMeterAtLatitude(coordinate.latitude) * MapClustering.minZoomMeters
        if rect.size.width < minSide / 4 && rect.size.height < minSide / 4 {
            return place.map(Action.place) ?? .open(lead.id)
        }
        let side = max(rect.size.width, rect.size.height) * 1.4
        let target = max(side, minSide)
        let padded = rect.insetBy(dx: -(target - rect.size.width) / 2, dy: -(target - rect.size.height) / 2)
        return .zoom(padded)
    }
}

nonisolated enum MapClustering {
    /// 一个点大约占的屏幕宽度（一枚票 54×64，见 `MapStampLayout`）。
    static let cellPoints: CGFloat = 64
    /// 放大时最小看到这么大一片（米）。
    static let minZoomMeters: Double = 400

    /// 把带位置的日记并成点。`visible` 是地图当前看到的范围，`columns` 是横向能放几个点。
    /// 从最新的一篇起：离已有的点不到一格（横竖都不到）就并进去，否则自己成一个新点。
    /// 这样每个点的照片就是里面最新的一篇，挨得近的不会因为正好落在两格的分界上被拆开，点和点之间至少隔一格。
    /// 只返回看得到的范围附近（四周各多半屏）的点，拖动时边上的点已经在了。
    /// `front`：连票上抬起的那一处的日记先排，那一处总有自己的一枚票。
    static func clusters(_ entries: [DiaryEntry], visible: MKMapRect, columns: Double, front: Set<String> = []) -> [MapCluster] {
        guard !visible.isNull, visible.size.width > 0, columns >= 1 else { return [] }
        let cell = visible.size.width / columns
        let margin = visible.insetBy(dx: -visible.size.width / 2, dy: -visible.size.height / 2)

        struct Key: Hashable { let x: Int; let y: Int }
        struct Group { let lead: DiaryEntry; let point: MKMapPoint; var count: Int; var rect: MKMapRect; var places: Set<String?>; var members: [String] }
        var groups: [Group] = []
        // 按格子记下每个点的位置，找附近的点只看周围九格。
        var index: [Key: [Int]] = [:]
        func key(_ point: MKMapPoint) -> Key {
            Key(x: Int((point.x / cell).rounded(.down)), y: Int((point.y / cell).rounded(.down)))
        }

        for entry in entries.sorted(by: { (front.contains($0.id) ? 1 : 0, $0.sortDate) > (front.contains($1.id) ? 1 : 0, $1.sortDate) }) {
            guard let coordinate = entry.coordinate, CLLocationCoordinate2DIsValid(coordinate) else { continue }
            let point = MKMapPoint(coordinate)
            guard margin.contains(point) else { continue }
            let home = key(point)
            var nearest: (index: Int, distance: Double)?
            for dx in -1...1 {
                for dy in -1...1 {
                    for i in index[Key(x: home.x + dx, y: home.y + dy)] ?? [] {
                        let lead = groups[i].point
                        let distance = max(abs(lead.x - point.x), abs(lead.y - point.y))
                        if distance < cell, distance < nearest?.distance ?? .infinity { nearest = (i, distance) }
                    }
                }
            }
            let here = MKMapRect(origin: point, size: MKMapSize(width: 0, height: 0))
            if let nearest {
                groups[nearest.index].count += 1
                groups[nearest.index].rect = groups[nearest.index].rect.union(here)
                groups[nearest.index].places.insert(entry.placeName)
                groups[nearest.index].members.append(entry.id)
            } else {
                index[home, default: []].append(groups.count)
                groups.append(Group(lead: entry, point: point, count: 1, rect: here, places: [entry.placeName], members: [entry.id]))
            }
        }
        return groups.map { group in
            let place = group.places.count == 1 ? group.places.first ?? nil : nil
            return MapCluster(lead: group.lead, count: group.count, rect: group.rect, place: place, members: group.members)
        }
    }

    /// 第一次打开地图时看到的范围：全部带位置的日记，四周留一点；只有一处时也有几公里见方。
    static func initialRect(_ entries: [DiaryEntry]) -> MKMapRect {
        let bounds = entries.reduce(MKMapRect.null) { rect, entry in
            guard let coordinate = entry.coordinate, CLLocationCoordinate2DIsValid(coordinate) else { return rect }
            return rect.union(MKMapRect(origin: MKMapPoint(coordinate), size: MKMapSize(width: 0, height: 0)))
        }
        guard !bounds.isNull else { return .world }
        let minSide = MKMapPointsPerMeterAtLatitude(bounds.origin.coordinate.latitude) * minZoomMeters * 5
        let width = max(bounds.size.width * 1.2, minSide)
        let height = max(bounds.size.height * 1.2, minSide)
        return bounds.insetBy(dx: -(width - bounds.size.width) / 2, dy: -(height - bounds.size.height) / 2)
    }

    /// “在地图上看”某一篇：以它为中心、一公里见方。没有位置时返回 nil。
    static func focusRect(_ entry: DiaryEntry) -> MKMapRect? {
        guard let coordinate = entry.coordinate, CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        let center = MKMapPoint(coordinate)
        let side = MKMapPointsPerMeterAtLatitude(coordinate.latitude) * minZoomMeters * 2.5
        return MKMapRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }

    /// 地图缩到最小时，整个世界大约这么宽（pt）：屏幕比它窄，一屏就只看得到世界的一部分。
    /// 实测 390 pt 宽的手机最多看到一百来度经度；取保守一点的数，宁可少框几篇。
    static let worldPointsAtMinZoom: Double = 1600
    /// 开场范围比这些日记占的地方大多少。
    static let openingPadding: Double = 1.5

    /// 日记分布得太开、一屏放不下时（跨了几个大洲），第一次打开地图看哪里：
    /// 最新那篇，加上离它最近、还能一起放进一屏的那些。全部放得下时返回 nil（见 homeRect）。
    /// 不这样的话地图会停在所有日记的正中间，那里常常是海，一个点都看不到。
    static func openingRect(_ entries: [DiaryEntry], viewSize: CGSize) -> MKMapRect? {
        guard viewSize.width > 0, viewSize.height > 0 else { return nil }
        let points: [(entry: DiaryEntry, point: MKMapPoint)] = entries.compactMap { entry in
            guard let coordinate = entry.coordinate, CLLocationCoordinate2DIsValid(coordinate) else { return nil }
            return (entry, MKMapPoint(coordinate))
        }
        guard let latest = points.max(by: { $0.entry.sortDate < $1.entry.sortDate }) else { return nil }
        let maxWidth = MKMapRect.world.size.width * min(1, viewSize.width / worldPointsAtMinZoom)
        let maxHeight = maxWidth * viewSize.height / viewSize.width
        func fits(_ rect: MKMapRect) -> Bool {
            rect.size.width * openingPadding <= maxWidth && rect.size.height * openingPadding <= maxHeight
        }

        var bounds = MKMapRect(origin: latest.point, size: MKMapSize(width: 0, height: 0))
        var kept = [latest.entry]
        let byDistance = points.filter { $0.entry.id != latest.entry.id }.sorted {
            hypot($0.point.x - latest.point.x, $0.point.y - latest.point.y) < hypot($1.point.x - latest.point.x, $1.point.y - latest.point.y)
        }
        for item in byDistance {
            let grown = bounds.union(MKMapRect(origin: item.point, size: MKMapSize(width: 0, height: 0)))
            guard fits(grown) else { break }
            bounds = grown
            kept.append(item.entry)
        }
        guard kept.count < points.count else { return nil }
        return roomy(kept)
    }

    /// 四周比 initialRect 多留一些：点的照片有 54 pt 宽，贴着边会被屏幕切掉半张。
    private static func roomy(_ entries: [DiaryEntry]) -> MKMapRect {
        let rect = initialRect(entries)
        let extra = (openingPadding / 1.2 - 1) / 2
        return rect.insetBy(dx: -rect.size.width * extra, dy: -rect.size.height * extra)
    }

    /// 刚打开地图、回到全部标注时看哪里。
    static func homeRect(_ entries: [DiaryEntry], viewSize: CGSize) -> MKMapRect {
        openingRect(entries, viewSize: viewSize) ?? roomy(entries)
    }

    /// 刚打开地图时看得到的标注，现在有没有跑出屏幕的。
    static func isAway(_ entries: [DiaryEntry], visible: MKMapRect, viewSize: CGSize) -> Bool {
        let points = entries.compactMap(\.coordinate).filter(CLLocationCoordinate2DIsValid).map(MKMapPoint.init)
        guard !points.isEmpty else { return false }
        let home = homeRect(entries, viewSize: viewSize)
        return points.contains { home.contains($0) && !visible.contains($0) }
    }
}
