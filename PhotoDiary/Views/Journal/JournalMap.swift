import MapKit
import SwiftUI

/// 地图视图：自己画的一张地图，写过日记的每一处插一枚票。点哪一枚，地图飞到那一处，底下出它的一张票；点别处票收回去。
struct JournalMap<More: View>: View {
    /// 画面上没有标题，念给 VoiceOver。
    let title: String
    /// 右上角的“更多”：手机上由地图自己摆。
    @ViewBuilder let more: More
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoomNamespace) private var namespace
    @ScaledMetric(relativeTo: .callout) private var type: CGFloat = 1
    @State private var eye = MapEye()
    @State private var insets = EdgeInsets()
    @State private var size = CGSize.zero
    /// 选中的那一处：图上它的票抬起来，底下出它的那张票。
    @State private var raised: String?
    /// 手指正按着哪一枚票。
    @State private var pressed: String?
    /// 选过地方、从“在地图上看”来的：镜头归用户，日记再读进来也不自己框。
    @State private var framed = false
    /// 上次开场时的镜头：日记还没读进来时先照着它画海陆。
    @AppStorage(JournalMode.mapHomeKey) private var lastHome = ""
    /// 点了几次票，配触感用。
    @State private var taps = 0

    var body: some View {
        let located = store.diaries.filter { $0.coordinate != nil }, places = MapPlace.all(located)
        let pins = pins(located, places), chosen = places.first { $0.id == raised }
        DiaryMap(eye: eye, bottom: insets.bottom + (places.isEmpty ? 0 : stripBottom(collapsed: router.tabBarCollapsed) + (chosen == nil ? 0 : ticket.height + 6)),
                 touches: MapTouches(hit: { hit($0, pins) }, press: { pressed = $0 }, tap: { id in pins.first { $0.id == id }.map { tap($0, places) } },
                                     blank: { raised = nil }))
            .ignoresSafeArea()
            // 一处都没有时地图退到后面，小票和那句话读得清；地图照样能拖。
            .overlay { if places.isEmpty, store.hasLoaded { Color.canvas.opacity(0.8).ignoresSafeArea().allowsHitTesting(false) } }
            .overlay {
                // 票叠在地图上面，触摸让给地图：从票上也能开始拖。
                MapPins(eye: eye, pins: pins, pressed: pressed, namespace: namespace) { tap($0, places) }
                    .allowsHitTesting(false)
                    // 票挪到时间、电量底下时淡掉：地图本身是平涂的，字压在上面读得清。
                    .mask {
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.12), .black], startPoint: .top, endPoint: .bottom)
                                .frame(height: insets.top + 6)
                            Color.black
                        }
                    }
                    .ignoresSafeArea()
            }
            .overlay(alignment: ticket.wide ? .bottomLeading : .bottom) {
                ZStack {
                    if let chosen {
                        Button { open(chosen) } label: { MapTicket(place: chosen, layout: ticket) }
                            .buttonStyle(.card)
                            .id(chosen.id)
                            // 从底下递上来；换一处时新的一张盖着旧的上来。
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                    }
                }
                .padding(.horizontal, MapTicketLayout.margin)
                .padding(.bottom, stripBottom(collapsed: router.tabBarCollapsed))
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : .move, value: raised)
                // 标签栏收起、展开时跟着它一起走。
                .animation(reduceMotion ? nil : .move, value: router.tabBarCollapsed)
            }
            .overlay(alignment: .top) {
                let away = isAway(places, located)
                HStack {
                    // 和列表顶上的月份落在同一处：换视图时标题不跳。
                    if !places.isEmpty { MapTitle(places: places.count, count: located.count).padding(.leading, 4).offset(y: 4) }
                    Color.clear
                        .frame(height: 30)
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: title))
                        .accessibilityAddTraits([.isHeader, .isStaticText])
                        .accessibilitySortPriority(1)
                    // 有票跑出屏幕了才有：一枚纸钮，回到全部地点。
                    if away {
                        Button("显示全部地点", glyph: "map.all") {
                            raised = nil
                            eye.fly(to: home(located), by: travel)
                        }
                        .buttonStyle(.paperDisc)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                    }
                    more.buttonStyle(.paperDisc)
                }
                .frame(height: 44)
                .padding(.horizontal, 16)
                .animation(reduceMotion ? nil : .ticket, value: away)
            }
            .overlay { if places.isEmpty, store.hasLoaded { empty } }
            .onGeometryChange(for: MapRoom.self, of: { MapRoom(size: $0.size, insets: $0.safeAreaInsets) }) { room in
                insets = room.insets
                size = CGSize(width: room.size.width + room.insets.leading + room.insets.trailing, height: room.size.height + room.insets.top + room.insets.bottom)
                frame(located)
            }
            // 日记还在读进来：没动过地图就跟着重新框。
            .onChange(of: located.count) { frame(located) }
            // 长按菜单的“在地图上看”：居中到那一篇，底下出它那一处的票。刚换到地图时直接定位，已经在地图上就飞过去。
            .onChange(of: router.mapFocus, initial: true) { _, id in
                guard let id else { return }
                router.mapFocus = nil
                guard let entry = store.entry(id), let rect = MapClustering.focusRect(entry) else { return }
                framed = true
                raised = places.first { $0.members.contains(id) }?.id
                eye.fly(to: fit(rect), by: eye.settled == nil ? .cut : travel)
            }
            .sensoryFeedback(.selection, trigger: taps)
            .sensoryFeedback(.selection, trigger: raised)
    }

    private var empty: some View {
        EmptyStamp(glyph: "place", title: "写过说明的照片里，还没有带位置的").allowsHitTesting(false)
    }

    /// 有票跑出屏幕了。
    private func isAway(_ places: [MapPlace], _ located: [DiaryEntry]) -> Bool {
        !places.isEmpty && (eye.settled.map { MapClustering.isAway(located, visible: $0.rect, viewSize: room.size) } ?? false)
    }

    // MARK: 版面

    private var ticket: MapTicketLayout { MapTicketLayout(type: type, room: size.width) }

    /// 底下那张票离安全区底边多远：标签栏（展开 62、收起 46）上面，隔开一点。
    private func stripBottom(collapsed: Bool) -> CGFloat { collapsed ? 68 : 84 }

    /// 上下的纸件让开以后，放票的那一块。上面多让一枚票的高：票立在它的位置上方。
    /// 手机上底下那张票横贯一屏，先给它留出地方，选中的一处才不会被它盖住；宽屏上它只占左下一角，不用让。
    private var room: CGRect {
        let top = insets.top + 52 + MapPin.height, bottom = insets.bottom + stripBottom(collapsed: true) + (ticket.wide ? 24 : ticket.height + 40)
        return CGRect(x: 0, y: top, width: size.width, height: max(120, size.height - top - bottom))
    }

    /// 把一片地方框进那一块里。
    private func fit(_ rect: MKMapRect) -> MapFrame {
        look(at: MKMapPoint(x: rect.midX, y: rect.midY), scale: max(rect.width / room.width, rect.height / room.height))
    }

    /// `point` 落在那一块的正中间。
    private func look(at point: MKMapPoint, scale: Double) -> MapFrame {
        MapFrame(center: MKMapPoint(x: point.x, y: point.y - (room.midY - size.height / 2) * scale), scale: scale, size: size)
    }

    private func home(_ located: [DiaryEntry]) -> MapFrame { fit(MapClustering.homeRect(located, viewSize: room.size)) }

    /// 去一处怎么过去：“减少动态效果”时不飞，淡过去。
    private var travel: MapEye.Travel { reduceMotion ? .fade : .fly }

    /// 开场范围：全部的票；跨了几个大洲、一屏放不下时先看最新那篇一带。
    private func frame(_ located: [DiaryEntry]) {
        guard size.width > 0, !framed, raised == nil else { return }
        guard !located.isEmpty else {
            // 第一帧就要有海陆：上次停在哪里就先画哪里，头一回是富士山一带。
            guard eye.settled == nil else { return }
            let last = lastHome.split(separator: ",").compactMap { Double($0) }
            eye.fly(to: last.count == 3 && last[2] > 0 ? MapFrame(center: MKMapPoint(x: last[0], y: last[1]), scale: last[2], size: size)
                : look(at: MapMountain.fuji, scale: 2400 * MKMapPointsPerMeterAtLatitude(MapMountain.fuji.coordinate.latitude)), by: .cut)
            return
        }
        let home = home(located)
        lastHome = "\(home.center.x),\(home.center.y),\(home.scale)"
        eye.fly(to: home, by: .cut)
    }

    // MARK: 去一处

    /// 飞到这一处：近到看得清它和最近的邻居，但还留在自己画的地图上。
    private func visit(_ place: MapPlace, _ places: [MapPlace]) {
        framed = true
        raised = place.id
        let nearest = places.filter { $0.id != place.id }.map { max(abs(MapFrame.wrap($0.point.x - place.point.x)), abs($0.point.y - place.point.y)) }.min() ?? .infinity
        let meter = MKMapPointsPerMeterAtLatitude(place.point.coordinate.latitude)
        let scale = min(max(nearest / 112, MapEye.coast * 1.1 * meter), 1000 * meter)
        eye.fly(to: look(at: place.point, scale: scale), by: travel)
    }

    private func open(_ place: MapPlace) {
        if place.count > 1, let name = place.name { router.push(.place(name)) } else { router.push(.entry(place.lead.id)) }
    }

    /// 点图上的票：先选中它那一处；已经选中的，进去或者再放大。
    private func tap(_ pin: MapPin, _ places: [MapPlace]) {
        taps += 1
        guard pin.raised else {
            if let place = places.first(where: { $0.members.contains(pin.cluster.lead.id) }) { visit(place, places) }
            return
        }
        switch pin.cluster.action {
        case .open(let id): router.push(.entry(id))
        case .place(let name): router.push(.place(name))
        case .zoom(let rect): eye.fly(to: fit(rect), by: travel)
        }
    }

    // MARK: 图上的票

    private func pins(_ located: [DiaryEntry], _ places: [MapPlace]) -> [MapPin] {
        guard let view = eye.settled else { return [] }
        let up = places.first { $0.id == raised }
        let clusters = MapClustering.clusters(located, visible: view.rect, columns: max(1, view.size.width / MapClustering.cellPoints), front: up?.members ?? [])
        let home = Dictionary(places.flatMap { place in place.members.map { ($0, place.id) } }, uniquingKeysWith: { a, _ in a })
        var out = clusters.map { cluster in
            MapPin(cluster: cluster, point: MKMapPoint(cluster.coordinate), places: Set(cluster.members.compactMap { home[$0] }).count, raisedCount: up.flatMap { cluster.members.contains($0.lead.id) ? $0.members.intersection(cluster.members).count : nil })
        }
        // 地名压到别的票、别的地名上就不写；抬起的那一处总写。
        var taken: [CGRect] = []
        for i in out.indices.sorted(by: { out[$0].raised && !out[$1].raised }) {
            let at = view.point(out[i].point), name = out[i].nameRect(at)
            // 压着了先往下挪一点，挪两步还压着才不写；不往两边挪，免得认不出是谁的名字。
            let free = [0, 7, 13].first { drop in
                let name = name.offsetBy(dx: 0, dy: drop)
                return !(taken.contains { $0.intersects(name) } || out.indices.contains { $0 != i && MapPin.stamp(at: view.point(out[$0].point)).intersects(name) })
            }
            out[i].showsName = out[i].raised || free != nil
            out[i].drop = free ?? 0
            if out[i].showsName { taken.append(name.offsetBy(dx: 0, dy: out[i].drop)) }
        }
        return out
    }

    private func hit(_ at: CGPoint, _ pins: [MapPin]) -> String? {
        guard let frame = eye.frame else { return nil }
        // 靠南的、抬起的压在上面，先问它。
        return pins.sorted { $0.depth > $1.depth }.first { MapPin.stamp(at: frame.point($0.point)).insetBy(dx: -5, dy: -5).contains(at) }?.id
    }
}

// MARK: 图上的票

/// 图上的一枚票：票立在准确位置的小圆点上，圆点下面是地名。
/// 地图占的地方。放在 `JournalMap` 外面：量尺寸的闭包会被系统拿到别的线程上调，写在里面的话要带着 `More` 这个类型过去。
private nonisolated struct MapRoom: Equatable { let size: CGSize, insets: EdgeInsets }

struct MapPin: Identifiable {
    let cluster: MapCluster
    let point: MKMapPoint
    /// 这一摞里并了几处。
    let places: Int
    /// 选中的那一处有几篇在这枚票里；不是它就没有。
    let raisedCount: Int?
    var showsName = true
    /// 地名让开别的票、别的地名，往下挪了多少。
    var drop: CGFloat = 0
    var raised: Bool { raisedCount != nil }

    var id: String { cluster.id }
    /// 靠南的压着靠北的，抬起的在最上面。
    var depth: Double { raised ? .greatestFiniteMagnitude : point.y }

    /// 票底离圆点中心多远：圆点挨着票的下沿。
    static let gap: CGFloat = 5
    static var height: CGFloat { MapStampLayout.size.height + gap }

    static func stamp(at p: CGPoint) -> CGRect {
        let s = MapStampLayout.size
        return CGRect(x: p.x - s.width / 2, y: p.y - gap - s.height, width: s.width, height: s.height)
    }

    /// 票下写的名字。并了几处的写“涩谷区 等 4 处”；抬起来的只说它自己那一处，和票上的篇数对得上。
    var name: String? { cluster.lead.placeName }
    var others: String? {
        guard places > 1, !raised else { return nil }
        return name == nil ? String(localized: "\(places) 处", bundle: .app, locale: .app) : String(localized: "等 \(places) 处", bundle: .app, locale: .app)
    }

    /// 地名和“等 N 处”之间的空。
    static let space = "\u{2009}\u{2009}"
    static let nameFont = UIFont.systemFont(ofSize: 13, weight: .bold), othersFont = UIFont.systemFont(ofSize: 11, weight: .semibold), nameWidth: CGFloat = 150
    func nameRect(_ p: CGPoint) -> CGRect {
        let own = ((name ?? "") as NSString).size(withAttributes: [.font: Self.nameFont]).width
        let more = others.map { ((name == nil ? $0 : Self.space + $0) as NSString).size(withAttributes: [.font: Self.othersFont]).width } ?? 0
        let w = min(Self.nameWidth, own + more)
        return CGRect(x: p.x - w / 2, y: p.y + 6, width: w, height: 17)
    }
}

/// 摆票的那一层。每一帧只挪位置，票不重画。
private struct MapPins: View {
    let eye: MapEye
    let pins: [MapPin]
    let pressed: String?
    let namespace: Namespace.ID?
    let tap: (MapPin) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var landed = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let settled = eye.settled {
                MapMountain()
                    .opacity(eye.isDrawn && MapMountain.scales.contains(settled.metersPerPoint) ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: settled.scale)
                    .modifier(MapPinned(eye: eye, point: MapMountain.fuji))
                    .zIndex(-1)
            }
            ForEach(shown ? pins : []) { pin in
                MapPinView(pin: pin, named: pin.showsName && eye.isDrawn, onStreets: !eye.isDrawn, namespace: namespace)
                    .environment(\.cardPressed, pressed == pin.id)
                    .animation(pressed == pin.id || reduceMotion ? nil : .ticket, value: pressed)
                    .modifier(MapPinned(eye: eye, point: pin.point))
                    .zIndex(pin.depth)
                    .transition(landed || reduceMotion ? .opacity : .modifier(active: Dropping(amount: 1), identity: Dropping(amount: 0)))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label(pin))
                    .accessibilityAddTraits(pin.raised ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { tap(pin) }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: pins.map(\.id))
        .opacity(eye.isVeiled ? 0 : 1)
        // 先有海陆，票随后落下来；只在刚打开时落一次。
        .task(id: pins.isEmpty) {
            guard !pins.isEmpty, !shown else { return }
            try? await Task.sleep(for: .milliseconds(90))
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 0.72)) { shown = true }
            try? await Task.sleep(for: .milliseconds(400))
            landed = true
        }
    }

    /// 票从纸面上方落下来。
    private struct Dropping: ViewModifier {
        let amount: Double
        func body(content: Content) -> some View { content.offset(y: -18 * amount).opacity(1 - amount) }
    }

    /// 一篇读这一篇；几篇先说篇数，再读看得到的那张。
    private func label(_ pin: MapPin) -> String {
        let count = pin.raisedCount ?? pin.cluster.count, lead = pin.cluster.lead
        guard count > 1 else { return lead.spokenSummary }
        let merged = pin.others.map { [pin.name, $0].compactMap { $0 }.joined(separator: " ") }
        return Spoken.sentences([String(localized: "\(count) 篇", bundle: .app, locale: .app), merged, lead.spokenSummary].compactMap { $0 })
    }
}

/// 跟着镜头走：底边的正中间对着这个位置。
private struct MapPinned: ViewModifier {
    let eye: MapEye
    let point: MKMapPoint

    func body(content: Content) -> some View {
        let at = eye.frame?.point(point) ?? CGPoint(x: -500, y: -500)
        content
            .frame(width: 0, height: 0, alignment: .bottom)
            .offset(x: at.x, y: at.y)
            // 镜头自己有动画，这里照着摆，不再加一层。
            .transaction(value: at) { $0.animation = nil }
    }
}

private struct MapPinView: View {
    let pin: MapPin
    let named: Bool
    /// 底下是苹果的街道。
    let onStreets: Bool
    let namespace: Namespace.ID?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.brand) private var brand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let inks = CoastInks(dark: scheme == .dark, high: contrast == .increased), brand = brand.lit(dark: scheme == .dark)
        MapStamp(cluster: pin.cluster, namespace: namespace, raised: pin.raised, count: pin.raisedCount, onStreets: onStreets)
            .fixedSize()
            .offset(y: -MapPin.gap)
            .background(alignment: .bottom) {
                ZStack {
                    dot(Color(inks.coast), inks).opacity(pin.raised ? 0 : 1)
                    dot(brand, inks).opacity(pin.raised ? 1 : 0)
                }
                .frame(width: 9, height: 9)
                .offset(y: 4.5)
            }
            .overlay(alignment: .bottom) {
                if pin.name != nil || pin.others != nil {
                    // 墨色和主题色两份交叉着换，不跳。
                    ZStack {
                        MapName(name: pin.name, others: pin.others, ink: .ink, inks: inks).opacity(pin.raised ? 0 : 1)
                        MapName(name: pin.name, others: nil, ink: brand, inks: inks).opacity(pin.raised ? 1 : 0)
                    }
                    .frame(width: MapPin.nameWidth, height: 17)
                    .offset(y: 23 + pin.drop)
                    .opacity(named ? 1 : 0)
                    // 苹果的底图出来之前先收走，免得和它的地名重着；回来时等底图盖好再写。
                    .animation(reduceMotion ? nil : named ? .easeOut(duration: 0.25).delay(0.12) : .easeOut(duration: 0.1), value: named)
                }
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .ticket, value: pin.raised)
            .animation(.easeInOut(duration: 0.3), value: onStreets)
    }

    private func dot(_ ink: Color, _ inks: CoastInks) -> some View {
        ZStack {
            Circle().fill(Color(inks.land))
            Circle().strokeBorder(ink, lineWidth: 1.5)
            Circle().fill(ink).frame(width: 3, height: 3)
        }
    }
}

/// 图上的地名：四周留一圈陆地的颜色，压在海岸线上也读得清。
private struct MapName: View {
    let name: String?
    /// “等 4 处”：小一号，淡一档。
    let others: String?
    let ink: Color
    let inks: CoastInks

    private func label(_ ink: Color, _ faded: Color) -> some View {
        var text = AttributedString(name ?? "")
        text.font = Font(MapPin.nameFont)
        text.foregroundColor = ink
        if let others {
            var more = AttributedString(name == nil ? others : MapPin.space + others)
            more.font = Font(MapPin.othersFont)
            more.foregroundColor = faded
            text += more
        }
        return Text(text).lineLimit(1).minimumScaleFactor(0.75)
    }

    var body: some View {
        let halo = label(Color(inks.land), Color(inks.land))
        label(ink, ink.opacity(0.8))
            .background {
                ZStack {
                    // 两圈：外面一圈盖住字和字之间露出来的海岸线。
                    ForEach(0..<28, id: \.self) { i in
                        let inner = i < 12, a = Double(inner ? i : i - 12) / (inner ? 12 : 16) * 2 * .pi, r = inner ? 1.8 : 3.4
                        halo.offset(x: cos(a) * r, y: sin(a) * r)
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

/// 图标上那座山，淡淡一座立在它真的位置上，比标注轻，不像能点的。太远挤成一点、太近孤零零的时候不画。
private struct MapMountain: View {
    static let fuji = MKMapPoint(CLLocationCoordinate2D(latitude: 35.3606, longitude: 138.7274))
    static let scales = 300.0...3200.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let inks = CoastInks(dark: scheme == .dark, high: contrast == .increased), snow = scheme == .dark ? Color.ink : .paperCard
        Canvas { context, size in
            let w = size.width / 2 - 1, base = size.height, top = base - 9, x = size.width / 2
            // 只描两边的山坡，山脚不画线。
            let body = Path { p in
                p.move(to: CGPoint(x: x - w, y: base))
                p.addQuadCurve(to: CGPoint(x: x - 2.2, y: top), control: CGPoint(x: x - 4.6, y: base - 3.4))
                p.addLine(to: CGPoint(x: x + 2.2, y: top))
                p.addQuadCurve(to: CGPoint(x: x + w, y: base), control: CGPoint(x: x + 4.6, y: base - 3.4))
            }
            context.fill(body, with: .color(.glyphTone))
            let cap = Path { p in
                p.addLines([CGPoint(x: x - 6, y: top + 4), CGPoint(x: x - 6, y: top - 1), CGPoint(x: x + 6, y: top - 1), CGPoint(x: x + 6, y: top + 4),
                            CGPoint(x: x + 1.8, y: top + 2.7), CGPoint(x: x, y: top + 4.3), CGPoint(x: x - 1.8, y: top + 2.7)])
                p.closeSubpath()
            }
            context.fill(cap.intersection(body), with: .color(snow))
            context.stroke(body, with: .color(Color(inks.coast)), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        }
        .frame(width: 21, height: 10.5)
        .opacity(0.55)
        .accessibilityHidden(true)
    }
}
