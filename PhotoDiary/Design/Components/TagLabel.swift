import SwiftUI

// MARK: 标签：一枚荷札
//
// 正文里标签写作“#旅行#”，界面上显示一个标签时是一张行李签：厚纸，左端削去两角，穿线的孔外贴一圈水色的补强纸，
// 沿边印一道细框；有篇数的右端是一截票根，撕线两头各咬一个小口。可去掉的筛选条件、模型建议的条件用同一张签（TagSlip）。
// 编辑器正文、说明格式的示例仍是“#旅行#”，那是真的存进照片的字。
//
// 纸面由 `TagDrawing` 算好、`Canvas` 一次画完，字是真的 `Text` 叠在上面；摆动、挂上、撕下是整枚签的变换，不重画。

nonisolated enum TagSize: CaseIterable {
    /// 卡片上跟在正文后面的一排；详情、编辑器、筛选条、分享图；搜索页的标签、标签页的封面。
    case small, medium, large

    var height: CGFloat { switch self { case .small: 23; case .medium: 34; case .large: 40 } }
    var style: Font.TextStyle { switch self { case .small: .caption; case .medium: .subheadline; case .large: .callout } }
}

// MARK: 形状

/// 一枚荷札上每样东西在哪，都按高度算：三档尺寸、大字号下是同一张签。边和线落在整像素上，不发虚。
nonisolated struct TagShape: Equatable {
    /// 整枚的布局范围，线、纸的厚度都在里面。
    let size: CGSize
    /// 撕线在哪；没有票根是 nil。
    var tear: CGFloat? = nil
    /// 从孔里穿一根线：左边留出线位。
    var threaded = false
    /// 小档只有纸、孔和一片水色。
    var plain = false
    /// 屏幕一点有几个像素。
    var scale: CGFloat = 3

    static func holeRadius(_ height: CGFloat) -> CGFloat { max(1.7, height * 0.08) }
    static func patchRadius(_ height: CGFloat, plain: Bool = false) -> CGFloat { height * (plain ? 0.175 : 0.2) }
    static func holeX(_ height: CGFloat) -> CGFloat { height * 0.265 }
    static func lane(_ height: CGFloat) -> CGFloat { height * 0.25 }
    /// 撕线两头的缺口，和菜单连票的齿孔一样大。
    static func notchRadius(_ height: CGFloat) -> CGFloat { min(TicketShape.tooth, height * 0.05) }

    var pixel: CGFloat { 1 / scale }
    private func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
    private var unit: CGFloat { size.height / TagSize.large.height }

    /// 纸面。右边、下边各让出一像素给纸的侧面。
    var paper: CGRect {
        let left = threaded ? snap(Self.lane(size.height)) : 0
        return CGRect(x: left, y: 0, width: max(snap(size.width) - pixel - left, 1), height: max(snap(size.height) - pixel, 1))
    }
    var cut: CGFloat? { tear.map(snap) }
    var hole: CGPoint { CGPoint(x: paper.minX + Self.holeX(size.height), y: paper.midY) }

    func circle(_ center: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)) }

    /// 削了两角的六边形往里收 `inset`：斜边跟着平移，不是缩小。
    func sheet(inset: CGFloat = 0, right: CGFloat? = nil) -> Path {
        let r = paper, h = size.height, corner = CGSize(width: h * 0.29, height: h * 0.3), maxX = right ?? r.maxX
        let points = [CGPoint(x: r.minX + corner.width, y: r.minY), CGPoint(x: maxX, y: r.minY), CGPoint(x: maxX, y: r.maxY),
                      CGPoint(x: r.minX + corner.width, y: r.maxY), CGPoint(x: r.minX, y: r.maxY - corner.height), CGPoint(x: r.minX, y: r.minY + corner.height)]
        /// 第 i 条边（从第 i 个点到下一个）平移后的一点和方向。
        func edge(_ i: Int) -> (p: CGPoint, d: CGVector) {
            let a = points[(i + 6) % 6], b = points[(i + 7) % 6], length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
            let d = CGVector(dx: (b.x - a.x) / length, dy: (b.y - a.y) / length)
            return (CGPoint(x: a.x - d.dy * inset, y: a.y + d.dx * inset), d)
        }
        let corners = (0..<6).map { i -> CGPoint in
            let (p, d) = edge(i - 1), (q, e) = edge(i), cross = d.dx * e.dy - d.dy * e.dx
            guard abs(cross) > 0.001 else { return q }
            let t = ((q.x - p.x) * e.dy - (q.y - p.y) * e.dx) / cross
            return CGPoint(x: p.x + d.dx * t, y: p.y + d.dy * t)
        }
        let blunt = h * 0.05, square = max(min(2.5, h * 0.1) - inset * 0.4, 0.8)
        var path = Path()
        path.move(to: CGPoint(x: (corners[0].x + corners[1].x) / 2, y: corners[0].y))
        for i in [1, 2, 3, 4, 5, 0] {
            path.addArc(tangent1End: corners[i], tangent2End: corners[(i + 1) % 6], radius: i == 1 || i == 2 ? square : blunt)
        }
        path.closeSubpath()
        return path
    }

    var notches: Path {
        Path { path in
            guard let cut else { return }
            for y in [paper.minY, paper.maxY + pixel] { path.addPath(circle(CGPoint(x: cut, y: y), Self.notchRadius(size.height))) }
        }
    }

    /// 印的细框离纸边 3 点。
    var frameInset: CGFloat { snap(min(size.height * 0.075, 5)) }

    /// 孔的上内沿：看得到的那点纸的厚度，120 度。
    var lip: Path {
        Path { $0.addArc(center: hole, radius: Self.holeRadius(size.height) - pixel, startAngle: .degrees(210), endAngle: .degrees(330), clockwise: false) }
    }

    /// 撕线：两个缺口之间，一段一段的，上下对称。
    var tearLine: Path {
        guard let cut else { return Path() }
        let from = paper.minY + Self.notchRadius(size.height) + 1.6, length = paper.maxY + pixel - Self.notchRadius(size.height) - 1.6 - from
        let dash: CGFloat = 2.2, count = max(2, Int(((length + dash) / (dash * 2)).rounded())), gap = (length - dash * CGFloat(count)) / CGFloat(count - 1)
        return Path { path in
            for i in 0..<count {
                let y = from + CGFloat(i) * (dash + gap)
                path.move(to: CGPoint(x: cut, y: y)); path.addLine(to: CGPoint(x: cut, y: y + dash))
            }
        }
    }

    // MARK: 线

    /// 结在尖端外面。
    private var knotCenter: CGPoint { CGPoint(x: paper.minX - 2.6 * unit, y: hole.y - 1.4 * unit) }
    var knot: Path { circle(knotCenter, 1.4 * unit) }

    /// 线在孔里最靠右的一点：从这里往前翻出来，往后绕到签背面。
    private var bend: CGPoint { CGPoint(x: hole.x + 0.9 * unit, y: hole.y + 0.3 * unit) }

    /// 绕在签背后的那一截：透过孔看得到一点，再从尖端后面露出来，到结。
    var threadBehind: Path {
        Path {
            $0.move(to: bend)
            $0.addCurve(to: CGPoint(x: paper.minX + 2 * unit, y: hole.y + 1.8 * unit),
                        control1: CGPoint(x: hole.x - 0.4 * unit, y: hole.y + 2.6 * unit), control2: CGPoint(x: paper.minX + 5 * unit, y: hole.y + 2.2 * unit))
            $0.addQuadCurve(to: knotCenter, control: CGPoint(x: paper.minX - 1.4 * unit, y: hole.y + 1.6 * unit))
        }
    }

    /// 从孔里翻上来，压着孔的左沿到结，再分成两股往左上翘，一股长一股短。
    var threadFront: Path {
        let k = knotCenter
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: paper.minX - x * unit, y: hole.y - y * unit) }
        return Path { path in
            path.move(to: bend)
            path.addCurve(to: k, control1: CGPoint(x: hole.x + 0.4 * unit, y: hole.y - 2.2 * unit), control2: CGPoint(x: hole.x - 5 * unit, y: hole.y - 2.2 * unit))
            path.move(to: k); path.addQuadCurve(to: at(7.4, 9.8), control: at(3.2, 6.4))
            path.move(to: k); path.addQuadCurve(to: at(9.0, 4.4), control: at(5.8, 1.8))
        }
    }
    var threadWidth: CGFloat { max(1, unit * 0.9) }
}

// MARK: 颜色

/// 一枚签上的颜色。深色、增强对比度、选中、压在照片上，都在这里定，不散在画的地方。
struct TagInks: Equatable {
    var paper, stub, side, edge, frame, patch, patchEdge, lip, tear, thread, name, count: Color
    /// 白的补强纸和浅色的底分不开，孔要描一圈；水色的不用。
    var holeEdge: Color?
    /// 照片上的线是白的，两边各垫一像素墨色：天空这样的亮处也看得见。
    var threadCase: Color?

    init(brand: Color, dark: Bool, high: Bool, selected: Bool, onPhoto: Bool) {
        let traits = UITraitCollection { $0.userInterfaceStyle = dark ? .dark : .light; $0.accessibilityContrast = high ? .high : .normal }
        func fixed(_ color: Color) -> UIColor { UIColor(color).resolvedColor(with: traits) }
        let ink = fixed(.ink), tone = fixed(.glyphTone)
        thread = Color(onPhoto ? .white : ink)
        threadCase = onPhoto ? Color(UIColor(red: 0.08, green: 0.14, blue: 0.23, alpha: 0.4)) : nil
        if selected {
            let ground = Self.ground(for: fixed(brand)), deep = ground.mixed(with: .black, 0.4)
            paper = Color(ground); stub = Color(ground.mixed(with: .black, 0.14)); side = Color(deep); edge = Color(ground.mixed(with: .black, 0.18))
            frame = .white.opacity(high ? 0.6 : 0.3); patch = .white; patchEdge = Color(deep); holeEdge = Color(deep.withAlphaComponent(0.55))
            tear = .white.opacity(0.65); name = .white; count = .white.opacity(0.88)
        } else {
            // 深色下的纸比页面、比卡片都亮一层：签在卡片上也浮得出来。
            let sheet = dark ? UIColor(red: 0.118, green: 0.165, blue: 0.231, alpha: 1) : fixed(.tile)
            paper = Color(sheet); stub = Color(sheet.mixed(with: tone, dark ? 0.16 : 0.15))
            side = Color(sheet.mixed(with: ink, high ? 0.85 : 0.62)); edge = Color(sheet.mixed(with: ink, high ? 0.6 : 0.3))
            frame = Color(fixed(brand).withAlphaComponent(high ? 0.7 : dark ? 0.45 : 0.32)); patch = Color(tone)
            patchEdge = Color(dark ? UIColor(red: 0.043, green: 0.071, blue: 0.110, alpha: 1) : ink)
            tear = Color(ink.withAlphaComponent(high ? 0.75 : 0.5)); name = brand; count = Color(ink.withAlphaComponent(high ? 0.85 : 0.55))
        }
        lip = onPhoto || dark ? .white.opacity(0.4) : Color(ink.withAlphaComponent(0.8))
    }

    /// 选中的底色：主题色；白字压在上面不够 4.5 : 1 就一点点压深。只在签上这样，别处的主题色不变。
    static func ground(for brand: UIColor) -> UIColor {
        var out = brand, amount: CGFloat = 0
        while whiteContrast(on: out) < 4.6, amount < 0.7 { amount += 0.02; out = brand.mixed(with: .black, amount) }
        return out
    }

    /// 白字压在这个颜色上的对比度（WCAG）。
    static func whiteContrast(on color: UIColor) -> CGFloat {
        let c = color.channels.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 1.05 / (0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] + 0.05)
    }
}

private extension UIColor {
    var channels: [CGFloat] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: nil)
        return [r, g, b]
    }

    func mixed(with other: UIColor, _ amount: CGFloat) -> UIColor {
        let c = zip(channels, other.channels).map { $0 + ($1 - $0) * amount }
        return UIColor(red: c[0], green: c[1], blue: c[2], alpha: 1)
    }
}

// MARK: 画法

/// 一枚签（或它的一截）要画哪几笔、按什么顺序。只算不画，测试可以直接看；`Canvas` 照着画。
struct TagDrawing: Equatable {
    enum Part {
        /// 整枚；有票根时是撕线左边那截。
        case face
        case stub
        /// 空白荷札：虚线的纸边，没有填色。
        case blank
    }

    struct Mark: Equatable {
        var name: String
        var path: Path
        var color: Color
        /// nil 是填色。
        var line: StrokeStyle?
    }

    let shape: TagShape
    let inks: TagInks
    let part: Part

    /// 只画撕线这一边。
    var clip: Path? {
        guard let cut = shape.cut else { return nil }
        let reach: CGFloat = 20
        return Path(part == .stub ? CGRect(x: cut, y: -reach, width: shape.size.width + reach, height: shape.size.height + reach * 2)
                                  : CGRect(x: -reach, y: -reach, width: cut + reach, height: shape.size.height + reach * 2))
    }

    /// 垫在纸后面的。
    var behind: [Mark] {
        guard part == .face, shape.threaded else { return [] }
        return cased([Mark(name: "threadBehind", path: shape.threadBehind, color: inks.thread, line: thread)])
    }

    /// 纸和印在纸上的；画完再把 `cutouts` 一次挖掉。
    var sheet: [Mark] {
        let px = shape.pixel, h = shape.size.height
        if part == .blank {
            return [Mark(name: "edge", path: shape.sheet(inset: px * 1.5), color: inks.tear, line: StrokeStyle(lineWidth: px * 3, dash: [3, 2.4]))] + patch
        }
        var out = [
            // 纸的侧面：同一张纸往右下错开一像素，垫在底下。
            Mark(name: "side", path: shape.sheet().applying(CGAffineTransform(translationX: px, y: px)), color: inks.side),
            Mark(name: "paper", path: shape.sheet(), color: part == .stub ? inks.stub : inks.paper),
            Mark(name: "edge", path: shape.sheet(inset: px / 2), color: inks.edge, line: StrokeStyle(lineWidth: px)),
        ]
        // 缺口的描边：描两倍宽，里面那一半随后被挖掉。
        if shape.cut != nil { out.append(Mark(name: "notchEdge", path: shape.notches.strokedPath(StrokeStyle(lineWidth: px * 2)).intersection(shape.sheet()), color: inks.edge)) }
        if part == .face, !shape.plain {
            // 只框写名字的那一截；到补强纸边上断开——补强纸先垫一圈纸色。
            out.append(Mark(name: "frame", path: shape.sheet(inset: shape.frameInset + px, right: shape.cut), color: inks.frame, line: StrokeStyle(lineWidth: px * 2)))
            out.append(Mark(name: "frameGap", path: shape.circle(shape.hole, TagShape.patchRadius(h) + 1.2), color: inks.paper))
        }
        if shape.cut != nil { out.append(Mark(name: "tear", path: shape.tearLine, color: inks.tear, line: StrokeStyle(lineWidth: px * 2))) }
        return out + (part == .face ? patch : [])
    }

    private var patch: [Mark] {
        let disc = shape.circle(shape.hole, TagShape.patchRadius(shape.size.height, plain: shape.plain))
        var out = [Mark(name: "patch", path: disc, color: inks.patch)]
        // 描两倍宽，里面那一半随着孔被挖掉。
        if let edge = inks.holeEdge { out.append(Mark(name: "holeEdge", path: hole, color: edge, line: StrokeStyle(lineWidth: shape.pixel * 2))) }
        return shape.plain ? out : out + [Mark(name: "patchEdge", path: disc, color: inks.patchEdge, line: StrokeStyle(lineWidth: 0.75))]
    }

    /// 真镂空的地方：孔，和撕线两头的缺口。
    var cutouts: Path {
        var out = shape.notches
        if part != .stub { out.addPath(hole) }
        return out
    }
    private var hole: Path { shape.circle(shape.hole, TagShape.holeRadius(shape.size.height)) }

    /// 压在纸和孔上面的。
    var front: [Mark] {
        guard part != .stub, !shape.plain else { return [] }
        var out = [Mark(name: "lip", path: shape.lip, color: inks.lip, line: StrokeStyle(lineWidth: shape.pixel * 2))]
        if part == .face, shape.threaded {
            out += cased([Mark(name: "thread", path: shape.threadFront, color: inks.thread, line: thread)])
            out.append(Mark(name: "knot", path: shape.knot, color: inks.thread))
        }
        return out
    }

    private var thread: StrokeStyle { StrokeStyle(lineWidth: shape.threadWidth, lineCap: .round, lineJoin: .round) }

    /// 需要的话先在线底下垫一道宽一点的。
    private func cased(_ marks: [Mark]) -> [Mark] {
        guard let color = inks.threadCase else { return marks }
        return marks.map { mark in
            Mark(name: mark.name + "Case", path: mark.path, color: color, line: StrokeStyle(lineWidth: shape.threadWidth + shape.pixel * 2, lineCap: .round, lineJoin: .round))
        } + marks
    }

    func draw(in context: GraphicsContext) {
        func put(_ marks: [Mark], in context: GraphicsContext) {
            for mark in marks {
                if let line = mark.line { context.stroke(mark.path, with: .color(mark.color), style: line) } else { context.fill(mark.path, with: .color(mark.color)) }
            }
        }
        var context = context
        if let clip { context.clip(to: clip) }
        put(behind, in: context)
        context.drawLayer { layer in
            put(sheet, in: layer)
            layer.blendMode = .destinationOut
            layer.fill(cutouts, with: .color(.black))
        }
        put(front, in: context)
    }
}

/// 一次画完的纸面。输入没变就不重画。
private struct TagPaper: View, Equatable {
    let drawing: TagDrawing

    var body: some View {
        Canvas { context, _ in drawing.draw(in: context) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: 动作

/// 签此刻的姿势：绕着孔转多少，挪开多少，票根离开多远。
nonisolated struct TagPose: Equatable {
    var angle: Double = 0
    var drop: CGFloat = 0
    var opacity: Double = 1
    var stubShift: CGFloat = 0
    var stubOpacity: Double = 1

    mutating func add(_ other: TagPose) {
        angle += other.angle; drop += other.drop; opacity *= other.opacity
        stubShift += other.stubShift; stubOpacity *= other.stubOpacity
    }
}

/// 所有动作的角度和时长。每个动作是“走到几成”的函数：动画推着它走，测试和样张也用它。
/// “减少动态效果”（`still`）时一律不动，只淡入淡出。
enum TagMotion {
    static let press: Double = 1.6
    /// 选中时先往回带一下，再荡回来；取消时反着来，轻一些。
    static let select: Double = -4, deselect: Double = 2.4
    static let kick = 0.07, settle = 0.35
    static let hangAngle: Double = 12, hangTime = 0.45
    /// 先撕票根，再掉签身。
    static let stubTime = 0.12, fallTime = 0.18, stubShift: CGFloat = 6
    static let fallAngle: Double = 26, fallDrop: CGFloat = 12
    static let lift: CGFloat = 12, takeTime = 0.26
    static var tearTime: Double { stubTime + fallTime }

    static func pressed(_ down: Bool, still: Bool) -> TagPose {
        guard down else { return TagPose() }
        return still ? TagPose(opacity: 0.75) : TagPose(angle: press, drop: 1)
    }

    static func swing(selected: Bool, still: Bool) -> Double { still ? 0 : selected ? select : deselect }

    /// 挂上去：从 +12° 落下，荡过去一小下再停住。
    static func hang(_ t: Double, still: Bool) -> TagPose {
        guard !still else { return TagPose(opacity: t) }
        return TagPose(angle: t >= 1 ? 0 : hangAngle * exp(-4.5 * t) * cos(2.5 * .pi * t), opacity: min(1, t / 0.2))
    }

    /// 撕下来：票根沿撕线离开，签身绕着孔掉下去。
    static func tear(_ t: Double, still: Bool) -> TagPose {
        guard !still else { return TagPose(opacity: 1 - t) }
        let time = t * tearTime, stub = min(1, time / stubTime), fall = min(1, max(0, (time - stubTime) / fallTime))
        return TagPose(angle: fallAngle * fall * fall, drop: fallDrop * fall * fall, opacity: 1 - fall, stubShift: stubShift * stub, stubOpacity: 1 - stub)
    }

    /// 被取走：往上一弹，然后不见。
    static func take(_ t: Double, still: Bool) -> TagPose {
        guard !still else { return TagPose(opacity: 1 - t) }
        return TagPose(angle: -3 * t, drop: -lift * (1 - (1 - t) * (1 - t)), opacity: 1 - max(0, (t - 0.45) / 0.55))
    }
}

extension EnvironmentValues {
    @Entry var tagPose = TagPose()
}

/// 把一个动作走到 `progress`，交给里面的签去摆。
struct TagAction: ViewModifier, Animatable {
    var progress: Double
    let pose: (Double) -> TagPose
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View { content.transformEnvironment(\.tagPose) { $0.add(pose(progress)) } }
}

/// 按下：签往下沉一点，绕着孔转一点点，像挂着的签被手指拨了一下；线也跟着转。
struct TagPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .contentShape(.rect)
            .transformEnvironment(\.tagPose) { $0.add(TagMotion.pressed(down, still: reduceMotion)) }
            .animation(down ? nil : .drawer, value: down)
    }
}

extension ButtonStyle where Self == TagPressStyle {
    static var tag: TagPressStyle { TagPressStyle() }
}

private extension View {
    /// 整枚签照姿势摆，绕着孔转。
    nonisolated func posed(_ pose: TagPose, swing: Double = 0, lane: CGFloat = 0) -> some View {
        opacity(pose.opacity)
            .visualEffect { [angle = pose.angle + swing, drop = pose.drop] effect, proxy in
                effect
                    .rotationEffect(.degrees(angle), anchor: UnitPoint(x: (lane + TagShape.holeX(proxy.size.height)) / max(proxy.size.width, 1), y: 0.5))
                    .offset(y: drop)
            }
    }
}

// MARK: 签

/// 一张荷札：孔的右边是 `face`；给了 `stub` 就在右端用一道撕线隔开（篇数、去掉的叉）。
struct TagSlip<Face: View, Stub: View>: View {
    let size: TagSize
    /// 整张签平涂主题色，字是白的。
    let selected: Bool
    /// 压在照片上：线是白的，孔的内沿也提亮。
    let onPhoto: Bool
    let face: Face
    let stub: Stub
    /// 系统字号放大了多少。
    @ScaledMetric private var type: CGFloat
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tagPose) private var pose

    init(size: TagSize = .medium, selected: Bool = false, onPhoto: Bool = false, @ViewBuilder face: () -> Face, @ViewBuilder stub: () -> Stub = { EmptyView() }) {
        self.size = size
        self.selected = selected
        self.onPhoto = onPhoto
        self.face = face()
        self.stub = stub()
        _type = ScaledMetric(wrappedValue: 1, relativeTo: size.style)
    }

    var body: some View {
        // 签比字长得慢一点：大字号下纸边不跟着一起变得很厚。
        let height = size.height * (1 + (type - 1) * 0.8), gap = height * 0.3
        let lane = size == .large ? TagShape.lane(height) : 0
        let inks = TagInks(brand: brand, dark: scheme == .dark, high: contrast == .increased, selected: selected, onPhoto: onPhoto)
        HStack(spacing: 0) {
            Whole { face }
                .padding(.leading, lane + TagShape.holeX(height) + TagShape.patchRadius(height, plain: size == .small) + height * 0.12)
                .padding(.trailing, gap)
            if Stub.self != EmptyView.self {
                stub
                    .foregroundStyle(inks.count)
                    .offset(x: pose.stubShift)
                    .opacity(pose.stubOpacity)
                    .padding(.horizontal, gap * 0.85)
                    .anchorPreference(key: TearKey.self, value: .bounds) { $0 }
            }
        }
        .font(.system(size.style, weight: .semibold))
        .lineLimit(1)
        .foregroundStyle(inks.name)
        .frame(minHeight: height)
        .backgroundPreferenceValue(TearKey.self) { stub in
            GeometryReader { proxy in
                let shape = TagShape(size: proxy.size, tear: stub.map { proxy[$0].minX }, threaded: size == .large, plain: size == .small, scale: scale)
                if shape.tear != nil {
                    TagPaper(drawing: TagDrawing(shape: shape, inks: inks, part: .stub))
                        .offset(x: pose.stubShift)
                        .opacity(pose.stubOpacity)
                }
                TagPaper(drawing: TagDrawing(shape: shape, inks: inks, part: .face))
            }
        }
        .keyframeAnimator(initialValue: 0.0, trigger: selected) { [pose] content, swing in
            content.posed(pose, swing: swing, lane: lane)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(TagMotion.swing(selected: selected, still: reduceMotion), duration: TagMotion.kick)
                SpringKeyframe(0, duration: TagMotion.settle, spring: Spring(response: 0.28, dampingRatio: 0.5))
            }
        }
    }
}

/// 名字放不下时省略到几个字，再摆的时候不会因为一点点舍入又少一个字：量和摆都多给半点。
private struct Whole: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        guard let width = proposal.width else { return view.sizeThatFits(proposal) }
        let size = view.sizeThatFits(ProposedViewSize(width: width + 0.5, height: proposal.height))
        return CGSize(width: size.width > width && size.width <= width + 0.5 ? width : size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: bounds.width + 0.5, height: bounds.height))
    }
}

private struct TearKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// 写着一个标签的荷札；有篇数时篇数在撕线右边的票根上。
struct TagLabel: View {
    let name: String
    var count: Int? = nil
    var size: TagSize = .medium
    var selected = false
    var onPhoto = false

    var body: some View {
        Group {
            if let count {
                TagSlip(size: size, selected: selected, onPhoto: onPhoto) { Text(verbatim: name) } stub: {
                    // 票根按位数取宽：“1”和“8”一样宽，撕线不会错开。
                    Text(verbatim: Self.widest(count))
                        .hidden()
                        .overlay { Text(verbatim: "\(count)").fixedSize() }
                        .font(.system(.footnote, design: .rounded, weight: .semibold).monospacedDigit())
                        .fixedSize()
                }
            } else {
                TagSlip(size: size, selected: selected, onPhoto: onPhoto) { Text(verbatim: name) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count.map { Text("\(Spoken.tag(name))，\($0) 篇") } ?? Text(Spoken.tag(name)))
    }

    static func widest(_ count: Int) -> String { String(repeating: "0", count: String(count).count) }
}

/// 一枚空白荷札：虚线描的纸边、没有填色，孔和补强纸是一样的。还没写上条件，点了再挂一枚。
struct BlankSlip<Face: View>: View {
    @ViewBuilder let face: Face
    @ScaledMetric(relativeTo: .subheadline) private var type: CGFloat = 1
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var scale
    @Environment(\.tagPose) private var pose

    var body: some View {
        let height = TagSize.medium.height * (1 + (type - 1) * 0.8)
        let inks = TagInks(brand: brand, dark: scheme == .dark, high: contrast == .increased, selected: false, onPhoto: false)
        face
            .foregroundStyle(Color.ink)
            .padding(.leading, TagShape.holeX(height) + TagShape.patchRadius(height) + height * 0.1)
            .padding(.trailing, height * 0.26)
            .frame(minHeight: height)
            .background {
                GeometryReader { proxy in
                    TagPaper(drawing: TagDrawing(shape: TagShape(size: proxy.size, scale: scale), inks: inks, part: .blank))
                }
            }
            .posed(pose)
    }
}
