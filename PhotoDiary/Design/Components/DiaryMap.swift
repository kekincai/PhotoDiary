import MapKit
import SwiftUI
import UIKit

// 地图视图的底：下面是苹果的底图（连它的署名），上面盖着我们自己画的那张（CoastView）。看得远时只见自己画的；
// 近到海岸线的数据不够细了（一屏一百公里上下），自己画的淡出，露出苹果的街道。
// 手势、惯性、缩放的上下限都是 MKMapView 的，自己画的和票都跟着它的镜头走。


/// 地图的镜头：现在看到哪里、飞去哪里。图上的票读它，手势由 `DiaryMap` 报给它。
@Observable final class MapEye {
    /// 每一帧都在变，只给摆票的那一层读。
    private(set) var frame: MapFrame?
    /// 分票、“离开了没有”用的：停下来才换，缩放得多了中途也换一次。
    private(set) var settled: MapFrame?
    /// 现在看到的是自己画的那张。
    private(set) var isDrawn = true

    /// 屏幕上一点是几米：近过第一个数换成苹果的底图，远过第二个数换回来。中间隔一段，停在边上时不来回闪。
    /// 390 点宽的手机上是一屏 100 公里和 117 公里。
    nonisolated static let street: Double = 256, coast: Double = 300

    /// 手拖过、缩放过：镜头从此归用户，版面变了、日记再读进来都不替他重新框。
    @ObservationIgnored fileprivate(set) var isHandled = false

    /// 直接换镜头时盖着淡过去的那一下：票先让开，再淡回来。
    private(set) var isVeiled = false

    /// 苹果的底图。创建它要小半秒，第一帧不等它：没有它时镜头自己记着，只画自己那张。
    @ObservationIgnored fileprivate weak var map: MKMapView?
    @ObservationIgnored fileprivate weak var host: UIView?
    @ObservationIgnored fileprivate var ink: CoastView?
    @ObservationIgnored fileprivate var size = CGSize.zero
    @ObservationIgnored private var flight: Flight?
    @ObservationIgnored private var waiting: MapFrame?

    private struct Flight {
        let path: MapFlight, link: CADisplayLink, start: CFTimeInterval
        /// 从街道上拉起来：拉到够远之前一直盖着自己画的那张，别又换回去。
        var covers: Bool
    }

    /// 怎么过去：直接到（刚打开、转屏）、飞过去、淡过去（减少动态效果）。
    enum Travel { case cut, fly, fade }

    func fly(to target: MapFrame, by travel: Travel) {
        land()
        guard size.width > 0 else { waiting = target; return }
        guard travel != .cut, let from = frame else {
            place(target)
            settle()
            return
        }
        if travel == .fade { fade(to: target); return }
        let path = MapFlight(from: from, to: target)
        // 从街道上飞远：先把自己画的那张淡进来，再动镜头，不让人看见苹果底图没载好的空格子。
        let covers = !isDrawn && path.peak > Self.coast
        if covers { turn(drawn: true, over: Self.cover) }
        let link = CADisplayLink(target: self, selector: #selector(step))
        flight = Flight(path: path, link: link, start: CACurrentMediaTime() + (covers ? Self.cover : 0), covers: covers)
        link.add(to: .main, forMode: .common)
    }
    private static let cover = 0.15

    /// 旧的画面拍一张盖在上面，底下换好，再淡掉。
    private func fade(to target: MapFrame) {
        if let host, let old = host.snapshotView(afterScreenUpdates: false) {
            host.addSubview(old)
            UIView.animate(withDuration: 0.3, delay: 0.05) { old.alpha = 0 } completion: { _ in old.removeFromSuperview() }
        }
        isVeiled = true
        place(target)
        settle()
        Task { withAnimation(.easeInOut(duration: 0.3)) { isVeiled = false } }
    }

    /// 手指放上来了，或者要去别处：停在半路。
    fileprivate func land() {
        flight?.link.invalidate()
        flight = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let flight else { return }
        let t = (link.targetTimestamp - flight.start) / flight.path.duration
        guard t > 0 else { return }
        place(flight.path.at(min(t, 1)))
        if t >= 1 {
            land()
            settle()
        }
    }

    private func place(_ frame: MapFrame) {
        guard let map else {
            take(MapFrame(center: frame.center, scale: frame.scale, size: size))
            return
        }
        // 视野不含边距（给苹果标志让的位置）：要的范围也先扣掉。
        let m = map.layoutMargins, r = MapFrame(center: frame.center, scale: frame.scale, size: map.bounds.size).rect
        map.setVisibleMapRect(MKMapRect(x: r.minX + m.left * frame.scale, y: r.minY + m.top * frame.scale,
                                        width: r.width - (m.left + m.right) * frame.scale, height: r.height - (m.top + m.bottom) * frame.scale), animated: false)
        moved()
    }

    /// 画面有大小了、转屏了。
    fileprivate func resized(_ new: CGSize) {
        guard new.width > 0, new.height > 0 else { return }
        size = new
        if let waiting {
            self.waiting = nil
            fly(to: waiting, by: .cut)
        } else if map == nil, let frame, frame.size != new {
            place(frame)
            settle()
        } else {
            moved()
        }
    }

    /// 苹果的底图来了：摆到现在的镜头上，从此镜头归它。
    fileprivate func attach(_ map: MKMapView) {
        self.map = map
        if flight == nil, let frame { place(frame); settle() } else { moved() }
    }

    /// 苹果的镜头动了一下：照着重画。
    fileprivate func moved() {
        guard let map, map.bounds.width > 0, map.bounds.height > 0 else { return }
        // 从正中间往右量一百点。
        let size = map.bounds.size, middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let center = MKMapPoint(map.convert(middle, toCoordinateFrom: map)), side = MKMapPoint(map.convert(CGPoint(x: middle.x + 100, y: middle.y), toCoordinateFrom: map))
        take(MapFrame(center: center, scale: abs(MapFrame.wrap(side.x - center.x)) / 100, size: size))
    }

    private func take(_ now: MapFrame) {
        guard now.scale > 0, now.scale.isFinite, now != frame || (map != nil && isDrawn && now.metersPerPoint < Self.street) else { return }
        frame = now
        let near = now.metersPerPoint
        if near > Self.coast { flight?.covers = false }
        // 底图还没来时先放大自己画的顶着。
        if isDrawn, near < Self.street, map != nil, flight?.covers != true { turn(drawn: false, over: 0.45) } else if !isDrawn, near > Self.coast { turn(drawn: true, over: 0.2) }
        if isDrawn || ink?.isHidden == false { ink?.show(now) }
        if let settled, settled.size == now.size, (0.75...1.34).contains(now.scale / settled.scale) { return }
        settled = now
    }

    fileprivate func settle() { if flight == nil, settled != frame { settled = frame } }

    /// 两张地图换一次，交叉淡入淡出。
    private func turn(drawn: Bool, over seconds: Double) {
        isDrawn = drawn
        guard let ink, ink.works else { return }
        if drawn {
            ink.isHidden = false
            if let frame { ink.show(frame) }
        }
        // 地图报镜头变化时关着动画：下一拍再开始淡。
        Task { [weak self] in
            guard self?.isDrawn == drawn else { return }
            // 换到街道时等自己写的地名先淡掉；淡回来要快：一下拉得很远时底图还没载好，别透出它的空格子。
            UIView.animate(withDuration: seconds, delay: drawn ? 0 : 0.1, options: [.beginFromCurrentState, .curveEaseInOut, .allowUserInteraction]) {
                ink.alpha = drawn ? 1 : 0
            } completion: { _ in
                if self?.isDrawn == false { ink.isHidden = true }
            }
        }
    }
}

/// 从一处飞到另一处：远的先拉高再落下（van Wijk 和 Nuij 的平滑缩放），近的直接滑过去。
nonisolated struct MapFlight {
    let from: MapFrame, to: MapFrame
    let duration: Double
    private let dx: Double, dy: Double, distance: Double, w0: Double, w1: Double, r0: Double, length: Double
    private static let rho = 1.25

    init(from: MapFrame, to: MapFrame) {
        self.from = from
        self.to = to
        dx = MapFrame.wrap(to.center.x - from.center.x)
        dy = to.center.y - from.center.y
        distance = hypot(dx, dy)
        let side = max(from.size.width, 1), rho2 = Self.rho * Self.rho
        w0 = from.scale * side
        w1 = to.scale * side
        if distance < w0 * 1e-3 {
            r0 = 0
            length = abs(log(w1 / w0)) / Self.rho
        } else {
            let b0 = (w1 * w1 - w0 * w0 + rho2 * rho2 * distance * distance) / (2 * w0 * rho2 * distance)
            let b1 = (w1 * w1 - w0 * w0 - rho2 * rho2 * distance * distance) / (2 * w1 * rho2 * distance)
            func r(_ b: Double) -> Double { log(sqrt(b * b + 1) - b) }
            r0 = r(b0)
            length = (r(b1) - r(b0)) / Self.rho
        }
        duration = min(max(length * 0.42, 0.45), 1.5)
    }

    /// 路上最高的时候，屏幕上一点是几米。
    var peak: Double { stride(from: 0, through: 1, by: 0.05).map { at($0).metersPerPoint }.max() ?? 0 }

    func at(_ t: Double) -> MapFrame {
        if t >= 1 { return to }
        // 起落都是缓的。
        let s = t * t * t * (t * (t * 6 - 15) + 10) * length, rho = Self.rho
        if distance < w0 * 1e-3 {
            let k = length == 0 ? 1 : s / length
            return MapFrame(center: MKMapPoint(x: from.center.x + dx * k, y: from.center.y + dy * k), scale: from.scale * pow(to.scale / from.scale, k), size: from.size)
        }
        let u = w0 * (cosh(r0) * tanh(rho * s + r0) - sinh(r0)) / (rho * rho) / distance
        let w = w0 * cosh(r0) / cosh(rho * s + r0)
        return MapFrame(center: MKMapPoint(x: from.center.x + dx * u, y: from.center.y + dy * u), scale: w / max(from.size.width, 1), size: from.size)
    }
}

/// 手指在图上按下、松开。票叠在地图上面但不接触摸：接了的话，从票上开始的拖动地图就收不到了。
struct MapTouches {
    /// 这个位置上有没有票。
    var hit: (CGPoint) -> String?
    var press: (String?) -> Void
    var tap: (String) -> Void
    /// 点在没有票的地方。
    var blank: () -> Void
}

struct DiaryMap: UIViewRepresentable {
    let eye: MapEye
    /// 底下的纸件（标签栏、选中那一处的票）上沿离底边多远：苹果的标志和“法律信息”贴着它。
    let bottom: CGFloat
    let touches: MapTouches

    func makeUIView(context: Context) -> DiaryMapHost { DiaryMapHost(eye: eye) }

    func updateUIView(_ host: DiaryMapHost, context: Context) {
        host.touches = touches
        host.bottom = bottom
    }

    static func dismantleUIView(_ host: DiaryMapHost, coordinator: ()) { host.eye.land() }
}

final class DiaryMapHost: UIView, MKMapViewDelegate, UIGestureRecognizerDelegate {
    let eye: MapEye
    private var map: MKMapView?
    private let ink = CoastView()
    var touches: MapTouches?
    var bottom: CGFloat = 0 {
        didSet {
            guard bottom != oldValue, let map else { return }
            // 标签栏收起、展开，底下那张票出来、收回时，标志跟着走。
            UIView.animate(springDuration: 0.4, bounce: 0) { map.layoutMargins = margins; map.layoutIfNeeded() }
        }
    }
    /// 苹果自己又往里让了一截：扣掉它，标志的左边和票对齐，离票七八点。
    private var margins: UIEdgeInsets { UIEdgeInsets(top: 0, left: 5, bottom: max(bottom - 2, 0), right: 5) }
    private var pressed: (id: String, at: CGPoint)?
    /// 点在空地上：把选中的那一处放下。
    private var blankTap: UITapGestureRecognizer?
    /// 只看不拦的几个手势：拖、捏、双击、两指点。认出一个就是用户自己动了地图。
    private var watchers: [UIGestureRecognizer] = []

    init(eye: MapEye) {
        self.eye = eye
        super.init(frame: .zero)
        eye.ink = ink
        eye.host = self
        addSubview(ink)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(pressing))
        press.minimumPressDuration = 0
        press.cancelsTouchesInView = false
        press.delegate = self
        addGestureRecognizer(press)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tappedBlank))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        addGestureRecognizer(tap)
        blankTap = tap
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handled)), pinch = UIPinchGestureRecognizer(target: self, action: #selector(handled))
        // 触控板上两指滑也是拖地图。
        pan.allowedScrollTypesMask = .all
        let twice = UITapGestureRecognizer(target: self, action: #selector(handled)), both = UITapGestureRecognizer(target: self, action: #selector(handled))
        twice.numberOfTapsRequired = 2
        both.numberOfTouchesRequired = 2
        watchers = [pan, pinch, twice, both]
        for watcher in watchers {
            watcher.cancelsTouchesInView = false
            watcher.delaysTouchesEnded = false
            watcher.delegate = self
            addGestureRecognizer(watcher)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, map == nil else { return }
        // 先让自己画的海陆和票露面、换页的淡入走完，再去建苹果的底图：建它的时候主线程停着。
        Task { [weak self] in
            if self?.ink.works == true { try? await Task.sleep(for: .milliseconds(550)) }
            self?.build()
        }
    }

    private func build() {
        guard map == nil, window != nil else { return }
        let map = MKMapView(frame: bounds), style = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        style.pointOfInterestFilter = .excludingAll
        style.showsTraffic = false
        map.preferredConfiguration = style
        map.showsCompass = false
        map.showsScale = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.insetsLayoutMarginsFromSafeArea = false
        map.layoutMargins = margins
        map.delegate = self
        insertSubview(map, at: 0)
        map.layoutIfNeeded()
        // 自己画的那张整个盖在上面，连苹果的标志和“法律信息”一起：没有露出苹果的地图就不署名，露出来时它们跟着露出来。
        if !ink.works { ink.isHidden = true }
        // 苹果的底图调素，再蒙一层纸色：露出来时像印在同一张纸上的浅图，不是另一个 App。标志和“法律信息”在这层上面，照常看得清。
        let veil = UIView(frame: bounds)
        veil.backgroundColor = UIColor(Color.canvas).withAlphaComponent(0.42)
        veil.isUserInteractionEnabled = false
        veil.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        map.insertSubview(veil, at: 1)
        self.map = map
        eye.attach(map)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        map?.frame = bounds
        ink.frame = bounds
        eye.resized(bounds.size)
    }

    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) { eye.moved() }
    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) { eye.moved(); eye.settle() }

    // MARK: 按下一枚票

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        eye.land()
        if watchers.contains(where: { $0 === g }) { return true }
        let onStamp = touches?.hit(touch.location(in: self)) != nil
        return g === blankTap ? !onStamp : onStamp
    }

    /// 双击是放大地图，不算点了空地：等它认不成双击再算。
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
        g === blankTap && (other as? UITapGestureRecognizer)?.numberOfTapsRequired == 2
    }

    @objc private func tappedBlank() { touches?.blank() }

    @objc private func handled(_ g: UIGestureRecognizer) {
        guard g.state == .began || g.state == .ended else { return }
        eye.isHandled = true
        // 从一枚票上开始的拖、捏不算点了它：捏的时候一根手指按着票不动，松手也不飞过去。
        if pressed != nil {
            pressed = nil
            touches?.press(nil)
        }
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    @objc private func pressing(_ g: UILongPressGestureRecognizer) {
        let at = g.location(in: self)
        switch g.state {
        case .began:
            guard g.numberOfTouches == 1, let id = touches?.hit(at) else { return }
            pressed = (id, at)
            touches?.press(id)
        case .changed:
            // 挪开了是在拖地图。
            if let pressed, hypot(at.x - pressed.at.x, at.y - pressed.at.y) > 10 || g.numberOfTouches > 1 {
                self.pressed = nil
                touches?.press(nil)
            }
        case .ended:
            let id = pressed?.id
            pressed = nil
            touches?.press(nil)
            if let id { touches?.tap(id) }
        default:
            pressed = nil
            touches?.press(nil)
        }
    }
}
