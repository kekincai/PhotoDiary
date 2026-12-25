import SealKit
import SwiftUI
import WidgetKit

// MARK: 小组件上的画面
//
// 只是普通的 SwiftUI 视图，不取数据、不认小组件的环境：入口（PhotoDiaryWidgets）把照片、日期和渲染模式交进来。
// 放在两边都编译的 WidgetShared 里，单元测试才画得出样张。
//
// 主屏的那年今日是一枚带附票的邮票：左边（大尺寸是上边）是照片，隔一排齿孔的附票上写字，邮戳骑在票边上。
// `mono` 是系统只认透明度的时候（主屏着色、透明图标，锁屏）：纸不能再是一块实底，改成描边，靠形状分清楚。

/// 一枚票连着一截附票：四边齿孔，中间一排孔（`gutter`）把两截隔开。
struct TabbedStamp: Shape {
    var radius: CGFloat = 2.4
    /// 那排孔离左边（`vertical` 时离上边）多远。
    let gutter: CGFloat
    var vertical = false

    nonisolated func path(in rect: CGRect) -> Path {
        let length = vertical ? rect.width : rect.height
        // 孔距和四边一样；两头正好是半个孔距，不和边上的孔咬在一起。
        let count = max(2, Int((length / (radius * 3.2)).rounded())), pitch = length / CGFloat(count), r = radius * 0.72
        var holes = Path()
        for i in 0..<count {
            let along = pitch * (CGFloat(i) + 0.5)
            let c = vertical ? CGPoint(x: rect.minX + along, y: rect.minY + gutter) : CGPoint(x: rect.minX + gutter, y: rect.minY + along)
            holes.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }
        return StampEdge(radius: radius).path(in: rect).subtracting(holes)
    }
}

/// 票上的几样东西各在哪，都按小组件的大小算。
nonisolated struct MemoryStampLayout: Equatable {
    static let hole: CGFloat = 2.4
    /// 照片离齿孔的底 6 点。
    static let margin = hole + 6
    /// 小组件的圆角有二十几点：票往里收这么多，方的票角才不会被裁掉。
    static let desk: CGFloat = 9

    let stamp: CGSize
    let gutter: CGFloat
    let photo: CGRect
    let tab: CGRect

    /// `scene`：票面是那幅画，不是照片。画近乎方的，大尺寸上给它高一点，鸟居才不会被裁掉；字只有一行，附票矮了也够。
    init(widget: CGSize, large: Bool, scene: Bool = false) {
        stamp = CGSize(width: max(widget.width - Self.desk * 2, 1), height: max(widget.height - Self.desk * 2, 1))
        let m = Self.margin
        if large {
            gutter = (stamp.height * (scene ? 0.70 : 0.52)).rounded()
            photo = CGRect(x: m, y: m, width: stamp.width - m * 2, height: gutter - m - 6)
            tab = CGRect(x: m, y: gutter + 6, width: stamp.width - m * 2, height: stamp.height - gutter - m - 6)
        } else {
            gutter = (stamp.width * 0.485).rounded()
            photo = CGRect(x: m, y: m, width: gutter - m - 6, height: stamp.height - m * 2)
            tab = CGRect(x: gutter + 6, y: m, width: stamp.width - gutter - m - 6, height: stamp.height - m * 2)
        }
    }

    /// 邮戳骑着照片和附票之间的齿孔：一多半在照片上，日期读得出来。
    func postmark(large: Bool) -> CGPoint {
        large ? CGPoint(x: photo.maxX - 40, y: gutter - 21) : CGPoint(x: gutter - 21, y: photo.maxY - 30)
    }
}

/// 主屏中、大尺寸的那年今日。没有往年的日记时，票面是图标那幅清晨的画：今天写过了，太阳升到位；还没写，刚从山后露头。
struct MemoryStamp: View {
    enum Face: Equatable {
        case memory(WidgetMemory, years: Int)
        case empty(wroteToday: Bool)
    }

    let face: Face
    /// 小组件显示的那一天。
    let day: DayStamp
    var photo: UIImage?
    var large = false
    var mono = false
    @Environment(\.displayScale) private var displayScale
    @ScaledMetric(relativeTo: .subheadline) private var type: CGFloat = 1

    private var isEmpty: Bool { if case .empty = face { true } else { false } }

    var body: some View {
        GeometryReader { proxy in
            let layout = MemoryStampLayout(widget: proxy.size, large: large, scene: isEmpty)
            ZStack(alignment: .topLeading) {
                paper(layout)
                if case .memory(let memory, _) = face { postmark(memory, at: layout.postmark(large: large)).foregroundStyle(paperInk) }
                picture(layout)
                tab(layout)
            }
            .frame(width: layout.stamp.width, height: layout.stamp.height, alignment: .topLeading)
            .offset(x: MemoryStampLayout.desk, y: MemoryStampLayout.desk)
        }
    }

    // MARK: 纸

    private var paperInk: Color { mono ? .white.opacity(0.75) : Color.ink.opacity(0.68) }

    @ViewBuilder private func paper(_ layout: MemoryStampLayout) -> some View {
        let shape = TabbedStamp(radius: MemoryStampLayout.hole, gutter: layout.gutter, vertical: large)
        if mono {
            shape.fill(.white.opacity(0.10)).overlay { shape.stroke(.white.opacity(0.55), lineWidth: 0.75) }
        } else {
            // 纸的侧面：同一张纸往右下错开一像素，垫在底下。
            shape.fill(Color.rimSide).offset(x: 1 / displayScale, y: 1 / displayScale)
                .shadow(color: .black.opacity(0.16), radius: 2.5, y: 1.5)
            shape.fill(Color.paperCard).overlay { shape.stroke(Color.rim, lineWidth: 0.5) }
        }
    }

    // MARK: 照片

    private func picture(_ layout: MemoryStampLayout) -> some View {
        let frame = layout.photo, center = layout.postmark(large: large)
        return ZStack {
            switch face {
            case .memory:
                if let photo {
                    Image(uiImage: photo).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill()
                } else {
                    // 照片还没缩好、在 iCloud 上：一张空相纸，不是一块黑。
                    ZStack {
                        mono ? Color.white.opacity(0.12) : Color.tile
                        Image("glyph.empty.photo")
                            .font(.system(size: 34, weight: .medium))
                            .symbolRenderingMode(mono ? .monochrome : .palette)
                            .foregroundStyle(mono ? .white : Color.ink, Color.glyphTone, Color.sun)
                    }
                }
            case .empty(let wrote) where mono:
                LineScene(wrote: wrote)
            case .empty(let wrote):
                if let scene = SceneImage.morning(size: frame.size, scale: displayScale, rise: wrote ? 1 : 0.36, day: day) {
                    Image(decorative: scene, scale: displayScale).resizable().widgetAccentedRenderingMode(.desaturated)
                }
            }
        }
        .frame(width: frame.width, height: frame.height)
        .overlay {
            // 压在照片上的那一块邮戳：亮的地方用墨，暗的地方用白。
            if case .memory(let memory, _) = face, !mono {
                postmark(memory, at: CGPoint(x: center.x - frame.minX, y: center.y - frame.minY))
                    .foregroundStyle(photo == nil ? paperInk : brightUnderMark(layout) ? Color(red: 0.08, green: 0.14, blue: 0.23).opacity(0.72) : .white.opacity(0.94))
                    // 照片上一块亮一块暗，白的戳印过去会断：垫一点影子。
                    .shadow(color: brightUnderMark(layout) ? .clear : .black.opacity(0.55), radius: 1.5)
            }
        }
        .clipShape(.rect(cornerRadius: 2))
        .mask {
            // 着色时邮戳和照片会混成一个颜色：照片在戳的位置挖开一圈，戳盖在底下的纸上，照样读得出。
            Path { path in
                path.addRect(CGRect(origin: .zero, size: frame.size))
                guard mono, case .memory = face else { return }
                let r = Postmark.diameter / 2 + 2
                path.addEllipse(in: CGRect(x: center.x - frame.minX - r, y: center.y - frame.minY - r, width: r * 2, height: r * 2))
            }
            .fill(style: FillStyle(eoFill: true))
        }
        .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(mono ? .white.opacity(0.35) : Color.photoRim, lineWidth: 0.5) }
        .offset(x: frame.minX, y: frame.minY)
    }

    private func postmark(_ memory: WidgetMemory, at center: CGPoint) -> some View {
        let year = String(memory.day.year)
        return Postmark(place: memory.place ?? year, date: DiaryDates.postmark(memory.day.date), year: year)
            .position(center)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 邮戳压着的那块照片亮不亮。照片按铺满裁过，先换算回原图里的比例。
    private func brightUnderMark(_ layout: MemoryStampLayout) -> Bool {
        guard let photo, photo.size.width > 0, photo.size.height > 0 else { return true }
        let frame = layout.photo, center = layout.postmark(large: large), r = Postmark.diameter / 2
        let k = max(frame.width / photo.size.width, frame.height / photo.size.height)
        let drawn = CGSize(width: photo.size.width * k, height: photo.size.height * k)
        let origin = CGPoint(x: frame.midX - drawn.width / 2, y: frame.midY - drawn.height / 2)
        let mark = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2).intersection(frame)
        guard !mark.isEmpty else { return true }
        return Postmark.isBright(photo, in: CGRect(x: (mark.minX - origin.x) / drawn.width, y: (mark.minY - origin.y) / drawn.height,
                                                   width: mark.width / drawn.width, height: mark.height / drawn.height))
    }

    // MARK: 附票

    private func tab(_ layout: MemoryStampLayout) -> some View {
        let frame = layout.tab, inset = CGSize(width: large ? 10 : 7, height: large ? 7 : 5), gap: CGFloat = large ? 5 : 2
        // 附票就这么大：大字号跟到 1.3 倍为止，再大一行只剩几个字。
        let size = (large ? 16 : 13) * min(type, 1.3), pitch = (size * (large ? 1.45 : 1.35) * 2).rounded() / 2
        let footed = !(large && isEmpty), (title, text) = words
        let room = frame.height - inset.height * 2 - gap - (footed ? SmallSun.size + gap : 0)
        let fit = NoteFit.choose(room: room, width: frame.width - inset.width * 2, title: title, text: text, size: size, pitch: pitch,
                                 digits: large ? (30, 24) : (25, 18))
        return VStack(alignment: .leading, spacing: gap) {
            HStack(alignment: .top, spacing: 4) {
                heading(fit.digits)
                if !footed {
                    Spacer(minLength: 0)
                    sun
                }
            }
            .frame(height: NoteFit.heading(fit.digits), alignment: .leading)
            RuledNote(title: title, text: text, size: size, pitch: pitch, fit: fit, mono: mono)
            if footed { foot }
        }
        .padding(.horizontal, inset.width)
        .padding(.vertical, inset.height)
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .overlay {
            // 附票上印的一道细框。
            RoundedRectangle(cornerRadius: 2).strokeBorder(mono ? Color.white.opacity(0.28) : Color.glyphTone.opacity(0.45), lineWidth: 0.75)
        }
        .offset(x: frame.minX, y: frame.minY)
    }

    /// 标题和正文。只有正文没有标题的，第一行就是全部。
    private var words: (title: String, text: String) {
        guard case .memory(let memory, _) = face else { return (String(localized: "往年的今天还没有日记", bundle: .app, locale: .app), "") }
        let head = memory.title.isEmpty ? memory.preview : memory.title
        return (head, memory.preview == head ? "" : memory.preview.replacing(/\s*\n\s*/, with: " "))
    }

    /// 票有面值，这枚的面值是几年：数字放大。空的那枚印的是今天的日期。
    private func heading(_ digits: CGFloat) -> some View {
        let text = switch face {
        case .memory(_, let years): String(localized: "\(years) 年前的今天", bundle: .app, locale: .app)
        case .empty: DiaryDates.postmark(day.date)
        }
        return Text(Self.denomination(text, digits: digits, rest: large ? 13 : 11.5))
            .foregroundStyle(mono ? .white : Color.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .widgetAccentable()
    }

    /// 数字用大号圆体，后面的字小一号，同一条基线。
    static func denomination(_ text: String, digits: CGFloat, rest: CGFloat) -> AttributedString {
        var out = AttributedString()
        for character in text {
            let number = character.isNumber || character == "."
            var piece = AttributedString(String(character))
            piece.font = .system(size: number ? digits : rest, weight: number ? .heavy : .semibold, design: .rounded)
            out += piece
        }
        return out
    }

    /// 附票的最下面：地点，和一枚小日——那天写了。空的那枚今天写过才有日，没写是一圈等着盖的点。
    private var foot: some View {
        HStack(spacing: 4) {
            if case .memory(let memory, _) = face, let place = memory.place {
                Image("glyph.place").font(.system(size: 11, weight: .semibold))
                Text(verbatim: place).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            Spacer(minLength: 0)
            sun
        }
        .foregroundStyle(mono ? .white.opacity(0.7) : Color.meta)
        .frame(height: SmallSun.size)
    }
}

extension MemoryStamp {
    private var sun: some View { SmallSun(filled: face != .empty(wroteToday: false), mono: mono) }
}

private extension Color {
    /// 纸的侧面。
    static let rimSide = Color.ink.opacity(0.35)
}

/// 16 点的小日。`filled` 为假是还没盖的印位：一圈点。
struct SmallSun: View {
    static let size: CGFloat = 16
    var filled = true
    var mono = false

    var body: some View {
        Group {
            if filled {
                Circle().fill(mono ? Color.white : Color.sun)
            } else {
                BeadRing(beads: 12, bead: 0.09).foregroundStyle(mono ? Color.white.opacity(0.6) : Color.meta)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .widgetAccentable()
    }
}

/// 一圈联珠，和原印的印边是同一样东西：还没盖印的位置，或印外面的一道边。大小都是占边长的比例。
struct BeadRing: View {
    let beads: Int
    /// 一颗珠子的直径。
    let bead: CGFloat

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height), d = side * bead, r = (side - d) / 2
            var path = Path()
            for i in 0..<beads {
                let a = CGFloat(i) / CGFloat(beads) * 2 * .pi
                path.addEllipse(in: CGRect(x: size.width / 2 + cos(a) * r - d / 2, y: size.height / 2 + sin(a) * r - d / 2, width: d, height: d))
            }
            context.fill(path, with: .foreground)
        }
    }
}

/// 附票上的字怎么排：标题最多两行，正文至少两行（本来就短的有几行算几行）。
/// 放不下时先把面值的数字缩小一档，还不行标题截成一行。没有正文的，标题有几行写几行。
nonisolated struct NoteFit: Equatable {
    /// 面值数字的字号。
    let digits: CGFloat
    let titleLines: Int
    /// 一共几道格子。
    let lines: Int

    /// 面值那一行多高。
    static func heading(_ digits: CGFloat) -> CGFloat { UIFont.systemFont(ofSize: digits, weight: .heavy).lineHeight }

    /// `title`、`text` 是各自放开写要几行，`room` 是面值加横格一共多高。
    static func choose(room: CGFloat, pitch: CGFloat, title: Int, text: Int, digits: (large: CGFloat, small: CGFloat)) -> NoteFit {
        func lines(_ digits: CGFloat) -> Int { max(1, Int(((room - heading(digits)) / pitch).rounded(.down))) }
        let small = lines(digits.small)
        guard text > 0 else {
            let big = lines(digits.large)
            return big >= title ? NoteFit(digits: digits.large, titleLines: big, lines: big) : NoteFit(digits: digits.small, titleLines: small, lines: small)
        }
        let head = min(title, 2), need = head + min(text, 2)
        if lines(digits.large) >= need { return NoteFit(digits: digits.large, titleLines: head, lines: lines(digits.large)) }
        return NoteFit(digits: digits.small, titleLines: small >= need ? head : 1, lines: small)
    }

    static func choose(room: CGFloat, width: CGFloat, title: String, text: String, size: CGFloat, pitch: CGFloat, digits: (large: CGFloat, small: CGFloat)) -> NoteFit {
        choose(room: room, pitch: pitch, title: count(title, .systemFont(ofSize: size, weight: .semibold), width),
               text: count(text, .systemFont(ofSize: size - 1.5), width), digits: digits)
    }

    private static func count(_ text: String, _ font: UIFont, _ width: CGFloat) -> Int {
        guard !text.isEmpty else { return 0 }
        let box = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                  attributes: [.font: font], context: nil)
        return max(1, Int((box.height / font.lineHeight).rounded()))
    }
}

/// 写在横格上的几行：标题重一点，后面接着正文。
struct RuledNote: View {
    let title: String
    let text: String
    let size: CGFloat
    /// 格子多高。
    let pitch: CGFloat
    let fit: NoteFit
    var mono = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            GeometryReader { proxy in
                Path { path in
                    for i in 1...fit.lines {
                        path.move(to: CGPoint(x: 0, y: CGFloat(i) * pitch - 0.5))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: CGFloat(i) * pitch - 0.5))
                    }
                }
                .stroke(mono ? Color.white.opacity(0.22) : Color.hairline, lineWidth: 0.75)
            }
            // 标题先占行，正文写剩下的格子；一行都不剩就不写，标题后面不留省略号。
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title)
                    .font(.system(size: size, weight: .semibold))
                    .lineHeight(.exact(points: pitch))
                    .foregroundStyle(mono ? .white : Color.ink)
                    .lineLimit(fit.titleLines)
                    .fixedSize(horizontal: false, vertical: true)
                if !text.isEmpty, fit.lines > fit.titleLines {
                    Text(verbatim: text)
                        .font(.system(size: size - 1.5))
                        .lineHeight(.exact(points: pitch))
                        .foregroundStyle(mono ? .white.opacity(0.8) : Color.inkSecondary)
                        // 按格子数写，不让它按剩下的高度自己算：差零点几点就会少写一行。
                        .lineLimit(fit.lines - fit.titleLines)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .frame(height: CGFloat(fit.lines) * pitch)
            .clipped()
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// 空票那幅画的描边版，给着色、单色模式：山、云、岸都只是轮廓，太阳是画里唯一一块实的圆；
/// 今天还没写，同一个位置是一圈等着盖的联珠。取景和 `SceneImage` 一样，形状的坐标跟着 `StampScene`。
struct LineScene: View {
    /// 今天写过了，太阳在天上。
    let wrote: Bool

    var body: some View {
        GeometryReader { proxy in
            let side = max(proxy.size.width, proxy.size.height), y = min(0, max(proxy.size.height - side, -side * SceneImage.top))
            let window = CGRect(x: (proxy.size.width - side) * 0.62, y: y, width: side, height: side)
            let sun = StampScene.sunDiameter * side
            Canvas { context, _ in Self.draw(&context, window) }
            Group {
                if wrote { Circle().fill(.white) } else { BeadRing(beads: 16, bead: 0.10).foregroundStyle(.white) }
            }
            .frame(width: sun, height: sun)
            .position(x: window.minX + StampScene.sunCenter.x * side, y: window.minY + StampScene.sunCenter.y * side)
            .widgetAccentable()
        }
    }

    private static func draw(_ context: inout GraphicsContext, _ window: CGRect) {
        let S = window.width, thin = max(0.75, S * 0.006), bold = max(1.25, S * 0.011)
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: window.minX + x * S, y: window.minY + y * S) }
        func line(_ points: [(CGFloat, CGFloat)]) -> Path { Path { $0.addLines(points.map { P($0.0, $0.1) }) } }
        let round = { (w: CGFloat) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }
        context.drawLayer { layer in
            func ink(_ alpha: CGFloat) -> GraphicsContext.Shading { .color(.white.opacity(alpha)) }
            /// 前面的东西挡住后面的线：先挖空，再描边。
            func outline(_ path: Path, _ alpha: CGFloat, _ width: CGFloat) {
                layer.blendMode = .destinationOut
                layer.fill(path, with: .color(.black))
                layer.blendMode = .normal
                layer.stroke(path, with: ink(alpha), style: round(width))
            }
            // 飞鸟。
            for (x, y, w) in [(0.20, 0.320, 0.034), (0.265, 0.288, 0.026), (0.150, 0.275, 0.022)] as [(CGFloat, CGFloat, CGFloat)] {
                layer.stroke(Path { path in
                    path.move(to: P(x - w, y - w * 0.35))
                    path.addQuadCurve(to: P(x, y), control: P(x - w * 0.4, y - w * 0.75))
                    path.addQuadCurve(to: P(x + w, y - w * 0.35), control: P(x + w * 0.4, y - w * 0.75))
                }, with: ink(0.6), style: round(thin))
            }
            // 山：轮廓最重，里面是雪线和之字形的登山道。
            let mountain = Path { path in
                path.move(to: P(-0.08, 0.78))
                path.addCurve(to: P(0.445, 0.345), control1: P(0.20, 0.72), control2: P(0.36, 0.46))
                path.addQuadCurve(to: P(0.510, 0.342), control: P(0.470, 0.322))
                path.addQuadCurve(to: P(0.575, 0.345), control: P(0.552, 0.322))
                path.addCurve(to: P(1.10, 0.78), control1: P(0.66, 0.46), control2: P(0.82, 0.72))
            }
            layer.drawLayer { inner in
                inner.clip(to: mountain)
                inner.stroke(line([(0.700, 0.475), (0.650, 0.430), (0.628, 0.500), (0.588, 0.440), (0.560, 0.520), (0.528, 0.452), (0.502, 0.540),
                                   (0.470, 0.455), (0.440, 0.512), (0.410, 0.440), (0.380, 0.495), (0.350, 0.435), (0.300, 0.480)]), with: ink(0.75), style: round(thin))
                inner.stroke(line([(0.330, 0.700), (0.455, 0.655), (0.375, 0.615), (0.475, 0.580), (0.410, 0.548), (0.488, 0.522)]), with: ink(0.45), style: round(thin))
            }
            layer.stroke(mountain, with: ink(0.95), style: round(bold))
            // 云：平底，上面鼓起几团。
            for (x, base, w, puffs) in [(0.170, 0.555, 0.240, [(0.20, 0.10), (0.40, 0.17), (0.62, 0.13), (0.80, 0.085)]),
                                        (0.640, 0.535, 0.175, [(0.24, 0.10), (0.48, 0.16), (0.72, 0.11)])] as [(CGFloat, CGFloat, CGFloat, [(CGFloat, CGFloat)])] {
                let height = w * 0.16, origin = P(x, base - height)
                var cloud = Path(roundedRect: CGRect(origin: origin, size: CGSize(width: w * S, height: height * S)), cornerRadius: height * S / 2)
                for (at, radius) in puffs {
                    let r = radius * w
                    let c = P(x + at * w, base - height * 0.55)
                    let puff = Path(ellipseIn: CGRect(x: c.x - r * S, y: c.y - r * S, width: r * S * 2, height: r * S * 2))
                        .intersection(Path(CGRect(x: c.x - S, y: c.y - S, width: S * 2, height: S + height * 0.55 * S)))
                    cloud = cloud.union(puff)
                }
                outline(cloud, 0.8, thin)
            }
            // 远岸，往下是湖。
            let bank = Path { path in
                path.move(to: P(-0.02, 1.02))
                path.addLine(to: P(-0.02, 0.735))
                path.addCurve(to: P(0.24, 0.735), control1: P(0.08, 0.735), control2: P(0.12, 0.735))
                path.addCurve(to: P(0.60, 0.750), control1: P(0.36, 0.735), control2: P(0.42, 0.800))
                path.addCurve(to: P(1.02, 0.745), control1: P(0.76, 0.710), control2: P(0.84, 0.800))
                path.addLine(to: P(1.02, 1.02))
                path.closeSubpath()
            }
            outline(bank, 0.6, thin)
            for (x, y, w) in [(0.40, 0.832, 0.11), (0.72, 0.836, 0.13), (0.43, 0.866, 0.07), (0.74, 0.872, 0.08), (0.46, 0.925, 0.06), (0.71, 0.918, 0.07)] as [(CGFloat, CGFloat, CGFloat)] {
                layer.stroke(line([(x, y), (x + w, y)]), with: ink(0.45), style: round(thin))
            }
            // 鸟居。
            let cx: CGFloat = 0.610, ground: CGFloat = 0.905, h: CGFloat = 0.165, w = h * 0.86
            layer.stroke(line([(cx - w * 0.36, ground), (cx - w * 0.305, ground - h * 0.86)]), with: ink(0.95), lineWidth: bold)
            layer.stroke(line([(cx + w * 0.36, ground), (cx + w * 0.305, ground - h * 0.86)]), with: ink(0.95), lineWidth: bold)
            layer.stroke(line([(cx - w * 0.47, ground - h * 0.61), (cx + w * 0.47, ground - h * 0.61)]), with: ink(0.95), lineWidth: bold * 0.8)
            layer.stroke(Path { path in
                path.move(to: P(cx - w * 0.60, ground - h * 0.96))
                path.addQuadCurve(to: P(cx + w * 0.60, ground - h * 0.96), control: P(cx, ground - h * 0.84))
            }, with: ink(0.95), lineWidth: bold * 1.4)
            // 近处的山坡。
            outline(Path { path in
                path.move(to: P(-0.02, 1.02))
                path.addLine(to: P(-0.02, 0.935))
                path.addLine(to: P(0.30, 0.820))
                path.addCurve(to: P(0.47, 1.02), control1: P(0.39, 0.790), control2: P(0.42, 0.90))
                path.closeSubpath()
            }, 0.6, thin)
        }
    }
}

/// 票面那幅画画成一张图：小组件着色时系统只会处理 `Image`，`Canvas` 会变成一块实色。
nonisolated enum SceneImage {
    /// 从画的多高往下露：太阳升到位也不被裁掉。
    static let top: CGFloat = 0.215

    /// 清晨的样子；两个人在登山道上的位置、飘的樱和雪跟着那一天。
    static func morning(size: CGSize, scale: CGFloat, rise: CGFloat, day: DayStamp) -> CGImage? {
        let w = Int(size.width * scale), h = Int(size.height * scale)
        guard w > 0, h > 0, let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: MarkPalette.space,
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        cg.translateBy(x: 0, y: CGFloat(h))
        cg.scaleBy(x: 1, y: -1)
        // 画是方的，铺满；扁的时候先裁天，最多裁到山顶上面一点，再裁水面。
        let calendar = Calendar.diary
        let ordinal = calendar.ordinality(of: .day, in: .year, for: day.date) ?? 1
        let side = CGFloat(max(w, h)), y = min(0, max(CGFloat(h) - side, -side * SceneImage.top))
        let window = CGRect(x: (CGFloat(w) - side) * 0.62, y: y, width: side, height: side)
        StampScene.draw(in: cg, window: window, unit: side / 0.76, look: .day,
                        live: StampScene.Live(rise: rise, sun: nil, vermilion: MarkPalette.rgb(MarkPalette.light.vermilion), climb: CGFloat(ordinal - 1) / 365,
                                              night: false, drift: StampScene.Drift(year: day.year, month: day.month, day: day.day)))
        return cg.makeImage()
    }
}

// MARK: 锁屏圆形：写日记

/// 一枚圆印的位置：没写时是一圈联珠围着短册和笔，写过了盖成今天的日期印。两种样子只靠形状就分得开。
struct WriteTodayMark: View {
    let day: Int
    let wrote: Bool
    var mono = true

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                BeadRing(beads: 30, bead: 0.042)
                    .foregroundStyle(mono ? Color.white.opacity(wrote ? 0.9 : 0.6) : wrote ? Color.sun : Color.meta)
                    .padding(side * 0.05)
                if wrote {
                    seal(side * 0.70)
                } else {
                    Image("glyph.write")
                        .font(.system(size: side * 0.42, weight: .semibold))
                        .symbolRenderingMode(.monochrome)
                        .foregroundStyle(mono ? .white : Color.ink)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .widgetAccentable()
        }
    }

    /// 锁屏按明暗着色，黑的会沉下去看不见：单色时拿印当蒙版，填成白的，数字是透的。
    @ViewBuilder private func seal(_ width: CGFloat) -> some View {
        let seal = DateSeal("\(day)", width: width, style: SealInk.Style(tone: mono ? .tinted : .light))
        if mono { Color.white.frame(width: width, height: width).mask { seal } } else { seal }
    }
}
