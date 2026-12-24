import SealKit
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

/// 开屏里不依赖界面的计算：落印的位置、按住多久墨有多足。单元测试直接测这里。
nonisolated enum LaunchStamp {
    /// 按得越久墨越足：0.55（一碰就走，飞白多）… 1（按实）。
    static func pressure(held seconds: TimeInterval) -> CGFloat {
        min(max(0.55 + CGFloat(seconds) * 0.9, 0.55), 1)
    }

    /// 预先生成的四档压力：故事一开始就在后台把这一次种子的四枚都画好，松手时直接取最近的一档，手不用等。
    static let tiers: [CGFloat] = [0.55, 0.70, 0.85, 1.0]

    /// 取 `among` 里离 `pressure` 最近的一档（一样近取重的那档）；`among` 为空时返回 nil。
    static func tier(for pressure: CGFloat, among available: [CGFloat] = tiers) -> CGFloat? {
        available.min { a, b in
            let da = abs(a - pressure), db = abs(b - pressure)
            return da == db ? a > b : da < db
        }
    }

    /// 第一次打开、故事演完以后落印的位置。坐标是整个窗口（含安全区），y 朝下。
    /// 印盖在画面下方的年月字幕上（骑年盖月）：印的左边三成压住字幕最后一个字，其余在字的右边。
    struct Layout: Equatable {
        /// 印面边长和中心。
        var side: CGFloat
        var seal: CGPoint

        /// 印离窗口右边至少留这么多。
        static let margin: CGFloat = 12

        /// `caption` 是年月字幕文字本身的范围。
        init(size: CGSize, caption: CGRect) {
            side = min(max(size.width * 0.16, 60), 76)
            let x = min(caption.maxX - 0.3 * side + side / 2, size.width - Self.margin - side / 2)
            seal = CGPoint(x: x, y: caption.midY)
        }
    }
}

/// 开屏，见 docs/seal-design.md“启动屏和开屏”。
///
/// - 每天：第一帧和系统启动屏一样（按在纸上的印石）。石头掀起抬走，露出刚盖好的印蜕，日记读好就淡出。
/// - 第一次：石头拿起，放《隅田川的两个夏天》，画始终满屏，停在最后一帧（现在这个夏天和白色的年月字幕）。
///   石头降到年月字幕末尾的上空；手指按下去石头就按在画上，松手才掀起，年月上留下这一次的印（种子随机，压力看按了多久）。
struct LaunchSplash: View {
    let ready: Bool
    /// 底下的界面这时才挂上：第一次是盖完章、记下“看过了”，每天是石头抬走、只剩印的时候。
    /// 日记界面第一次画要占主线程半秒，挂早了开屏第一拍就卡住；挂在只剩印的那一拍，正好被停顿盖住。
    let onUncover: () -> Void
    let onFinish: () -> Void
    static private(set) var finished = false
    private static let replay = ProcessInfo.processInfo.arguments.contains("-holdSplash")
    private static let seenKey = "launch.seal.storySeen"

    /// 开屏一开始是否整屏盖住、底下先不挂界面。界面测试的每天启动直接跳过开屏，不盖。
    static var coversAtStart: Bool { requiresSeal || !PhotoDiaryApp.isUITesting }

    static var requiresSeal: Bool {
        replay || (!PhotoDiaryApp.isUITesting && !UserDefaults.standard.bool(forKey: seenKey))
    }

    #if DEBUG
    /// `-autoStamp 0.6`：等待盖章 1 s 后自动按下，按住 0.6 s 松手。模拟器里没法用手按住，截图用。
    private static let autoStampHold = UserDefaults.standard.double(forKey: "autoStamp")
    #endif

    private enum Stage {
        /// 石头按在纸上，和系统启动屏一模一样。
        case resting
        /// 第一次：故事播放中。
        case story
        /// 第一次：故事停在最后一帧，石头悬在年月字幕末尾等人按。
        case waiting
        /// 手指按着，石头按在纸上。
        case pressed
        /// 松了手，等落定满 0.12 s、等这一枚印蜕生成好。
        case releasing
        /// 石头掀起抬走，纸上留着印。
        case lifting
        /// 等日记读好，淡出。
        case leaving
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    /// 只在第一次创建时取值：盖完章写下“看过了”以后，这一次开屏仍按第一次走完。
    @State private var firstRun = Self.requiresSeal
    @State private var stage: Stage = PhotoDiaryApp.isUITesting && !Self.requiresSeal ? .leaving : .resting
    @State private var started = false
    @State private var months = LaunchMonths()
    @State private var storyTime: CGFloat = 0
    @State private var storyDone = false
    /// 年月字幕（当前年月那一行字）的范围，落印的位置跟着它。
    @State private var caption = CGRect.zero
    /// 石头降到落印处上空。
    @State private var arrived = false
    /// 故事结束 0.35 s 后才收按下，免得跳过故事的那一下连带盖了章。
    @State private var accepting = false
    /// 中间那块石头（启动屏上的）掀起的进度。
    @State private var centerAway: CGFloat = 0
    @State private var uncovered = false
    /// 第一帧画出来的时刻。每天启动停的那一拍从这里算（冷启动时场景要再过约 0.3 s 才变成 active）。
    @State private var appeared = ContinuousClock.now
    /// 落印处那块石头：悬着 1，按到底 0；掀起的进度。
    @State private var entryLift: CGFloat = 1
    @State private var entryAway: CGFloat = 0
    /// 留下的印蜕：石头掀起之前放到石头底下。
    @State private var impression: SealInk.Style?
    /// 印蜕画好了没有。没画好石头也照常掀起，底下先空着，好了再淡入。
    @State private var inkShown = false
    @State private var side: CGFloat = 60
    /// 这一次落印的种子：每个人第一次盖的章都不一样。
    @State private var seed = UInt32.random(in: 1 ... .max)
    /// 已经在后台画好的压力档（这一次的种子、当前的尺寸和配色）。
    @State private var readyTiers: [CGFloat] = []
    @State private var pressedAt: Date?
    /// 按下的一刻“按下盖章”淡出。
    @State private var hintGone = false
    @State private var squeezed = false
    @State private var landings = 0
    @State private var releases = 0
    /// 1.5 s 还没读好才显示转圈。
    @State private var slow = false
    @State private var exit: CGFloat = 0

    private var simple: Bool { reduceMotion || voiceOver }
    private var palette: MarkPalette { colorScheme == .dark ? .dark : .light }
    private var canExit: Bool { ready && stage == .leaving && scenePhase == .active }
    private var probing: Bool { firstRun && stage == .waiting && arrived && !reduceMotion }
    private var showsEntry: Bool { firstRun && accepting && stage != .leaving }

    /// 第一次的印盖在画面下方的深色上：深色纸的配色，不随系统深浅色变。
    private static let storyInk = SealInk.Tone.dark
    /// 印面跟设置走（设置 → 印章）。直接写进 style：开屏在根视图注入环境之前就要画，缓存键也要对得上。
    private static var face: SealFace { SealPreference.current }

    /// 要预先生成的这一批印蜕：故事一开始就生成，尺寸变了就重来。
    private struct InkBatch: Hashable {
        var seed: UInt32
        var side: CGFloat
        var scale: CGFloat
    }

    private var inkBatch: InkBatch? {
        guard firstRun, started else { return nil }
        return InkBatch(seed: seed, side: side, scale: displayScale)
    }

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let size = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                              height: proxy.size.height + insets.top + insets.bottom)
            let layout = LaunchStamp.Layout(size: size, caption: caption)
            scene(size: size, layout: layout)
                .ignoresSafeArea()
                .onChange(of: layout.side, initial: true) { side = layout.side }
        }
        .background(palette.background.ignoresSafeArea())
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).updating($touching) { _, touching, _ in touching = true })
        .onChange(of: touching) { _, down in
            if down { touchDown() } else { touchUp() }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: landings)
        .sensoryFeedback(.impact(weight: .light), trigger: releases)
        .accessibilityAddTraits(.isModal)
        .opacity(1 - exit)
        .onChange(of: scenePhase, initial: true) {
            // 每天启动不等 active：冷启动时场景第一帧后还要 0.4–0.6 s 才变成 active，等它石头就多停这么久。
            // 第一帧画出来时场景是 inactive（看得见），只有进了后台才不走。第一次打开要等人看着才放故事。
            let visible = firstRun ? scenePhase == .active : scenePhase != .background
            guard visible, !started, stage == .resting else { return }
            started = true
            if firstRun { startStory() } else { Task { await liftDaily() } }
        }
        .onChange(of: simple) {
            if simple { finishStory() }
        }
        .onAppear { appeared = .now }
        .task {
            try? await Task.sleep(for: .seconds(1.5))
            slow = true
        }
        .task(id: inkBatch) {
            guard let inkBatch else { return }
            await prepareInk(inkBatch)
        }
        .task(id: probing) {
            guard probing else { return }
            await probe()
        }
        .task(id: canExit) {
            guard canExit, exit == 0 else { return }
            Self.finished = true
            let fade = PhotoDiaryApp.isUITesting && !firstRun ? 0.12 : firstRun ? 0.30 : 0.22
            withAnimation(.easeInOut(duration: fade)) {
                exit = 1
            } completion: {
                onFinish()
            }
        }
    }

    @GestureState private var touching = false

    // MARK: - 画面

    @ViewBuilder
    private func scene(size: CGSize, layout: LaunchStamp.Layout) -> some View {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        // 每天的首页：“石头 + 印”整组居中，印落在屏幕中心下方（和启动图同一个整点）。
        let home = CGPoint(x: center.x, y: center.y + SealStone.homeOffset(side: DiarySeal.launchSize))
        // 第一帧是启动图本身；动起来的那一帧再换成分开画的和纸、印、石头，之前它们都不显示，免得和启动图叠两层。
        let live = stage != .resting
        ZStack(alignment: .topLeading) {
            if !firstRun {
                // 和纸：图标脚本导出的 PNG（和启动图里那一层同一张位图），以屏幕中心居中。
                Image("LaunchPaper")
                    .accessibilityHidden(true)
                    .position(center)
                    .opacity(live ? 1 : 0)
            }
            // 满屏的画：插画、深色渐变、留下的印、年月字幕（白字画在印泥上面）。落印的一瞬整幅画缩 0.6% 再回来。
            ZStack(alignment: .topLeading) {
                if firstRun && storyDone {
                    // 落印一瞬整幅画缩 0.6%，四周会露出底下的纸色（深色的画外面一圈亮边）。
                    // 底下垫一张略放大的同一幅画，露出来的还是画。
                    StoryFrame(time: StoryFrame.end, settled: true)
                        .frame(width: size.width, height: size.height)
                        .scaleEffect(1.02)
                }
                if firstRun {
                    StoryFrame(time: storyTime, settled: storyDone)
                        // 跳过故事时换一个视图，不接着跑那段线性动画。
                        .id(storyDone)
                        .transition(.identity)
                        .frame(width: size.width, height: size.height)
                }
                if let impression {
                    if firstRun {
                        // 朱砂压在深色渐变上发闷：在印的范围里把底再压深一点，不换成纸色。
                        RoundedRectangle(cornerRadius: layout.side * 0.12)
                            .fill(StoryFrame.ink.opacity(0.55))
                            .frame(width: layout.side * 1.1, height: layout.side * 1.1)
                            .blur(radius: layout.side * 0.12)
                            .opacity(reduceMotion ? entryAway : 1)
                            .position(layout.seal)
                    }
                    // 和印面一样大、一样的角度。第一次：方章按着时正面把它完整盖住，往上抬时露出来。
                    // 每天：首页上已经盖好了，石头悬在它上面。
                    SealMark(width: firstRun ? layout.side : DiarySeal.launchSize, style: impression,
                             rotation: firstRun ? .degrees(-3) : .zero)
                        .opacity(firstRun && reduceMotion ? entryAway : 1)
                        .opacity(inkShown && (firstRun || live) ? 1 : 0)
                        .position(firstRun ? layout.seal : home)
                }
                if firstRun {
                    StoryCaption(time: storyTime, settled: storyDone, months: months) { frame in
                        // 落印一瞬整幅画缩一下时字幕跟着缩，印和石头不跟着挪。
                        if !squeezed { caption = frame }
                    }
                        .id(storyDone)
                        .transition(.identity)
                        .frame(width: size.width, height: size.height)
                    hint
                        .position(x: caption.midX, y: caption.maxY + 16)
                }
            }
            .opacity(firstRun && stage == .resting ? 0 : 1)
            .scaleEffect(squeezed ? 0.994 : 1)
            .accessibilityHidden(true)

            // 第一帧直接用启动图（和纸、印、刚抬起的石头），一个像素都不差。
            // 每天：动起来换成实时画的石头（一直在，按着启动图时透明，这样掀起的动画有起点）。
            // 第一次：启动图在故事显出来的 0.3 s 里淡掉。
            if !firstRun {
                LiftingStone(side: DiarySeal.launchSize, lift: 1, away: centerAway, rotation: .zero)
                    .position(home)
                    .opacity(live ? 1 : 0)
            }
            if stage == .resting || (firstRun && stage == .story) {
                Image("LaunchSeal")
                    .position(center)
                    .opacity(firstRun ? 1 - centerAway : 1)
            }

            // 落印处那块石头：从画面上方降下来，悬在年月字幕末尾的上空。
            if firstRun && stage != .resting && stage != .story {
                LiftingStone(side: layout.side, lift: entryLift, away: entryAway, rotation: .degrees(-3))
                    .offset(y: arrived ? 0 : -(layout.seal.y + layout.side * 1.5))
                    .position(layout.seal)
            }

            if showsEntry {
                entryButton(side: layout.side).position(layout.seal)
            }

            if stage == .leaving && !ready && slow {
                let mark = firstRun ? layout.seal : home
                let reach = (firstRun ? layout.side : DiarySeal.launchSize) / 2
                ProgressView()
                    .tint(firstRun ? .white : Color.meta)
                    .position(x: mark.x, y: mark.y + reach + 40)
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named(StoryCaption.space))
        .accessibilityElement(children: .contain)
    }

    /// 年月字幕下面一行小字。等人按的时候出来，按下的一刻淡掉。
    private var hint: some View {
        Text("按下盖章")
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.72))
            .lineLimit(1)
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .opacity(accepting && !hintGone ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: accepting)
            // 旁白开着时只读石头那个按钮；“按下盖章”是给看屏幕的人的。
            .accessibilityHidden(voiceOver)
    }

    /// 旁白、切换控制、键盘的入口：石头的位置。手指的按下和松手由整屏的手势接，这里不拦触摸。
    private func entryButton(side: CGFloat) -> some View {
        Rectangle()
            .fill(.clear)
            .frame(width: max(side, 44), height: max(side, 44))
            .contentShape(Rectangle())
            .accessibilityRepresentation {
                Button("盖章，进入日记") { autoStamp(hold: 0.2) }
                    .accessibilityIdentifier("launch-enter")
            }
    }

    // MARK: - 每天

    /// 第一帧是启动图：印已经盖好，石头刚抬起。停一拍，石头接着抬走、淡出，只留印，日记读好就进 App。
    /// 换成实时画的那一帧印必须已经画好（启动图里的印不能闪掉），所以印和石头的位图在后台先画，最多多等 0.4 s。
    /// 时间按墙上的钟走：停的那一拍从第一帧算起，不等场景变成 active；底下日记界面第一次画的半秒放在只剩印的停顿里。
    /// 模拟器 Debug 实测：App 第一帧到进 App 约 1.25 s（静止约 0.2 s、抬走 0.4 s、只剩印 0.4 s、淡出 0.25 s）。
    private func liftDaily() async {
        let style = SealInk.Style(tone: palette.inkTone, face: Self.face)
        let width = DiarySeal.launchSize, scale = displayScale
        if !PhotoDiaryApp.isUITesting {
            Task.detached(priority: .userInitiated) {
                await SealMark.prepare(width: width, scale: scale, style: style)
            }
            Task.detached(priority: .userInitiated) {
                _ = SealStoneCache.shared.image(side: width, displayScale: scale)
            }
        }
        reveal(style, width: width)
        try? await Task.sleep(until: appeared + .seconds(Self.dailyHold))
        var waited = 0.0
        while !inkShown && waited < 0.4 && stage == .resting {
            try? await Task.sleep(for: .seconds(0.05))
            waited += 0.05
        }
        guard stage == .resting else { return }
        stage = .lifting
        // 掀起放完只剩印，停 0.30 s（从动画完成算起）。底下的日记界面这时才挂上，第一次画占的主线程算在这 0.30 s 里。
        withAnimation(liftAnimation) {
            centerAway = 1
        } completion: {
            let pause = ContinuousClock.now + .seconds(0.30)
            uncover()
            Task {
                try? await Task.sleep(until: pause)
                leave()
            }
        }
    }

    /// 首页静止的那一拍：App 第一帧画出来以后停多久再接着抬走。系统启动屏已经把这一帧放了一会儿（进程启动的时间），这里只补一点。
    private static let dailyHold = 0.10

    // MARK: - 第一次

    private func startStory() {
        if simple {
            // 不放故事，直接是最后一帧的满屏静止画面加石头。
            storyDone = true
            withAnimation(.easeInOut(duration: 0.3)) {
                stage = .waiting
                arrived = true
            }
            accepting = true
            scheduleAutoStamp()
            return
        }
        stage = .story
        withAnimation(.linear(duration: 0.3)) { centerAway = 1 }
        withAnimation(.linear(duration: Double(StoryFrame.end))) {
            storyTime = StoryFrame.end
        } completion: {
            finishStory()
        }
    }

    /// 快门一闪（或轻点跳过）：停在最后一帧，石头从画面上方降到年月字幕末尾的上空。
    private func finishStory() {
        guard stage == .story else { return }
        stage = .waiting
        storyDone = true
        Task {
            try? await Task.sleep(for: .seconds(0.10))
            withAnimation(.spring(response: 0.5, dampingFraction: 1)) { arrived = true }
            try? await Task.sleep(for: .seconds(0.25))
            accepting = true
            scheduleAutoStamp()
        }
    }

    /// 石头每 2.6 s 往下探一次再回来，示范“往下按”。
    private func probe() async {
        var delay = 0.9
        while true {
            do {
                try await Task.sleep(for: .seconds(delay))
                withAnimation(.easeInOut(duration: 0.3)) { entryLift = 0.35 }
                try await Task.sleep(for: .seconds(0.3))
                withAnimation(.move) { entryLift = 1 }
            } catch {
                return
            }
            delay = 2.3
        }
    }

    private func touchDown() {
        switch stage {
        case .resting, .lifting:
            // 每天的冷启动：轻点跳过。
            if !firstRun { leave() }
        case .story:
            finishStory()
        case .waiting:
            press()
        default:
            break
        }
    }

    private func touchUp() {
        if stage == .pressed { release() }
    }

    private func style(pressure: CGFloat) -> SealInk.Style {
        SealInk.Style(seed: seed, pressure: pressure, tone: Self.storyInk, face: Self.face)
    }

    /// 按下：石头 0.11 s 落到画上，落定的一瞬重触感、整幅画一缩；“按下盖章”淡出。
    private func press() {
        guard stage == .waiting, accepting else { return }
        stage = .pressed
        pressedAt = .now
        withAnimation(.easeOut(duration: 0.15)) { hintGone = true }
        if reduceMotion {
            landings += 1
            return
        }
        withAnimation(.easeIn(duration: 0.11)) {
            entryLift = 0
        } completion: {
            guard stage == .pressed || stage == .releasing else { return }
            landings += 1
            withAnimation(.easeOut(duration: 0.05)) {
                squeezed = true
            } completion: {
                withAnimation(.snappy) { squeezed = false }
            }
        }
    }

    /// 松手：按住时长换算成压力，取已经画好的最近一档；落定不足 0.12 s 的补足，然后掀起。
    private func release() {
        guard stage == .pressed, let pressedAt else { return }
        stage = .releasing
        let pressure = LaunchStamp.pressure(held: Date.now.timeIntervalSince(pressedAt))
        let contact = pressedAt.addingTimeInterval((reduceMotion ? 0 : 0.11) + 0.12)
        reveal(settledImpression(pressure: pressure), width: side)
        Task {
            let wait = contact.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            liftEntry()
        }
    }

    /// 不等：取最近的一档已经画好的；四档都没好就用品牌那枚（好了的话），再不然取最近的一档，画好了再淡入。
    private func settledImpression(pressure: CGFloat) -> SealInk.Style {
        if let tier = LaunchStamp.tier(for: pressure, among: readyTiers) {
            return style(pressure: tier)
        }
        let brand = SealInk.Style(tone: Self.storyInk, face: Self.face)
        if isDrawn(brand, width: side) { return brand }
        return style(pressure: LaunchStamp.tier(for: pressure, among: LaunchStamp.tiers) ?? pressure)
    }

    /// 把印蜕放到石头底下。已经画好就直接在；没画好先空着，后台画好再淡入。
    private func reveal(_ style: SealInk.Style, width: CGFloat) {
        impression = style
        if PhotoDiaryApp.isUITesting || isDrawn(style, width: width) {
            inkShown = true
            return
        }
        inkShown = false
        let scale = displayScale
        Task {
            await SealMark.prepare(width: width, scale: scale, style: style)
            guard impression == style else { return }
            // 每天启动还停在启动图那一帧时，印在启动图里已经有了：直接换上，不淡入（淡入会让印闪一下）。
            if stage == .resting && !firstRun {
                inkShown = true
            } else {
                withAnimation(.easeOut(duration: 0.25)) { inkShown = true }
            }
        }
    }

    private func isDrawn(_ style: SealInk.Style, width: CGFloat) -> Bool {
        let pixels = Int((width / SealInk.faceFraction * displayScale).rounded(.up))
        return SealInkCache.shared.cached(.init(pixels: pixels, style: style, scale: displayScale)) != nil
    }

    /// 在后台按这一次的种子把四档压力的印蜕都画好（最常见的轻按先画），最后画一枚品牌固定种子的兜底。
    private func prepareInk(_ batch: InkBatch) async {
        readyTiers = []
        for tier in [0.70, 0.55, 0.85, 1.0] as [CGFloat] {
            let style = SealInk.Style(seed: batch.seed, pressure: tier, tone: Self.storyInk, face: Self.face)
            await SealMark.prepare(width: batch.side, scale: batch.scale, style: style)
            guard !Task.isCancelled else { return }
            readyTiers.append(tier)
        }
        await SealMark.prepare(width: batch.side, scale: batch.scale, style: SealInk.Style(tone: Self.storyInk, face: Self.face))
    }

    private func liftEntry() {
        stage = .lifting
        releases += 1
        withAnimation(liftAnimation) { entryAway = 1 }
        Task {
            try? await Task.sleep(for: .seconds(0.55))
            if !Self.replay { UserDefaults.standard.set(true, forKey: Self.seenKey) }
            uncover()
            leave()
        }
    }

    /// 旁白、键盘激活和调试用：按下，停一会儿，松手。
    private func autoStamp(hold: Double) {
        guard stage == .waiting, accepting else { return }
        press()
        Task {
            try? await Task.sleep(for: .seconds(hold))
            release()
        }
    }

    private func scheduleAutoStamp() {
        #if DEBUG
        guard Self.autoStampHold > 0 else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            autoStamp(hold: Self.autoStampHold)
        }
        #endif
    }

    // MARK: - 离开

    private var liftAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.25) : .linear(duration: 0.34)
    }

    private func uncover() {
        guard !uncovered else { return }
        uncovered = true
        onUncover()
    }

    private func leave() {
        guard stage != .leaving else { return }
        stage = .leaving
        if !firstRun { uncover() }
    }
}

/// 印石。掀起抬走的这段动作每天启动和第一次盖章共用：先离纸抬起（往左倾），再向右上抬走，后四成时间淡出。
/// “减少动态效果”时不位移，只淡出（印蜕同时淡入，交叉淡化）。
private struct LiftingStone: View, Animatable {
    var side: CGFloat
    /// 0 按在纸上 … 1 悬着。
    var lift: CGFloat
    /// 掀起抬走的进度 0 … 1。
    var away: CGFloat
    /// 按在纸上时的角度；抬走时再转 −6°。
    var rotation: Angle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(lift, away) }
        set { (lift, away) = (newValue.first, newValue.second) }
    }

    private static func ease(_ from: CGFloat, _ to: CGFloat, _ x: CGFloat) -> CGFloat {
        let k = min(1, max(0, (x - from) / (to - from)))
        return k * k * (3 - 2 * k)
    }

    var body: some View {
        if reduceMotion {
            SealStoneView(side: side, lift: lift)
                .rotationEffect(rotation)
                .opacity(1 - away)
        } else {
            // 前四成半时间石头离开纸面抬到悬着的高度（上移、往左倾），从一成半起往右上走。
            let rise = 1 - pow(1 - min(1, away / 0.45), 2)
            let go = Self.ease(0.15, 1, away)
            SealStoneView(side: side, lift: max(lift, rise))
                .rotationEffect(rotation + .degrees(-6 * go))
                .scaleEffect(1 + 0.16 * go)
                .offset(x: 10 * go, y: -34 * go)
                .opacity(1 - Self.ease(0.6, 1, away))
        }
    }
}

/// 《隅田川的两个夏天》的画和给字幕垫底的深色渐变。始终满屏；`settled` 时停在最后一帧。
private struct StoryFrame: View, Animatable {
    static let end: CGFloat = 3.16
    static let ink = Color(red: 0.035, green: 0.083, blue: 0.16)
    var time: CGFloat
    let settled: Bool

    var animatableData: CGFloat {
        get { time }
        set { time = newValue }
    }

    private var t: CGFloat { settled ? Self.end : time }

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Canvas { context, size in
                context.withCGContext { cg in
                    RiverScene(cg: cg, size: size, time: t, dark: colorScheme == .dark).draw()
                }
            }
            LinearGradient(colors: [.clear, Self.ink.opacity(0.68), Self.ink.opacity(0.94)],
                           startPoint: UnitPoint(x: 0.5, y: 0.69), endPoint: .bottom)
        }
        .opacity(StoryCaption.smooth(0, 0.34, t))
    }
}

/// 画面下方白色的年月字幕：1996 年 9 月翻到现在，故事演完停在现在的年月。
/// 报告当前年月那一行字的范围，印盖在它的末尾上。
private struct StoryCaption: View, Animatable {
    nonisolated static let space = "launch-splash"
    var time: CGFloat
    let settled: Bool
    let months: LaunchMonths
    let onMeasure: (CGRect) -> Void

    var animatableData: CGFloat {
        get { time }
        set { time = newValue }
    }

    static func smooth(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        let k = min(1, max(0, (t - a) / (b - a)))
        return k * k * (3 - 2 * k)
    }

    var body: some View {
        let t = settled ? StoryFrame.end : time
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Text(verbatim: months.first).opacity(1 - Self.smooth(1.25, 1.57, t))
                Text(verbatim: months.current)
                    .opacity(Self.smooth(1.56, 1.96, t))
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(Self.space)) }, action: onMeasure)
            }
            .font(.largeTitle.bold())
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .foregroundStyle(.white)
            .frame(width: size.width * 0.88)
            .position(x: size.width * 0.5, y: size.height * 0.86)
            .opacity(Self.smooth(0, 0.34, t))
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

private struct RiverScene {
    let cg: CGContext
    let size: CGSize
    let time: CGFloat
    let dark: Bool

    private var ink: UInt32 { dark ? 0x0B172B : 0x16283B }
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
        box(left, 0, right - left, height, dark ? 0x203857 : paper)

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
        father(skin: skin)
    }

    /// 同一束偏左的发旋和后颈发际线贯穿两幕，灰白从两鬓向发顶过渡。
    private func father(skin: UInt32) {
        path([(-37, 30), (-35, 64), (-4, 77), (34, 63), (36, 30)], skin)
        for side: CGFloat in [-1, 1] {
            disc(63 * side, 15, 13, skin)
            disc(62 * side, 24, 9, skin)
        }

        func hair(_ base: UInt32, _ crown: UInt32, _ strands: UInt32) {
            func move(_ x: CGFloat, _ y: CGFloat) { cg.move(to: CGPoint(x: x, y: y)) }
            func line(_ x: CGFloat, _ y: CGFloat) { cg.addLine(to: CGPoint(x: x, y: y)) }
            func arc(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) {
                cg.addQuadCurve(to: CGPoint(x: endX, y: endY), control: CGPoint(x: x, y: y))
            }
            func fill(_ color: UInt32) {
                cg.closePath()
                cg.setFillColor(MarkPalette.rgb(color))
                cg.fillPath()
            }

            move(-67, 3)
            arc(-80, -52, -30, -64)
            arc(52, -86, 70, -22)
            line(65, 8)
            arc(52, -3, 54, 24)
            line(46, 43)
            line(43, 36)
            line(34, 55)
            arc(13, 47, -3, 56)
            line(-1, 50)
            arc(-19, 49, -36, 55)
            line(-49, 35)
            line(-48, 44)
            arc(-56, 33, -57, 13)
            arc(-57, -4, -67, 3)
            fill(base)

            move(-66, 2)
            arc(-82, -19, -67, -40)
            line(-79, -35)
            arc(-67, -65, -37, -68)
            line(-46, -76)
            arc(-27, -80, -14, -74)
            arc(1, -87, 20, -82)
            line(12, -76)
            arc(48, -79, 64, -54)
            line(55, -56)
            arc(80, -38, 71, -8)
            line(62, -17)
            line(57, 10)
            arc(47, -6, 27, -14)
            line(35, -2)
            arc(5, -5, -14, -24)
            arc(-19, -10, -42, 1)
            line(-38, -10)
            arc(-49, -10, -58, 8)
            fill(crown)

            move(-16, -61)
            arc(3, -74, 32, -62)
            arc(9, -67, 0, -60)
            arc(28, -63, 47, -38)
            arc(16, -58, -2, -52)
            line(5, -46)
            arc(-13, -51, -16, -61)
            fill(strands)
            move(-24, -54)
            arc(-30, -40, -54, -29)
            arc(-48, -43, -24, -54)
            fill(strands)
        }
        hair(ink, dark ? 0x203043 : 0x263E54, 0x46617A)
        layer(turning) { hair(0x65788D, 0xAEBFCC, 0xEDF1EF) }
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
        layer {
            cg.translateBy(x: x, y: y + 25)
            cg.scaleBy(x: 0.135, y: 0.135)
            father(skin: skin)
        }
        disc(x, y + 59, 7, paper)
        path([(x + 38, y + 54), (x + 21 - 19 * phase(2.63, 2.88), y + 58)], skin, 14)
    }
}

