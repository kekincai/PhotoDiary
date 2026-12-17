import SwiftUI

/// 开屏只读一次当前日期，避免动画跨月或系统时间变化时跳字。
struct LaunchMonths {
    static let defaultStart = 199609
    let first: String
    let current: String

    init(start: Int = UserDefaults.standard.integer(forKey: "launchStartMonth"), now: Date = .now) {
        let valid = (100001...999912).contains(start) && (1...12).contains(start % 100)
        let key = valid ? start : Self.defaultStart
        let month = DayStamp(year: key / 100, month: key % 100, day: 1)
        first = DiaryDates.yearMonth(month?.date ?? now)
        current = DiaryDates.yearMonth(now)
    }
}

/// 两代人的花火大会。日常启动直接从当下的河岸进入日记。
struct LaunchSplash: View {
    let ready: Bool
    let onFinish: () -> Void
    static private(set) var finished = false
    private static let holdForDebugging = ProcessInfo.processInfo.arguments.contains("-holdSplash")
    private static let seenKey = "launch.seal.storySeen"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var months = LaunchMonths()
    @State private var started = false
    @State private var introDone = false
    @State private var exit: CGFloat = 0
    @State private var time: CGFloat = 0
    @State private var short = !Self.holdForDebugging && UserDefaults.standard.bool(forKey: Self.seenKey)

    private var simple: Bool { reduceMotion || voiceOver || PhotoDiaryApp.isUITesting }
    private var palette: MarkPalette { colorScheme == .dark ? .dark : .light }

    var body: some View {
        ZStack {
            palette.background
            if !simple {
                Image("LaunchMark").accessibilityHidden(true)
            }
            if simple {
                BrandMark(width: 80, palette: palette)
            } else {
                StoryFrame(time: introDone ? 4.07 : time, short: short, months: months)
                    .id(introDone)
            }
            if introDone && !ready {
                ProgressView().tint(Color.meta).frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 42)
            }
        }
        .ignoresSafeArea()
        .opacity(1 - exit)
        .contentShape(Rectangle())
        .onTapGesture { finishIntro() }
        .accessibilityHidden(true)
        .statusBarHidden(exit == 0)
        .onChange(of: simple, initial: true) {
            if simple { finishIntro() }
        }
        .onChange(of: scenePhase, initial: true) {
            guard !simple, scenePhase == .active, !started, !introDone else { return }
            started = true
            withAnimation(.linear(duration: short ? 1.02 : 4.07)) {
                time = 4.07
            } completion: {
                finishIntro()
            }
        }
        .task(id: ready && introDone && scenePhase == .active) {
            guard ready, introDone, scenePhase == .active, exit == 0 else { return }
            if Self.holdForDebugging { try? await Task.sleep(for: .seconds(6)) }
            guard !Task.isCancelled else { return }
            Self.finished = true
            withAnimation(.easeOut(duration: simple ? 0.12 : 0.23)) {
                exit = 1
            } completion: {
                onFinish()
            }
        }
    }

    private func finishIntro() {
        guard !introDone else { return }
        introDone = true
        if !simple && !Self.holdForDebugging && !short {
            UserDefaults.standard.set(true, forKey: Self.seenKey)
        }
    }
}

private struct StoryFrame: View, Animatable {
    var time: CGFloat
    let short: Bool
    let months: LaunchMonths

    var animatableData: CGFloat {
        get { time }
        set { time = newValue }
    }

    /// 首次从童年开始，日常启动保留拍照和收回日记的动作。
    private var t: CGFloat { short ? 2.18 + time * (4.07 - 2.18) / 4.07 : time }
    private func phase(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        let k = min(1, max(0, (t - a) / (b - a)))
        return k * k * (3 - 2 * k)
    }

    @Environment(\.colorScheme) private var colorScheme
    private var reveal: CGFloat { short ? phase(2.18, 2.48) : phase(0, 0.34) }
    private var change: CGFloat { phase(1.24, 1.95) }
    private var settle: CGFloat { short ? phase(2.24, 3.56) : phase(2.60, 3.54) }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let wide = size.width > size.height || (size.width >= 700 && size.width >= size.height * 0.9)
            let end = photoRect(size: size, wide: wide)
            let rect = wide ? end : CGRect(x: end.minX * settle, y: end.minY * settle,
                              width: size.width + (end.width - size.width) * settle,
                              height: size.height + (end.height - size.height) * settle)
            ZStack(alignment: .topLeading) {
                Color.canvas
                illustration(wide: wide)
                    .frame(width: rect.width, height: rect.height)
                    .clipped()
                    .position(x: rect.midX, y: rect.midY)
                if !short {
                    memory(wide: wide)
                        .frame(width: max(1, size.width - (wide ? end.width : 0) - 56), alignment: .leading)
                        .frame(height: wide ? size.height : size.height - min(94, size.height * 0.12),
                               alignment: wide ? .leading : .bottomLeading)
                        .padding(.leading, 28 + (wide ? end.width : 0))
                        .offset(y: 14 * (1 - phase(0.03, 0.54)))
                        .opacity(1 - phase(2.53, 2.91))
                }
                entry(size: size, photo: end, wide: wide)
                    .offset(y: 14 * (1 - settle))
                    .opacity(wide ? phase(2.78, 3.27) : phase(3.24, 3.60))
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .opacity(reveal)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private func photoRect(size: CGSize, wide: Bool) -> CGRect {
        if wide {
            return CGRect(x: 0, y: 0, width: min(size.width * 0.55, size.height * 1.10), height: size.height)
        }
        let height = min(size.height * 0.59, size.width * 1.25)
        let top = max(94, (size.height - height) * 0.42)
        return CGRect(x: 0, y: top, width: size.width, height: height)
    }

    private func illustration(wide: Bool) -> some View {
        Canvas { context, size in
            context.withCGContext { cg in
                RiverScene(cg: cg, size: size, time: t, dark: colorScheme == .dark).draw()
            }
        }
        .overlay {
            if !wide && !short {
                LinearGradient(colors: [.clear, Color.black.opacity(0.55)],
                               startPoint: UnitPoint(x: 0.5, y: 0.65), endPoint: .bottom)
                    .opacity(1 - settle)
            }
        }
    }

    private func memory(wide: Bool) -> some View {
        ZStack(alignment: .leading) {
            Text(verbatim: months.first)
                .offset(y: -14 * change)
                .opacity(1 - phase(1.25, 1.57))
            Text(verbatim: months.current)
                .offset(y: 14 * (1 - change))
                .opacity(phase(1.56, 1.96))
        }
        .font(.largeTitle.bold())
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.78)
        .foregroundStyle(wide ? Color.ink : Color.white)
        .shadow(color: .black.opacity(wide ? 0 : 0.25), radius: 5, y: 1)
    }

    /// 与日记首页的开篇共用画布、页边距和日期层级。
    private func entry(size: CGSize, photo: CGRect, wide: Bool) -> some View {
        let margin: CGFloat = wide ? 28 : Metrics.text
        let width = max(1, size.width - (wide ? photo.width : 0) - margin * 2)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("照片日记")
                    .font(.largeTitle.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Spacer(minLength: 0)
                BrandMark(width: 38)
            }
            .frame(height: 44)
            .padding(.bottom, wide ? 36 : photo.height + 36)
            Text(verbatim: months.current)
                .font(.footnote)
                .foregroundStyle(Color.meta)
        }
        .foregroundStyle(Color.ink)
        .frame(width: width, alignment: .leading)
        .frame(height: wide ? size.height : nil, alignment: .center)
        .offset(x: wide ? photo.maxX + margin : margin, y: wide ? 0 : photo.minY - 62)
    }
}

/// 远景和人物分开排布，让画幅收回日记页时，烟花、桥和肩头仍然可见。
private struct RiverScene {
    let cg: CGContext
    let size: CGSize
    let time: CGFloat
    let dark: Bool

    private let ink: UInt32 = 0x16283B
    private let blue: UInt32 = 0x30577A
    private let paper: UInt32 = 0xFAF8F4
    private let red: UInt32 = 0xE4412E
    private let gold: UInt32 = 0xECA260
    private var scale: CGFloat { min(size.width / 600, size.height / 750) }
    private var height: CGFloat { size.height / scale }
    private var left: CGFloat { 300 - size.width / (2 * scale) }
    private var right: CGFloat { 600 - left }
    private var turning: CGFloat { phase(1.24, 1.95) }

    private typealias Point = (CGFloat, CGFloat)

    private func phase(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        let t = min(1, max(0, (time - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    private func layer(_ opacity: CGFloat = 1, _ draw: () -> Void) {
        guard opacity > 0 else { return }
        cg.saveGState()
        if opacity < 1 {
            cg.setAlpha(opacity)
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        draw()
        if opacity < 1 { cg.endTransparencyLayer() }
        cg.restoreGState()
    }

    private func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: UInt32) {
        cg.setFillColor(MarkPalette.rgb(color))
        cg.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UInt32) {
        cg.setFillColor(MarkPalette.rgb(color))
        cg.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    private func path(_ points: [Point], _ color: UInt32, _ stroke: CGFloat = 0) {
        cg.beginPath()
        for (i, p) in points.enumerated() {
            let pt = CGPoint(x: p.0, y: p.1)
            if i == 0 { cg.move(to: pt) } else { cg.addLine(to: pt) }
        }
        if stroke > 0 {
            cg.setStrokeColor(MarkPalette.rgb(color))
            cg.setLineWidth(stroke)
            cg.strokePath()
        } else {
            cg.setFillColor(MarkPalette.rgb(color))
            cg.fillPath()
        }
    }

    private func curve(_ start: Point, _ control: Point, _ end: Point, _ color: UInt32, _ width: CGFloat) {
        cg.move(to: CGPoint(x: start.0, y: start.1))
        cg.addQuadCurve(to: CGPoint(x: end.0, y: end.1), control: CGPoint(x: control.0, y: control.1))
        cg.setStrokeColor(MarkPalette.rgb(color))
        cg.setLineWidth(width)
        cg.strokePath()
    }

    func draw() {
        guard scale > 0 else { return }
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.scaleBy(x: scale, y: scale)
        cg.translateBy(x: -left, y: 0)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        box(left, 0, right - left, height, dark ? 0x14233C : paper)

        let horizon = height * 0.602
        let radius = min(244, height * 0.255)
        let y = height * 0.287
        let drift = min(time, 3.03) * 9
        let cool: UInt32 = dark ? 0x8ACDE1 : 0x608CB4
        let spark: UInt32 = dark ? 0xFFA577 : 0xEF5C42
        burst(340 - drift, y, radius, age: time - 0.22, color: spark)
        burst(58, horizon - 128, 119, age: time - 0.34, color: cool)
        burst(520, horizon - 92, 125, age: time - 1.35, color: gold)
        // 快门闭合后保留最后一次绽放。
        burst(302, y, radius * 0.97, age: min(time, 2.92) - 1.93, color: spark)
        burst(22, horizon - 104, 132, age: min(time, 2.92) - 2.24, color: cool)
        river(horizon)
        let k = min(1.13, height / 995)
        layer {
            cg.translateBy(x: 245 - turning * 99, y: height * 0.695)
            cg.scaleBy(x: k, y: k)
            family()
        }
        let enter = phase(1.56, 2.26)
        layer(enter) {
            cg.translateBy(x: 494 + 178 * (1 - enter), y: height * 0.710)
            let factor = min(1.05, height / 932)
            cg.scaleBy(x: factor, y: factor)
            photographer()
        }
        let flash = phase(2.87, 2.95) * (1 - phase(2.95, 3.13))
        layer(flash * 0.31) { box(left, 0, right - left, height, paper) }
    }

    /// 三圈花火各有不同的速度和尾迹。外圈先散开，火星随时间下落。
    private func burst(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, age: CGFloat, color: UInt32) {
        guard age > -0.35, age < 1.93 else { return }
        if age < 0 {
            let h = y + 1.3 * radius * pow(age / 0.35, 2)
            path([(x, h + 40), (x, h)], color, 3)
            disc(x, h, 6, color)
            return
        }
        layer(min(1, (1.93 - age) * 1.65)) {
            let progress = 1 - exp(-3.9 * age)
            let distance = max(0, age - 0.54)
            let r = (1 - exp(-3.1 * distance)) * 0.84
            let drop = radius * age * age * 0.099
            disc(x, y, radius * 0.028 * progress, color)
            for ring in 0...2 {
                let n = (radius > 150 ? 52 : 36) - ring * 8
                let tint = ring == 1 ? gold : color
                let reach = radius * (1 - CGFloat(ring) * 0.29)
                for i in 0..<n {
                    let angle = CGFloat(i) * (2 * .pi / CGFloat(n)) + CGFloat(ring) * 0.38
                    let size = reach * (i.isMultiple(of: 2) ? 1 : 0.91)
                    let a = cos(angle) * size, b = sin(angle) * size
                    let tip = (x + a * progress, y + b * progress + drop)
                    let tail = max(r, progress * 0.66)
                    let weight = radius / 105
                    curve((x + a * tail, y + b * tail + drop * 0.52),
                          (x + a * progress, y + b * progress + drop * 0.32), tip, tint, weight)
                    disc(tip.0, tip.1, weight * 1.6, tint)
                    if i.isMultiple(of: 2) {
                        disc(x + a * 0.54 * progress, y + b * 0.64 * progress + drop * 0.44, weight, tint)
                    }
                }
            }
        }
    }

    private func river(_ y: CGFloat) {
        let mist: UInt32 = dark ? 0x273A53 : 0xDFE6E7
        let far: UInt32 = dark ? 0x344F6A : 0xB7CCD4
        let bank: UInt32 = dark ? 0x547499 : 0x7898AB
        let span = right - left
        let drift = min(time, 3.0) * 11
        for i in 0...1 {
            let offset = CGFloat(i) * 53
            let color = i == 0 ? mist : far
            cg.move(to: CGPoint(x: left - 5, y: y))
            cg.addLine(to: CGPoint(x: left - 5, y: y - 100 + offset))
            cg.addCurve(to: CGPoint(x: right + 5, y: y - 124 + offset),
                        control1: CGPoint(x: 104 - drift, y: y - 218 + 3 * offset),
                        control2: CGPoint(x: 254 + drift, y: y + 112 - 2 * offset))
            cg.addLine(to: CGPoint(x: right + 5, y: y))
            cg.setFillColor(MarkPalette.rgb(color))
            cg.fillPath()
        }
        // 第二个夏天，河对岸多了晴空塔。
        layer(turning) {
            let top = y - 116 - 59 * turning
            path([(371, y), (399, top), (406, top), (434, y)], bank)
            path([(402, top), (402, top - 58)], bank, 4)
            disc(402, top - 60, 4, red)
            for h in [top, top + 28] {
                path([(385, h), (419, h), (413, h + 11), (391, h + 11)], bank)
                box(390, h + 2, 24, 2, paper)
            }
        }
        for i in 0...Int(span / 31) {
            let x = left + CGFloat(i) * 31
            let h = CGFloat((i * 47) % 63 + 19) * (0.8 + turning * 0.34)
            box(x, y - h, 32, h, bank)
            if i % 3 == 1 { box(x + 7, y - h - 10, 12, 11, bank) }
        }
        let depth = height - y
        box(left, y, span, depth, 0x446988)
        box(left, y + 0.28 * depth, span, 0.72 * depth, 0x294868)
        for i in 0..<76 {
            let u = CGFloat(i * 37 % 79) / 79
            let x = left + CGFloat(i * 137 % 83) * span / 83 + 11 * sin(53 * u + time * 3)
            box(x, y + depth * u, 9 + 46 * u, 2 + 3 * u, i % 5 == 0 ? gold : bank)
        }
        let rail = y - 4
        let origin = 255 - drift
        for i in -4...4 {
            let x = origin + CGFloat(i * 204)
            box(x - 8, rail, 16, 51, blue)
            curve((x, rail + 37), (x + 102, rail - 31), (x + 204, rail + 37), 0xB43C30, 11)
            path([(x, rail), (x, rail - 28)], blue, 5)
            disc(x, rail - 30, 6, gold)
        }
        box(left, rail - 13, span, 3, red)
        box(left, rail - 4, span, 10, red)
    }

    private func flower(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
        for i in 0..<5 {
            let a = CGFloat(i) * .pi * 0.4
            disc(x + radius * 0.57 * cos(a), y + radius * 0.57 * sin(a), radius * 0.5, red)
        }
        disc(x, y, radius * 0.25, 0xFFD280)
    }

    private func family() {
        let skin: UInt32 = 0xEDB088
        let sway = 0.06 * sin(4 * time)
        let lift = phase(0.21, 0.96) - 0.76 * turning + 0.58 * phase(1.8, 2.46)
        // 父亲的背影始终在同一层，两代女孩换了浴衣和发式。
        curve((-154, 680), (-166, 93), (-82, 68), ink, 109)
        path([(-167, 680), (-146, 58), (0, -21), (140, 62), (203, 680)], ink)
        curve((154, 680), (166, 93), (82, 68), ink, 109)
        path([(-117, 35), (-4, 99), (116, 36), (60, 38), (-3, 74), (-84, 24)], blue)
        layer {
            cg.translateBy(x: 0, y: -66)
            cg.rotate(by: sway)
            let robe: UInt32 = turning < 0.5 ? 0x6999AA : 0xE89A51
            let belt: UInt32 = turning < 0.5 ? red : 0xC2593D
            let child = turning >= 0.5
            // 宽袖和指尖。
            layer {
                cg.translateBy(x: 36, y: -103)
                cg.rotate(by: -0.85 * lift)
                path([(29, 3), (118, -3), (150, -14)], skin, 18)
                disc(150, -14, 14, skin)
                path([(152, -14), (181, -29)], skin, 10)
                path([(-4, -27), (93, -21), (86, 53), (35, 66), (-7, 43)], robe)
                path([(86, -20), (79, 51)], paper, 4)
            }
            path([(-36, -104), (-89, -25), (-134, 22)], skin, 18)
            path([(-45, -123), (-119, -20), (-91, 6), (-34, -53)], robe)
            path([(-56, -8), (-88, 24), (-99, 77)], skin, 28)
            path([(56, -8), (88, 24), (99, 77)], skin, 28)
            path([(-95, 27), (-55, -115), (0, -140), (53, -117), (97, 27)], robe)
            path([(-64, -9), (64, -9)], belt, 32)
            path([(-6, -13), (-54, -44), (-68, 11), (0, -6),
                  (55, 11), (50, -42)], belt)
            disc(0, -10, 13, 0xFFB681)
            path([(0, -119), (0, -152)], skin, 39)
            layer {
                cg.translateBy(x: 0, y: -180)
                cg.rotate(by: -lift * 0.19)
                disc(1, 4, 62, skin)
                disc(-4, -2, 63, ink)
                if child {
                    for side: CGFloat in [-1, 1] {
                        disc(54 * side, -41, 23, ink)
                        path([(47 * side, -38), (62 * side, -30), (68 * side, -13)], gold, 5)
                    }
                } else {
                    disc(-18, -60, 33, ink)
                    flower(42, -44, 27)
                }
            }
            path([(-31, -118), (4, -103), (32, -117)], paper, 6)
        }
        disc(1, 14, 64, skin)
        disc(-3, 1, 70, ink)
        layer(turning) {
            disc(-3, 1, 70, 0xD4DCE0)
            curve((-46, -42), (-27, -64), (8, -58), paper, 6)
        }
    }

    private func photographer() {
        let raise = phase(1.81, 2.69)
        let sleeve: UInt32 = 0x6395A9
        let skin: UInt32 = 0xEDB088
        path([(-137, 750), (-113, 93), (-25, 43), (85, 49), (157, 104), (209, 750)], sleeve)
        path([(-24, -11), (-21, 53), (21, 80), (60, 53), (47, -27)], skin)
        path([(-43, 51), (22, 93), (88, 52)], paper, 9)
        disc(4, -26, 87, skin)
        disc(13, -39, 91, ink)
        disc(1, -125, 47, ink)
        flower(61, -111, 36)
        let x: CGFloat = -179
        let y = 49 - raise * 169
        path([(-63, 143), (-113, 112), (x + 41, y + 64)], 0x356882, 62)
        path([(-86, 183), (-154, 134), (x - 35, y + 68)], sleeve, 61)
        for side: CGFloat in [-1, 1] {
            path([(x + 39 * side, y + 68), (x + 37 * side, y + 9)], skin, 21)
        }
        let phone = CGRect(x: x - 37, y: y - 65, width: 74, height: 137)
        cg.addPath(CGPath(roundedRect: phone, cornerWidth: 12, cornerHeight: 12, transform: nil))
        cg.setFillColor(MarkPalette.rgb(ink))
        cg.fillPath()
        box(x - 29, y - 52, 58, 98, paper)
        for i in 0..<12 {
            let a = CGFloat(i) * .pi / 6
            let r = 18 * phase(1.94, 2.48)
            path([(x + 7 * cos(a), y - 24 + 7 * sin(a)), (x + r * cos(a), y - 24 + r * sin(a))], red, 2)
        }
        box(x - 29, y + 11, 58, 35, blue)
        disc(x, y + 7, 8, ink)
        disc(x, y + 25, 10, 0xD4DCE0)
        disc(x, y + 59, 7, paper)
        path([(x + 38, y + 54), (x + 21 - 19 * phase(2.63, 2.88), y + 58)], skin, 14)
    }
}
