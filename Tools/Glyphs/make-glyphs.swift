// 生成 App 里自己画的那套图标：每个图标是一个自定义符号（.symbolset），和系统符号一样跟着字号缩放、能进菜单和标签栏。
// App、Watch、小组件三个目标各写一份；桌面长按图标的快捷操作只收普通图片，另外导出几张单色模板图。
// 由 Tools/Glyphs/generate.sh 编译运行，不进 App。
//
// 画法和 App 图标一致：干净的几何形、圆头圆角，三层——
//   0 线条（主色）   1 一块平涂（次色，系统按层次自动变淡）   2 “日”（只有太阳、今天、落点用，调色板模式下是朱红）
// 平涂的块和线之间留一道缝：菜单里符号只有一种颜色时，形状也还读得出来。

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - 画图的小工具（24 × 24 的格子，y 朝下）

let W: CGFloat = 1.8

func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

/// 折线；`closed` 时首尾相连。
func poly(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points.map { pt($0.0, $0.1) })
    if closed { path.closeSubpath() }
    return path
}

func line(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGPath { poly([(x0, y0), (x1, y1)]) }

func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: min(r, w / 2), cornerHeight: min(r, h / 2), transform: nil)
}

func disc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil)
}

/// 圆弧，角度用度，0 朝右、顺时针（y 朝下）。
func arc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.addArc(center: pt(cx, cy), radius: r, startAngle: from * .pi / 180, endAngle: to * .pi / 180, clockwise: false)
    return path
}

/// 一段带曲线的路径：M L Q C Z，绝对坐标。
func curve(_ commands: String) -> CGPath {
    let path = CGMutablePath()
    var tokens = commands.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)[...]
    func n() -> CGFloat { CGFloat(Double(tokens.removeFirst())!) }
    while let command = tokens.popFirst() {
        switch command {
        case "M": path.move(to: pt(n(), n()))
        case "L": path.addLine(to: pt(n(), n()))
        case "Q": let c = pt(n(), n()); path.addQuadCurve(to: pt(n(), n()), control: c)
        case "C": let a = pt(n(), n()), b = pt(n(), n()); path.addCurve(to: pt(n(), n()), control1: a, control2: b)
        case "Z": path.closeSubpath()
        default: fatalError("curve: \(command)")
        }
    }
    return path
}

/// 把线描成面：圆头、圆角。
func stroke(_ path: CGPath, _ width: CGFloat = W) -> CGPath {
    path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4).normalized(using: .winding)
}

func union(_ paths: [CGPath]) -> CGPath {
    paths.dropFirst().reduce(paths[0].normalized(using: .winding)) { $0.union($1, using: .winding) }
}

func minus(_ path: CGPath, _ holes: CGPath...) -> CGPath {
    holes.reduce(path.normalized(using: .winding)) { $0.subtracting($1, using: .winding) }
}

/// 圆角的实心多边形：往里收一点再描一圈圆角。
func solid(_ points: [(CGFloat, CGFloat)], round r: CGFloat = 0.6) -> CGPath {
    let p = poly(points, closed: true)
    return union([p, stroke(p, r * 2)])
}

struct Glyph {
    var name: String
    /// 0 线条、1 平涂、2 日。
    var layers: [(level: Int, path: CGPath)]

    init(_ name: String, line: [CGPath] = [], tone: [CGPath] = [], sun: [CGPath] = []) {
        self.name = name
        layers = []
        if !tone.isEmpty { layers.append((1, union(tone))) }
        if !line.isEmpty { layers.append((0, union(line))) }
        if !sun.isEmpty { layers.append((2, union(sun))) }
    }
}

// MARK: - 图标

/// 一枚邮票的边：四边咬出齿孔。
func stampFrame(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, border: CGFloat = 2.3, nx: Int, ny: Int, bite: CGFloat = 0.95) -> CGPath {
    var frame = minus(rr(x, y, w, h, 1.2), rr(x + border, y + border, w - border * 2, h - border * 2, 0.9))
    for i in 0..<nx {
        let cx = x + w * (CGFloat(i) + 0.5) / CGFloat(nx)
        frame = minus(frame, disc(cx, y, bite), disc(cx, y + h, bite))
    }
    for i in 0..<ny {
        let cy = y + h * (CGFloat(i) + 0.5) / CGFloat(ny)
        frame = minus(frame, disc(x, cy, bite), disc(x + w, cy, bite))
    }
    return frame
}

func mountain(_ x: CGFloat, _ base: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
    solid([(x, base), (x + w * 0.36, base - h), (x + w * 0.56, base - h * 0.52), (x + w * 0.70, base - h * 0.78), (x + w, base)], round: 0.5)
}

func check(_ cx: CGFloat, _ cy: CGFloat, _ s: CGFloat) -> CGPath {
    poly([(cx - 0.47 * s, cy + 0.03 * s), (cx - 0.15 * s, cy + 0.34 * s), (cx + 0.47 * s, cy - 0.34 * s)])
}

func cross(_ cx: CGFloat, _ cy: CGFloat, _ s: CGFloat) -> [CGPath] {
    [line(cx - s, cy - s, cx + s, cy + s), line(cx + s, cy - s, cx - s, cy + s)]
}

func calendarBody() -> [CGPath] {
    [stroke(rr(3.6, 5.2, 16.8, 15.2, 3.2)), stroke(line(3.6, 10.2, 20.4, 10.2)), stroke(line(8.2, 3.2, 8.2, 6.4), 2), stroke(line(15.8, 3.2, 15.8, 6.4), 2)]
}

/// 一道浪：几个连着的波。
func wave(_ x0: CGFloat, _ x1: CGFloat, _ y: CGFloat, count: Int, height: CGFloat = 1.5) -> CGPath {
    let path = CGMutablePath(), step = (x1 - x0) / CGFloat(count)
    path.move(to: pt(x0, y))
    for i in 0..<count {
        let x = x0 + CGFloat(i) * step
        path.addQuadCurve(to: pt(x + step / 2, y), control: pt(x + step / 4, y - height))
        path.addQuadCurve(to: pt(x + step, y), control: pt(x + step * 3 / 4, y + height))
    }
    return path
}

/// 毛笔：笔杆从右上斜下来，笔头是一滴墨的形状，笔尖朝左下。`tip` 是笔尖。
func brush(tip: CGPoint, length: CGFloat) -> (handle: CGPath, tuft: CGPath) {
    let d: CGFloat = 0.7071
    func at(_ along: CGFloat, _ across: CGFloat) -> CGPoint { pt(tip.x + (along + across) * d, tip.y + (-along + across) * d) }
    let tuft = CGMutablePath()
    tuft.move(to: at(0, 0))
    tuft.addCurve(to: at(6.0, -1.25), control1: at(2.0, -0.3), control2: at(3.4, -3.6))
    tuft.addLine(to: at(6.0, 1.25))
    tuft.addCurve(to: at(0, 0), control1: at(3.4, 3.6), control2: at(2.0, 0.3))
    tuft.closeSubpath()
    return (stroke(poly([(at(7.6, 0).x, at(7.6, 0).y), (at(length, 0).x, at(length, 0).y)]), 2.5), union([tuft, stroke(tuft, 0.5)]))
}

/// 鸟居：笠木两头翘，下面一道贯，两根柱子往里收。
func torii() -> [CGPath] {
    [curve("M 2.6 4.4 Q 12 7.2 21.4 4.4 L 20.7 7.5 Q 12 9.8 3.3 7.5 Z"), stroke(curve("M 2.6 4.4 Q 12 7.2 21.4 4.4 L 20.7 7.5 Q 12 9.8 3.3 7.5 Z"), 0.6),
     stroke(line(5.2, 12.4, 18.8, 12.4)), stroke(line(7.7, 8.8, 6.9, 20.4), 2), stroke(line(16.3, 8.8, 17.1, 20.4), 2), stroke(line(12, 9.2, 12, 12.2), 1.6)]
}

/// 瑞云：平底，上面几团鼓起来。
func cloudShape() -> CGPath {
    minus(union([disc(7.6, 14.4, 3.6), disc(12.6, 11.2, 5.0), disc(17.2, 14.8, 3.2), rr(4, 13.4, 16.4, 4.6, 0.4)]), CGPath(rect: CGRect(x: 0, y: 18, width: 24, height: 8), transform: nil))
}

/// 富士山：顶上一小段平，两肩往下越走越缓；一道锯齿的雪线把雪顶和山身分开。
func fuji(_ cx: CGFloat, _ base: CGFloat, _ w: CGFloat, _ h: CGFloat, snow: Bool = true) -> CGPath {
    let half = w / 2, top = w * 0.10
    let body = CGMutablePath()
    body.move(to: pt(cx - half, base))
    body.addCurve(to: pt(cx - top, base - h), control1: pt(cx - half * 0.42, base - h * 0.10), control2: pt(cx - top * 2.3, base - h * 0.66))
    body.addLine(to: pt(cx + top, base - h))
    body.addCurve(to: pt(cx + half, base), control1: pt(cx + top * 2.3, base - h * 0.66), control2: pt(cx + half * 0.42, base - h * 0.10))
    body.closeSubpath()
    let shape = union([body, stroke(body, 0.7)])
    guard snow else { return shape }
    let y = base - h * 0.60, d = w * 0.075
    let zigzag = poly([(cx - d * 3.6, y + d * 0.9), (cx - d * 2.2, y - d * 0.5), (cx - d * 1.1, y + d * 1.0), (cx, y - d * 0.5),
                       (cx + d * 1.1, y + d * 1.0), (cx + d * 2.2, y - d * 0.5), (cx + d * 3.6, y + d * 0.9)])
    return minus(shape, stroke(zigzag, max(0.75, w * 0.055)))
}

/// 日めくり：一本一天撕一页的日历，上面一道装订，右下角翘起一页。
func dayCalendar() -> [CGPath] {
    [stroke(poly([(4.2, 6.4), (19.8, 6.4), (19.8, 16.6), (15.4, 21), (4.2, 21)], closed: true)),
     minus(rr(3.3, 3.0, 17.4, 5.0, 1.7), disc(8.2, 5.5, 0.85), disc(15.8, 5.5, 0.85)),
     stroke(poly([(15.4, 20.6), (15.4, 16.6), (19.4, 16.6)]), 1.5)]
}

/// 井桁：两横两竖，上下交错地编在一起。
func igeta() -> [CGPath] {
    let v1 = line(9.4, 4.2, 7.8, 19.8), v2 = line(16.2, 4.2, 14.6, 19.8), h1 = line(4.6, 9.2, 19.8, 9.2), h2 = line(4.2, 14.8, 19.4, 14.8)
    func under(_ a: CGPath, _ b: CGPath) -> CGPath { minus(stroke(a, 2.0), stroke(b, 3.0)) }
    return [under(v1, h1), under(h1, v2), under(v2, h2), under(h2, v1)]
}

/// 巴：两枚勾玉头尾相追，转着的。轮廓直接用圆弧连成：头的圆和外圆内切，尾巴的内弧和另一枚的头同心、隔一道缝。
/// 不要改回拿两个圆去减再沿中线切缝：缝在切点上会削到头的外缘，留下毛刺。
func tomoe() -> (a: CGPath, b: CGPath) {
    let round: CGFloat = 0.3, gap: CGFloat = 1.1 + round * 2, big: CGFloat = 8.8 - round
    let head = (big * 2 - gap) / 4, far = big - head, inner = head + gap
    let y = (big * big - inner * inner + far * far) / (2 * far), x = (big * big - y * y).squareRoot() // 尾尖
    let a = CGMutablePath()
    a.addArc(center: pt(12, 12), radius: big, startAngle: -.pi / 2, endAngle: atan2(y, x), clockwise: false)
    a.addArc(center: pt(12, 12 + far), radius: inner, startAngle: atan2(y - far, x), endAngle: -.pi / 2, clockwise: true)
    a.addArc(center: pt(12, 12 - far), radius: head, startAngle: .pi / 2, endAngle: .pi * 1.5, clockwise: false)
    a.closeSubpath()
    let one = union([a, stroke(a, round * 2)])
    return (one, turned(one, 180))
}

/// 折鹤：两翼朝上，颈在左、尾在右，几块折面之间留着折痕。
func crane() -> (line: [CGPath], tone: [CGPath]) {
    let wing = minus(solid([(7.6, 14.6), (12.9, 2.9), (16.4, 14.6)], round: 0.35), stroke(line(12.7, 5.2, 12.0, 14.8), 0.75))
    let neck = solid([(9.2, 16.0), (3.0, 8.4), (6.2, 17.0)], round: 0.35)
    let head = solid([(2.9, 8.2), (1.7, 12.0), (4.5, 10.4)], round: 0.3)
    let tail = solid([(14.8, 16.0), (21.6, 7.2), (17.8, 17.0)], round: 0.35)
    let body = solid([(7.6, 16.6), (16.4, 16.6), (12, 21.2)], round: 0.35)
    return ([wing, neck, head, tail], [body])
}

/// 菊：十二片花瓣围着花心。
func chrysanthemum() -> CGPath {
    let petals = (0..<12).map { i -> CGPath in
        let a = CGFloat(i) * .pi / 6
        return stroke(line(12 + cos(a) * 4.9, 12 + sin(a) * 4.9, 12 + cos(a) * 7.6, 12 + sin(a) * 7.6), 3.0)
    }
    return minus(union(petals + [disc(12, 12, 5.2)]), disc(12, 12, 3.5))
}

/// 木芥子：圆头上一片刘海，直筒的身子，腰上两道带。
func kokeshi() -> (line: [CGPath], tone: [CGPath]) {
    let head = disc(9.2, 7.4, 3.5)
    let hair = minus(disc(9.2, 7.4, 3.9), CGPath(rect: CGRect(x: 0, y: 6.3, width: 24, height: 12), transform: nil))
    let body = curve("M 6.6 12.2 L 11.8 12.2 C 12.9 15 13.2 17.6 12.8 20.6 L 5.6 20.6 C 5.2 17.6 5.5 15 6.6 12.2 Z")
    return ([stroke(head), hair, stroke(body)],
            [stroke(line(7.6, 15.2, 10.8, 15.2), 1.4), stroke(line(7.5, 17.6, 10.9, 17.6), 1.4),
             disc(17.6, 10.4, 2.7), union([curve("M 15.8 14.2 L 19.4 14.2 C 20.2 16.2 20.4 18.4 20.1 20.8 L 15.1 20.8 C 14.8 18.4 15 16.2 15.8 14.2 Z"),
                                           stroke(curve("M 15.8 14.2 L 19.4 14.2 C 20.2 16.2 20.4 18.4 20.1 20.8 L 15.1 20.8 C 14.8 18.4 15 16.2 15.8 14.2 Z"), 0.8)])])
}

/// 方头的线（木料的断面）。
func beam(_ path: CGPath, _ width: CGFloat) -> CGPath {
    path.copy(strokingWithWidth: width, lineCap: .butt, lineJoin: .miter, miterLimit: 4).normalized(using: .winding)
}

/// 源氏车：牛车的轮子。轮毂、八根轮辐，外圈是一段段拼起来的轮辋。
func genjiWheel() -> CGPath {
    var rim = stroke(disc(12, 12, 7.5), 2.8)
    var parts: [CGPath] = [stroke(disc(12, 12, 2.6), 1.7)]
    for i in 0..<8 {
        let a = CGFloat(i) * .pi / 4, joint = a + .pi / 8
        parts.append(stroke(line(12 + cos(a) * 3.5, 12 + sin(a) * 3.5, 12 + cos(a) * 6.4, 12 + sin(a) * 6.4), 1.6))
        rim = minus(rim, beam(line(12 + cos(joint) * 5.6, 12 + sin(joint) * 5.6, 12 + cos(joint) * 9.6, 12 + sin(joint) * 9.6), 0.85))
    }
    return union(parts + [rim])
}

/// 转一个角度（度，顺时针为正），默认绕格子中心。
func turned(_ path: CGPath, _ degrees: CGFloat, about c: CGPoint = pt(12, 12)) -> CGPath {
    var t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: degrees * .pi / 180).translatedBy(x: -c.x, y: -c.y)
    return path.copy(using: &t)!
}

/// 屑笼：竹编的纸篓，身上是笼目纹。
func basket() -> (line: [CGPath], tone: [CGPath]) {
    let inner = poly([(7.3, 8.0), (8.6, 18.8), (15.4, 18.8), (16.7, 8.0)], closed: true)
    let weave = union([line(7.0, 8.6, 13.6, 19.4), line(10.6, 7.4, 16.6, 17.2), line(14.4, 7.4, 17.4, 12.2), line(6.8, 13.6, 10.2, 19.2),
                       line(17.0, 8.6, 10.4, 19.4), line(13.4, 7.4, 7.4, 17.2), line(9.6, 7.4, 6.6, 12.2), line(17.2, 13.6, 13.8, 19.2)].map { stroke($0, 1.2) })
    return ([stroke(poly([(5.6, 6.6), (7.3, 20.2), (16.7, 20.2), (18.4, 6.6)])), stroke(line(4.4, 6.2, 19.6, 6.2), 2.3)],
            [weave.intersection(inner, using: .winding)])
}

/// 和矢：箭头、箭杆，尾上两对箭羽。
func arrowUp() -> (line: [CGPath], tone: [CGPath]) {
    ([solid([(12, 2.6), (9.3, 6.9), (14.7, 6.9)], round: 0.5), stroke(line(12, 6.6, 12, 17.2), 1.7)],
     [stroke(poly([(9.7, 13.4), (12, 11.2), (14.3, 13.4)]), 1.4), stroke(poly([(9.7, 16.4), (12, 14.2), (14.3, 16.4)]), 1.4)])
}

let stampJournal = stampFrame(3.0, 2.0, 18.0, 20.0, border: 2.5, nx: 4, ny: 5, bite: 1.1)
let brushEdit = brush(tip: pt(9.4, 14.8), length: 15.2)
let seigaiha: [CGPath] = [6, 12, 18].map { stroke(arc($0, 20.6, 3.0, 180, 360), 1.7) }

/// 加号是毛笔写的“十”：横画起笔顿一下、往右上走、收笔再按一下；竖画起笔斜切，往下收成悬针。
func brushedCross() -> CGPath {
    let across = brushedAcross()
    let down = curve("M 10.5 3.3 L 13.5 4.3 C 13.6 8.0 13.4 13.0 12.7 17.5 C 12.5 19.0 12.3 20.4 11.9 21.6 C 11.5 20.0 11.2 18.5 11.1 17.0 C 10.8 12.0 10.8 8.0 10.9 5.6 C 10.9 4.7 10.3 4.1 10.5 3.3 Z")
    return union([across, down, stroke(across, 0.5), stroke(down, 0.5)])
}

/// 关闭是同一支笔写的“乂”：先一撇，起笔顿、往左下出锋；再一捺，越走越重，脚上往右挑尖。
func brushedX() -> CGPath {
    let left = curve("M 16.7 4.2 L 19.3 5.5 C 17.4 8.6 14.4 12.0 11.0 15.1 C 8.9 17.0 6.8 18.6 4.6 19.8 C 6.2 18.0 7.8 16.0 9.4 13.9 C 11.8 10.6 14.2 7.8 16.1 5.8 C 16.5 5.3 16.6 4.8 16.7 4.2 Z")
    let right = curve("M 4.9 6.1 L 7.0 4.6 C 8.6 7.2 10.8 9.9 13.3 12.2 C 15.4 14.2 17.6 15.9 20.4 17.3 C 19.2 18.2 17.8 18.6 16.4 18.4 C 14.7 16.9 13.1 15.3 11.7 13.6 C 9.2 11.2 6.9 8.7 4.9 6.1 Z")
    return union([left, right, stroke(left, 0.5), stroke(right, 0.5)])
}

/// 完成是一笔“レ”：左边短而重，起笔斜切、几乎竖直地顿下去；到底一折，再往右上提，越走越细，收成尖。
func brushedCheck() -> CGPath {
    let path = curve("M 4.4 11.6 L 7.0 10.4 C 7.4 12.2 8.1 13.9 9.1 15.6 C 12.6 11.7 16.4 7.9 20.6 4.4 C 17.0 8.7 13.6 13.1 10.4 17.6 L 9.0 19.5 L 7.4 18.4 C 6.0 16.3 5.1 14.0 4.4 11.6 Z")
    return union([path, stroke(path, 0.5)])
}

/// 返回是一笔“く”：起笔斜切，往左下越走越细，到弯处一顿，再往右下按出去，收在一个斜尖上。
func brushedKu() -> CGPath {
    let path = curve("M 13.9 3.5 L 16.7 4.9 C 15.1 7.7 12.7 10.0 10.4 12.0 C 12.5 13.9 14.8 16.1 17.6 17.9 C 17.3 19.0 16.6 19.9 15.5 20.5 C 12.2 18.2 9.3 15.6 6.9 12.8 C 6.4 12.2 6.4 11.7 6.9 11.2 C 9.6 9.0 12.1 6.5 13.9 3.5 Z")
    return union([path, stroke(path, 0.5)])
}

/// 笔写的横画：“十”的那一横，单用时是“一”。
func brushedAcross() -> CGPath {
    curve("M 3.5 10.9 L 5.6 11.0 C 9.0 10.9 14.0 10.5 18.2 10.0 C 19.7 9.8 20.9 10.6 20.7 11.8 C 20.5 12.9 19.2 13.2 18.0 12.9 C 14.0 12.4 9.0 12.9 5.2 13.7 C 4.1 13.9 3.1 12.3 3.5 10.9 Z")
}

/// 以 `from` 为准放大缩小，再挪到 `to`。
func placed(_ path: CGPath, from: CGPoint, to: CGPoint, scale x: CGFloat, _ y: CGFloat? = nil) -> CGPath {
    var t = CGAffineTransform(translationX: to.x, y: to.y).scaledBy(x: x, y: y ?? x).translatedBy(x: -from.x, y: -from.y)
    return path.copy(using: &t)!
}

/// 改名：右上一支小一号的笔，刚写完底下的“一”。
func renameBrush() -> Glyph {
    let one = placed(brushedAcross(), from: pt(12, 12), to: pt(11.9, 19.5), scale: 1.1, 0.88)
    let tip = pt(10.8, 16.35), pen = brush(tip: tip, length: 15.6)
    let ferrule = stroke(line(tip.x + 4.0, tip.y - 6.8, tip.x + 6.8, tip.y - 4.0), 0.9)
    let small = [minus(pen.handle, ferrule), pen.tuft].map { placed($0, from: tip, to: tip, scale: 0.94) }
    return Glyph("pencil", line: small + [one, stroke(one, 0.5)])
}

/// 追加感想：窄长的一枚短册，纸头上穿一个孔，绳从孔里出来、越过纸边，顶端一个小结；纸上是同一支笔写的“十”。
func slipWithPlus() -> Glyph {
    let paper = stroke(rr(7.4, 5.4, 9.2, 16.2, 0.8)), hole = stroke(disc(12, 8.4, 1.2), 1.0)
    let ten = placed(brushedCross(), from: pt(12, 12), to: pt(12, 15.7), scale: 0.28)
    let string = union([disc(12, 1.8, 1.1), stroke(line(12, 2.4, 12, 6.9), 1.2)]) // 平涂在线条下面：纸边和孔都压着绳，保持完整
    return Glyph("append", line: [paper, hole, ten, stroke(ten, 0.7)].map { turned($0, 4) }, tone: [turned(string, 4)])
}

/// 写：窄长的一张纸，上面竖着写了一行字；笔从右下斜着落上来，笔尖正在这行字的末尾；右上一轮日。
func writeSlip() -> Glyph {
    let tip = pt(7.4, 14.0), pen = brush(tip: tip, length: 15.2)
    let handle = turned(pen.handle, 74, about: tip), tuft = turned(pen.tuft, 74, about: tip)
    let paper = stroke(rr(3.6, 2.6, 7.6, 18.8, 0.7))
    return Glyph("write", line: [minus(paper, stroke(handle, 2.0), stroke(tuft, 2.0)), handle, tuft],
                 tone: [stroke(line(7.4, 6.2, 7.4, 11.6), 1.7)], sun: [disc(17.8, 6.2, 3.0)])
}

/// 那年今日：叠着的两页日めくり，后面那页（上一年）往右上错开，只露出一条水色；前面是今天，一轮日。
func onThisDay() -> Glyph {
    let front = rr(2.6, 5.6, 15.6, 15.9, 1.7), d: CGFloat = 2.8
    let back = minus(rr(2.6 + d, 5.6 - d, 15.6, 15.9, 1.7), front, stroke(front, 1.7))
    return Glyph("onthisday",
                 line: [stroke(rr(3.5, 7.0, 13.8, 13.6, 0.8)), minus(rr(2.6, 5.6, 15.6, 4.8, 1.7), disc(7.0, 8.0, 0.85), disc(13.8, 8.0, 0.85))],
                 tone: [back], sun: [disc(10.4, 15.1, 2.7)])
}

/// 折纸的纸飞机：上半张机翼是线，下半张是一块平涂，中间一道折缝，机腹折下来一角。
func paperPlane() -> Glyph {
    let upper = poly([(20.8, 3.2), (3.0, 9.8), (9.6, 13.6)], closed: true)
    let lower = solid([(20.9, 5.6), (12.0, 14.4), (15.6, 20.6)], round: 0.5)
    let belly = minus(solid([(9.2, 13.6), (9.6, 20.4), (13.6, 16.4), (11.0, 13.6)], round: 0.5), lower, stroke(lower, 1.5))
    return Glyph("send", line: [stroke(upper), belly], tone: [lower])
}

/// 没写进：短册被风吹歪了，上面只有一道横（和追加感想的“十”相对）；左边两道风。
func blownSlip() -> Glyph {
    let slip = curve("M 6.8 5.6 L 14.8 3.2 C 15.0 8.6 17.0 13.4 20.6 17.4 L 13.0 20.9 C 9.2 16.4 7.0 11.2 6.8 5.6 Z")
    return Glyph("alert", line: [minus(stroke(slip), disc(10.8, 4.4, 1.2)), stroke(line(11.1, 12.8, 14.3, 11.5), 1.8)],
                 tone: [stroke(line(3.0, 13.0, 5.4, 13.0), 1.6), stroke(line(2.6, 17.4, 7.4, 17.4), 1.6)])
}

/// 空相纸：四角插在相册的三角相角里，里面什么也没有；贴得稍微歪一点，才像相册里的照片，不像取景框。
func emptyPhoto() -> Glyph {
    let (x0, x1, y0, y1, s): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = (2.5, 21.5, 3.5, 20.5, 4.2)
    let corners = [(x0, y0, x0 + s, y0 + s), (x1, y0, x1 - s, y0 + s), (x0, y1, x0 + s, y1 - s), (x1, y1, x1 - s, y1 - s)].map {
        solid([($0.0, $0.1), ($0.2, $0.1), ($0.0, $0.3)], round: 0.5)
    }
    let paper = minus(stroke(rr(3.8, 4.8, 16.4, 14.4, 0.6)), union(corners.flatMap { [$0, stroke($0, 1.6)] }))
    return Glyph("empty.photo", line: [turned(paper, -6)], tone: corners.map { turned($0, -6) })
}

/// 没有找到：镜里没有富士，只有一道水平线，上面一片雾（槍霞，两道错开的横带）。
func emptySearch() -> Glyph {
    Glyph("empty.search",
          line: [stroke(disc(10.6, 10.6, 6.6)), stroke(line(15.7, 15.7, 20.4, 20.4), 2.4), stroke(line(5.0, 13.2, 16.2, 13.2), 1.5)],
          tone: [stroke(line(7.9, 10.2, 11.2, 10.2), 2.0), stroke(line(9.9, 8.3, 13.0, 8.3), 2.0)])
}

/// 线勾的一块，里面留一道缝再平涂。
func filledOutline(_ shape: CGPath, gap: CGFloat) -> (line: CGPath, tone: CGPath) {
    (stroke(shape), minus(shape, stroke(shape, W + gap * 2)))
}

/// 月牙和一颗星；日式的画法里，星就是一个点。
func moonAndStar() -> Glyph {
    let moon = filledOutline(minus(disc(11.2, 12.8, 8.2), disc(15.8, 8.2, 7.4)), gap: 0.8)
    return Glyph("moon", line: [moon.line, disc(17.6, 6.6, 1.4)], tone: [moon.tone])
}

/// 半日半月：左半是日，右半沿着同一个圆收成月牙，中间一道缝。
func sunMoon() -> Glyph {
    func half(_ x: CGFloat, _ width: CGFloat) -> CGPath { CGPath(rect: CGRect(x: x, y: 0, width: width, height: 24), transform: nil) }
    let sun = disc(12, 12, 8.7).intersection(half(0, 10.9), using: .winding)
    let moon = filledOutline(minus(disc(12, 12, 8.2).intersection(half(13.6, 11), using: .winding), disc(-2.7, 12, 17.9)), gap: 0.65)
    return Glyph("auto", line: [moon.line], tone: [moon.tone], sun: [union([sun, stroke(sun, 0.8)])])
}

let glyphs: [Glyph] = [
    // 标签栏：邮票（富士山和红日）、初日（青海波上升起的太阳）、放大镜里的富士山
    Glyph("journal", line: [stampJournal], tone: [fuji(12, 18.4, 12.2, 6.8)], sun: [disc(15.4, 7.9, 1.5)]),
    Glyph("review",
          line: seigaiha + [stroke(line(12, 3.2, 12, 5.2)), stroke(line(5.0, 6.8, 6.4, 8.2)), stroke(line(19.0, 6.8, 17.6, 8.2))],
          tone: [6, 12, 18].map { stroke(arc($0, 20.6, 0.9, 180, 360), 1.5) },
          sun: [minus(disc(12, 15.2, 5.4), disc(6, 20.6, 4.4), disc(12, 20.6, 4.4), disc(18, 20.6, 4.4), CGPath(rect: CGRect(x: 0, y: 20.6, width: 24, height: 6), transform: nil))]),
    Glyph("search",
          line: [stroke(disc(10.6, 10.6, 6.6)), stroke(line(15.7, 15.7, 20.4, 20.4), 2.4)],
          tone: [fuji(10.6, 13.6, 9.4, 5.0).intersection(disc(10.6, 10.6, 4.9), using: .winding)]),

    // 日记的四种看法：卷轴、日めくり、市松、绘图。`.small` 是 16 pt 以下用的简化版
    Glyph("list",
          line: [stroke(rr(3.6, 3.8, 6.6, 6.6, 1.7), 1.6), stroke(rr(3.6, 13.6, 6.6, 6.6, 1.7), 1.6), stroke(line(13.4, 5.6, 20.4, 5.6)), stroke(line(13.4, 15.4, 20.4, 15.4))],
          tone: [stroke(line(13.4, 9.0, 17.6, 9.0), 1.6), stroke(line(13.4, 18.8, 17.6, 18.8), 1.6), fuji(6.9, 19.0, 4.6, 2.9, snow: false)],
          sun: [disc(6.9, 7.1, 1.5)]),
    Glyph("list.small",
          line: [stroke(rr(3.6, 3.8, 6.4, 6.4, 1.6), 2), stroke(rr(3.6, 13.8, 6.4, 6.4, 1.6), 2), stroke(line(14.2, 7, 20.4, 7), 2.2), stroke(line(14.2, 17, 20.4, 17), 2.2)]),
    Glyph("calendar", line: dayCalendar(), sun: [disc(11.4, 13.7, 3.1)]),
    Glyph("photos",
          line: [(0, 0), (2, 0), (1, 1), (0, 2), (2, 2)].map { rr(3.2 + CGFloat($0.0) * 6.1, 3.2 + CGFloat($0.1) * 6.1, 5.4, 5.4, 1.3) },
          tone: [(1, 0), (0, 1), (2, 1), (1, 2)].map { rr(3.2 + CGFloat($0.0) * 6.1, 3.2 + CGFloat($0.1) * 6.1, 5.4, 5.4, 1.3) }),
    Glyph("photos.small", line: [rr(3.4, 3.4, 7.9, 7.9, 1.8), rr(12.7, 12.7, 7.9, 7.9, 1.8)], tone: [rr(12.7, 3.4, 7.9, 7.9, 1.8), rr(3.4, 12.7, 7.9, 7.9, 1.8)]),
    Glyph("map",
          line: [stroke(poly([(3.6, 6.6), (9, 4.3), (15, 6.6), (20.4, 4.3), (20.4, 17.4), (15, 19.7), (9, 17.4), (3.6, 19.7)], closed: true))],
          tone: [fuji(11.2, 16.2, 11.4, 5.8)], sun: [disc(16.6, 8.8, 1.5)]),
    // 退回去看全部地点：两支箭头往里收，另外两角是图上的两处
    Glyph("map.all",
          line: [stroke(line(19.8, 4.2, 13.9, 10.1)), stroke(poly([(13.7, 5.2), (13.7, 10.3), (18.8, 10.3)])),
                 stroke(line(4.2, 19.8, 10.1, 13.9)), stroke(poly([(10.3, 18.8), (10.3, 13.7), (5.2, 13.7)]))],
          tone: [disc(6.4, 6.4, 2.3), disc(17.6, 17.6, 2.3)]),

    // 最基本的记号：保持最朴素，一眼能认。添加、关闭、完成、返回是同一支笔写的
    Glyph("plus", line: [brushedCross()]),
    Glyph("xmark", line: [brushedX()]),
    Glyph("checkmark", line: [brushedCheck()]),
    Glyph("back", line: [brushedKu()]),
    Glyph("chevron.right", line: [stroke(poly([(9, 5.6), (15.4, 12), (9, 18.4)]), 2.2)]),
    Glyph("chevron.down", line: [stroke(poly([(5.6, 9), (12, 15.4), (18.4, 9)]), 2.2)]),
    Glyph("chevron.up", line: [stroke(poly([(5.6, 15), (12, 8.6), (18.4, 15)]), 2.2)]),
    Glyph("more", line: [disc(5.4, 12, 1.6), disc(12, 12, 1.6), disc(18.6, 12, 1.6)]),
    Glyph("collapse", line: [stroke(poly([(5.6, 9.8), (12, 13.8), (18.4, 9.8)]), 2.3)]),
    Glyph("arrow.out", line: [stroke(line(6.8, 17.2, 17, 7)), stroke(poly([(9.2, 6.8), (17.2, 6.8), (17.2, 14.8)]))]),

    // 动作：毛笔、折鹤、短册、巴
    Glyph("edit",
          line: [minus(stroke(rr(4.0, 6.4, 14, 14, 3.2)), CGPath(rect: CGRect(x: 9.8, y: 2, width: 12.4, height: 12.6), transform: nil)),
                 minus(brushEdit.handle, stroke(line(13.6, 8.0, 16.2, 10.6), 0.8)), brushEdit.tuft],
          tone: [stroke(line(7.2, 17.0, 11.2, 17.0), 1.7)]),
    renameBrush(),
    Glyph("share",
          line: [stroke(poly([(8.2, 10.4), (5, 10.4), (5, 20.4), (19, 20.4), (19, 10.4), (15.8, 10.4)]))] + arrowUp().line, tone: arrowUp().tone),
    Glyph("trash", line: basket().line, tone: basket().tone),
    slipWithPlus(),
    Glyph("refresh", line: [tomoe().a], tone: [tomoe().b]),
    Glyph("keyboard.down",
          line: [stroke(rr(2.6, 3.6, 18.8, 11.6, 2.8)), stroke(poly([(8.8, 18.6), (12, 21.4), (15.2, 18.6)]))],
          tone: [disc(6.6, 7.6, 0.95), disc(10.2, 7.6, 0.95), disc(13.8, 7.6, 0.95), disc(17.4, 7.6, 0.95), stroke(line(8.4, 11.6, 15.6, 11.6), 1.7)]),

    // 内容：荷札、井桁、鸟居、菊、木芥子、梅、竖排的字、和綴じ、瑞云
    // 和界面上的标签（TagLabel）同一个形状：横着的签，左端削两角、孔外一圈补强纸、穿一截线头，右边平涂的一笔是写在上面的名字
    Glyph("tag",
          line: [stroke(poly([(8.6, 7.4), (21.8, 7.4), (21.8, 18.6), (8.6, 18.6), (4.8, 15.2), (4.8, 10.8)], closed: true)), stroke(disc(9.4, 13, 1.5), 1.4),
                 stroke(curve("M 4.8 12.6 C 3.0 11.0 2.4 8.0 3.4 4.8"), 1.4)],
          tone: [stroke(line(14.2, 13, 18.0, 13), 2.4)]),
    Glyph("hashtag",
          line: [beam(line(9.0, 3.6, 9.0, 20.4), 2.1), beam(line(15.0, 3.6, 15.0, 20.4), 2.1), beam(line(3.6, 9.0, 20.4, 9.0), 2.1), beam(line(3.6, 15.0, 20.4, 15.0), 2.1)],
          tone: [rr(10.9, 10.9, 2.2, 2.2, 0.3)]),
    Glyph("place", line: torii()),
    Glyph("settings", line: [genjiWheel()], tone: [disc(12, 12, 1.1)]),
    Glyph("camera",
          line: [stroke(rr(2.8, 6.8, 18.4, 13.2, 3.2)), stroke(poly([(8.2, 6.6), (9.6, 4.2), (14.4, 4.2), (15.8, 6.6)])), stroke(disc(12, 13.3, 3.6), 1.6)],
          tone: [disc(12, 13.3, 1.5)], sun: [disc(17.6, 9.8, 0.95)]),
    Glyph("album",
          line: [minus(stroke(rr(7.2, 3.6, 13.2, 10.8, 2.6)), rr(2.0, 6.9, 16.6, 14.2, 3.4)), stroke(rr(3.6, 8.5, 13.4, 11, 2.6))],
          tone: [fuji(9.6, 17.6, 9.4, 4.8)], sun: [disc(14.0, 11.6, 1.1)]),
    Glyph("mic",
          line: [stroke(rr(9, 3, 6, 11.2, 3)), stroke(curve("M 5.6 11.4 C 5.6 15 8.4 17.8 12 17.8 C 15.6 17.8 18.4 15 18.4 11.4")), stroke(line(12, 18, 12, 21))]),
    Glyph("mic.fill",
          line: [rr(8.6, 2.6, 6.8, 12, 3.4), stroke(curve("M 5.4 11.4 C 5.4 15.1 8.3 18 12 18 C 15.7 18 18.6 15.1 18.6 11.4")), stroke(line(12, 18, 12, 21.2))]),
    Glyph("people",
          line: kokeshi().line, tone: kokeshi().tone),
    Glyph("suggestion",
          line: [stroke(union((0..<5).map { i -> CGPath in
              let a = CGFloat(i) * 2 * .pi / 5 - .pi / 2
              return disc(12 + cos(a) * 5.2, 12 + sin(a) * 5.2, 3.5)
          } + [disc(12, 12, 4)]), 1.7)],
          tone: (0..<5).map { i -> CGPath in
              let a = CGFloat(i) * 2 * .pi / 5 - .pi / 2
              return stroke(line(12 + cos(a) * 3.4, 12 + sin(a) * 3.4, 12 + cos(a) * 5.4, 12 + sin(a) * 5.4), 1.3)
          },
          sun: [disc(12, 12, 1.7)]),
    Glyph("doc",
          line: [stroke(rr(4.8, 3.6, 14.4, 16.8, 1.8)), stroke(rr(12.2, 6.6, 3.8, 7.4, 0.9), 1.4)],
          tone: [stroke(line(8.2, 4.6, 8.2, 19.4), 1.4)] + [6.8, 10.3, 13.8, 17.3].map { stroke(line(5.6, $0, 8.2, $0), 1.4) }),
    Glyph("video", line: [rr(2.6, 6.4, 13, 11.2, 3), solid([(17.2, 10.6), (21, 8.4), (21, 15.6), (17.2, 13.4)], round: 0.7)]),
    Glyph("live",
          line: [disc(12, 12, 2.1), stroke(disc(12, 12, 5.2), 1.6)] + (0..<12).map { i in
              let a = CGFloat(i) * .pi / 6
              return disc(12 + cos(a) * 8.6, 12 + sin(a) * 8.6, 0.8)
          }),
    Glyph("phone", line: [stroke(rr(6.8, 2.6, 10.4, 18.8, 2.8))], tone: [stroke(line(10.6, 5.8, 13.4, 5.8), 1.5)]),
    Glyph("cloud", line: [stroke(cloudShape())], tone: [stroke(curve("M 16.6 15.0 C 15.4 16.4 11.2 16.2 10.6 13.6 C 10.2 11.6 12.4 10.4 13.6 11.6 C 14.4 12.4 13.8 13.6 12.9 13.4"), 1.4)]),

    // 选中、清除
    Glyph("circle", line: [stroke(disc(12, 12, 8.3), 1.6)]),
    Glyph("check.circle", line: [stroke(disc(12, 12, 8.3)), stroke(check(12, 12.2, 8.6), 1.9)]),
    Glyph("check.circle.fill", line: [minus(disc(12, 12, 9.2), stroke(check(12, 12.2, 8.6), 2.0))]),
    Glyph("calendar.plus", line: dayCalendar() + [stroke(line(11.4, 10.6, 11.4, 16.8), 1.7), stroke(line(8.3, 13.7, 14.5, 13.7), 1.7)]),

    // 系统外壳和 Watch：写、那年今日、发出、没写进
    writeSlip(), onThisDay(), paperPlane(), blownSlip(),

    // 空状态：空相纸、镜里没有富士
    emptyPhoto(), emptySearch(),

    // 深浅色：初日、月和星、半日半月
    Glyph("sun",
          line: [stroke(line(3.2, 16.6, 20.8, 16.6)), stroke(line(12, 3.4, 12, 5.2)), stroke(line(4.6, 6.8, 5.9, 8.1)), stroke(line(19.4, 6.8, 18.1, 8.1))],
          tone: [stroke(line(8.0, 20.2, 16.0, 20.2), 1.7)],
          sun: [disc(12, 14.9, 5.6).intersection(CGPath(rect: CGRect(x: 0, y: 0, width: 24, height: 14.9), transform: nil), using: .winding)]),
    moonAndStar(), sunMoon(),
]

// MARK: - 输出：自定义符号的 SVG

/// 符号模板里 Regular-M 的坐标：原点在左边距和基线上，y 朝下，大写字母高 70.459。24 格的图标居中在大写字母的半高上。
let unit: CGFloat = 5.8
let capHeight: CGFloat = 70.459

func data(_ path: CGPath) -> String {
    func f(_ p: CGPoint) -> String {
        String(format: "%.3f %.3f", p.x * unit, (p.y - 12) * unit - capHeight / 2)
    }
    var out: [String] = []
    path.applyWithBlock { element in
        let p = element.pointee.points
        switch element.pointee.type {
        case .moveToPoint: out.append("M\(f(p[0]))")
        case .addLineToPoint: out.append("L\(f(p[0]))")
        case .addQuadCurveToPoint: out.append("Q\(f(p[0])) \(f(p[1]))")
        case .addCurveToPoint: out.append("C\(f(p[0])) \(f(p[1])) \(f(p[2]))")
        case .closeSubpath: out.append("Z")
        @unknown default: break
        }
    }
    return out.joined()
}

func symbolSVG(_ glyph: Glyph) -> String {
    let left: CGFloat = 1400, baseline: CGFloat = 1126, width = 24 * unit
    let classes = ["hierarchical-0:primary SFSymbolsPreviewWireframe", "hierarchical-1:secondary SFSymbolsPreviewWireframe", "hierarchical-2:tertiary SFSymbolsPreviewWireframe"]
    let paths = glyph.layers.map { "   <path class=\"\(classes[$0.level])\" d=\"\(data($0.path))\"/>" }.joined(separator: "\n")
    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <svg version="1.1" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="3300" height="2200">
     <g id="Notes">
      <rect height="2200" id="artboard" style="fill:white;opacity:1" width="3300" x="0" y="0"/>
      <text id="template-version" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1933)">Template v.3.0</text>
      <text id="descriptive-name" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1969)">\(glyph.name)</text>
     </g>
     <g id="Guides">
      <line id="Baseline-S" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="696" y2="696"/>
      <line id="Capline-S" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="625.541" y2="625.541"/>
      <line id="Baseline-M" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="1126" y2="1126"/>
      <line id="Capline-M" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="1055.54" y2="1055.54"/>
      <line id="Baseline-L" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="1556" y2="1556"/>
      <line id="Capline-L" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="1485.54" y2="1485.54"/>
      <line id="left-margin-Regular-M" style="fill:none;stroke:#00AEEF;stroke-width:0.5;opacity:1.0;" x1="\(left)" x2="\(left)" y1="1030.79" y2="1150.12"/>
      <line id="right-margin-Regular-M" style="fill:none;stroke:#00AEEF;stroke-width:0.5;opacity:1.0;" x1="\(left + width)" x2="\(left + width)" y1="1030.79" y2="1150.12"/>
     </g>
     <g id="Symbols">
      <g id="Regular-M" transform="matrix(1 0 0 1 \(left) \(baseline))">
    \(paths)
      </g>
     </g>
    </svg>

    """
}

// MARK: - 样张

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let labels: [String: String] = ["journal": "日记 · 邮票", "review": "回顾 · 初日と青海波", "search": "搜索 · 镜中富士", "list": "列表 · 日之丸", "calendar": "日历 · 日めくり", "photos": "照片 · 市松", "map": "地图 · 绘图", "map.all": "回到全部地点", "plus": "添加 · 笔写的十", "xmark": "关闭 · 笔写的乂", "checkmark": "完成 · 笔写的レ", "back": "返回 · 笔写的く", "chevron.right": "前往", "chevron.down": "展开", "chevron.up": "收起", "more": "更多", "edit": "编辑 · 毛笔", "pencil": "改名 · 毛笔", "share": "分享 · 和矢", "trash": "删除 · 屑笼", "append": "追加感想 · 短册", "refresh": "同步 · 巴", "arrow.out": "跳转", "keyboard.down": "收起键盘", "collapse": "收起", "tag": "标签 · 荷札", "hashtag": "插入标签 · 井桁", "place": "地点 · 鸟居", "settings": "设置 · 源氏车", "camera": "拍照", "album": "相册", "mic": "口述", "mic.fill": "口述中", "people": "人物 · 木芥子", "suggestion": "建议 · 梅", "doc": "导出 · 和綴じ", "video": "视频", "live": "实况", "phone": "手机", "cloud": "iCloud · 瑞云", "circle": "未选", "check.circle": "选择", "check.circle.fill": "已选", "calendar.plus": "选日期", "list.small": "列表 · 小尺寸", "photos.small": "照片 · 小尺寸", "write": "写 · 短册と筆", "onthisday": "那年今日 · 日めくり", "send": "发出 · 折り紙", "alert": "没写进 · 風と短册", "empty.photo": "照片库是空的 · 相角", "empty.search": "没有找到 · 霞", "sun": "浅色 · 初日", "moon": "深色 · 月と星", "auto": "跟随系统 · 半日半月"]
func sheet(dark: Bool) -> CGImage {
    let columns = 8, cell: CGFloat = 132, rows = (glyphs.count + columns - 1) / columns
    let width = Int(cell) * columns + 40, height = Int(cell) * rows + 40
    let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    cg.translateBy(x: 0, y: CGFloat(height))
    cg.scaleBy(x: 1, y: -1)
    cg.setFillColor(rgb(dark ? 0x0E1622 : 0xFBF9F4))
    cg.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let ink = dark ? UInt32(0xEEF2F6) : 0x14243A, sun: UInt32 = dark ? 0xE65540 : 0xE2452F
    func draw(_ glyph: Glyph, at origin: CGPoint, size: CGFloat, mono: Bool) {
        cg.saveGState()
        cg.translateBy(x: origin.x, y: origin.y)
        cg.scaleBy(x: size / 24, y: size / 24)
        for layer in glyph.layers {
            cg.addPath(layer.path)
            cg.setFillColor(mono ? rgb(ink) : layer.level == 0 ? rgb(ink) : layer.level == 1 ? rgb(dark ? 0x74A3C8 : 0x5C9CCB, 0.85) : rgb(sun))
            cg.fillPath()
        }
        cg.restoreGState()
    }
    for (i, glyph) in glyphs.enumerated() {
        let x = 20 + CGFloat(i % columns) * cell, y = 20 + CGFloat(i / columns) * cell
        draw(glyph, at: pt(x + 12, y + 10), size: 64, mono: false)
        draw(glyph, at: pt(x + 86, y + 10), size: 24, mono: false)
        draw(glyph, at: pt(x + 86, y + 46), size: 24, mono: true)
        let font = CTFontCreateWithName("PingFangSC-Medium" as CFString, 12.5, nil)
        let text = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, (labels[glyph.name] ?? glyph.name) as CFString,
            [kCTFontAttributeName: font, kCTForegroundColorAttributeName: rgb(ink, 0.55)] as CFDictionary)!)
        cg.saveGState()
        cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        cg.textPosition = pt(x + 10, y + 98)
        CTLineDraw(text, cg)
        cg.restoreGState()
    }
    return cg.makeImage()!
}

/// 逐个检查用的大样：一页八个，每个一张大图、四个小尺寸（三色和单色）。
func closeUp(_ list: [Glyph]) -> CGImage {
    let cell: CGFloat = 250, columns = 4, rows = (list.count + columns - 1) / columns
    let width = Int(cell) * columns, height = Int(cell) * rows
    let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    cg.translateBy(x: 0, y: CGFloat(height))
    cg.scaleBy(x: 1, y: -1)
    cg.setFillColor(rgb(0xFBF9F4))
    cg.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for (i, glyph) in list.enumerated() {
        let x = CGFloat(i % columns) * cell, y = CGFloat(i / columns) * cell
        func draw(at origin: CGPoint, size: CGFloat, mono: Bool) {
            cg.saveGState()
            cg.translateBy(x: origin.x, y: origin.y)
            cg.scaleBy(x: size / 24, y: size / 24)
            for layer in glyph.layers {
                cg.addPath(layer.path)
                cg.setFillColor(mono || layer.level == 0 ? rgb(0x14243A) : layer.level == 1 ? rgb(0x5C9CCB, 0.85) : rgb(0xE2452F))
                cg.fillPath()
            }
            cg.restoreGState()
        }
        cg.setStrokeColor(rgb(0x14243A, 0.08)); cg.setLineWidth(1)
        cg.stroke(CGRect(x: x + 20, y: y + 14, width: 168, height: 168))
        draw(at: pt(x + 20, y + 14), size: 168, mono: false)
        draw(at: pt(x + 200, y + 20), size: 34, mono: false)
        draw(at: pt(x + 205, y + 70), size: 24, mono: false)
        draw(at: pt(x + 205, y + 110), size: 24, mono: true)
        draw(at: pt(x + 208, y + 150), size: 17, mono: true)
        let font = CTFontCreateWithName("PingFangSC-Medium" as CFString, 15, nil)
        let text = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, (labels[glyph.name] ?? glyph.name) as CFString,
            [kCTFontAttributeName: font, kCTForegroundColorAttributeName: rgb(0x14243A, 0.6)] as CFDictionary)!)
        cg.saveGState()
        cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        cg.textPosition = pt(x + 20, y + 212)
        CTLineDraw(text, cg)
        cg.restoreGState()
    }
    return cg.makeImage()!
}

/// 小尺寸对照：按 @3x 画 36、20、16 pt，三色和单色，覆盖全部图标。验收小尺寸看这张。
func smallSizes() -> CGImage {
    let columns = 7, cellWidth: CGFloat = 100, cellHeight: CGFloat = 80, scale: CGFloat = 3
    let width = Int(cellWidth * scale) * columns, height = Int(cellHeight * scale) * ((glyphs.count + columns - 1) / columns)
    let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    cg.setFillColor(rgb(0xFBF9F4))
    cg.fill(CGRect(x: 0, y: 0, width: width, height: height))
    cg.translateBy(x: 0, y: CGFloat(height))
    cg.scaleBy(x: scale, y: -scale)
    for (i, glyph) in glyphs.enumerated() {
        let x = CGFloat(i % columns) * cellWidth, y = CGFloat(i / columns) * cellHeight
        for (dx, dy, size, mono) in [(6, 10, 36, false), (50, 6, 20, false), (76, 8, 16, false), (50, 34, 20, true), (76, 36, 16, true)] as [(CGFloat, CGFloat, CGFloat, Bool)] {
            cg.saveGState()
            cg.translateBy(x: x + dx, y: y + dy)
            cg.scaleBy(x: size / 24, y: size / 24)
            for layer in glyph.layers {
                cg.addPath(layer.path)
                cg.setFillColor(mono || layer.level == 0 ? rgb(0x14243A) : layer.level == 1 ? rgb(0x5C9CCB, 0.85) : rgb(0xE2452F))
                cg.fillPath()
            }
            cg.restoreGState()
        }
        let font = CTFontCreateWithName("PingFangSC-Medium" as CFString, 7.5, nil)
        let text = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, glyph.name as CFString,
            [kCTFontAttributeName: font, kCTForegroundColorAttributeName: rgb(0x14243A, 0.6)] as CFDictionary)!)
        cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        cg.textPosition = pt(x + 6, y + 66)
        CTLineDraw(text, cg)
    }
    return cg.makeImage()!
}

/// 桌面快捷操作的模板图：35 × 35 pt 的画布，图标 28 pt 居中；纯黑加透明，系统按模板着色。
func template(_ glyph: Glyph, scale: CGFloat) -> CGImage {
    let side = 35 * scale, size = 28 * scale
    let cg = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    cg.translateBy(x: (side - size) / 2, y: (side + size) / 2)
    cg.scaleBy(x: size / 24, y: -size / 24)
    cg.setFillColor(rgb(0x000000))
    for layer in glyph.layers {
        cg.addPath(layer.path)
        cg.fillPath()
    }
    return cg.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
}

// MARK: - 入口

let arguments = CommandLine.arguments
/// 三个目标各一份：扩展和 Watch App 读不到 App 的资源目录。App 带全套；手表和小组件只带自己用到的
/// （连同编进它们的 Shared、WidgetShared 里用到的）。它们要用新的图标就在这里加一行；漏了 Tools/lint.sh 会报。
let catalogs: [(target: String, only: Set<String>?)] = [
    ("PhotoDiary", nil),
    ("PhotoDiaryWatch", ["alert", "check.circle.fill", "empty.photo", "live", "mic", "mic.fill", "onthisday", "phone", "place",
                         "refresh", "send", "trash", "video"]),
    ("PhotoDiaryWidgets", ["empty.photo", "place", "refresh", "write"]),
]
func catalogURL(_ target: String) -> URL { URL(filePath: "\(target)/Assets.xcassets", directoryHint: .isDirectory) }
/// HomeScreenShortcut 的四项用的模板图（`shortcut.<名字>`），只有 App 要。
let shortcuts = ["write", "camera", "onthisday", "search"]
let folderInfo = #"{"info":{"author":"xcode","version":1}}"#

/// 清空再建一个资源目录里的文件夹：改了名、删掉的图标不会留在里面。
func emptyFolder(_ name: String, in catalog: URL) throws -> URL {
    let folder = catalog.appending(path: name, directoryHint: .isDirectory)
    try? FileManager.default.removeItem(at: folder)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try folderInfo.write(to: folder.appending(path: "Contents.json"), atomically: true, encoding: .utf8)
    return folder
}

if !arguments.contains("--no-assets") {
    for (target, only) in catalogs {
        if let missing = only?.subtracting(glyphs.map(\.name)), !missing.isEmpty {
            fatalError("\(target) 的清单里有没画的图标：\(missing.sorted().joined(separator: "、"))")
        }
        let folder = try emptyFolder("Glyphs", in: catalogURL(target))
        for glyph in glyphs where only?.contains(glyph.name) ?? true {
            let set = folder.appending(path: "glyph.\(glyph.name).symbolset", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
            try symbolSVG(glyph).write(to: set.appending(path: "\(glyph.name).svg"), atomically: true, encoding: .utf8)
            try #"{"info":{"author":"xcode","version":1},"symbols":[{"filename":"\#(glyph.name).svg","idiom":"universal"}]}"#
                .write(to: set.appending(path: "Contents.json"), atomically: true, encoding: .utf8)
        }
    }
    let folder = try emptyFolder("Shortcuts", in: catalogURL("PhotoDiary"))
    for name in shortcuts {
        let set = folder.appending(path: "shortcut.\(name).imageset", directoryHint: .isDirectory), glyph = glyphs.first { $0.name == name }!
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        for scale in [2, 3] { write(template(glyph, scale: CGFloat(scale)), to: set.appending(path: "\(name)@\(scale)x.png")) }
        let images = [2, 3].map { #"{"filename":"\#(name)@\#($0)x.png","idiom":"universal","scale":"\#($0)x"}"# }.joined(separator: ",")
        try #"{"images":[\#(images)],"info":{"author":"xcode","version":1},"properties":{"template-rendering-intent":"template"}}"#
            .write(to: set.appending(path: "Contents.json"), atomically: true, encoding: .utf8)
    }
}
print("glyphs: \(glyphs.count)")
if let flag = arguments.firstIndex(of: "--preview"), arguments.count > flag + 1 {
    let dir = URL(filePath: arguments[flag + 1], directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    write(sheet(dark: false), to: dir.appending(path: "glyphs.png"))
    write(sheet(dark: true), to: dir.appending(path: "glyphs-dark.png"))
    write(smallSizes(), to: dir.appending(path: "small.png"))
    for page in 0..<(glyphs.count + 7) / 8 {
        write(closeUp(Array(glyphs[(page * 8)..<min(glyphs.count, page * 8 + 8)])), to: dir.appending(path: "page-\(page + 1).png"))
    }
}
