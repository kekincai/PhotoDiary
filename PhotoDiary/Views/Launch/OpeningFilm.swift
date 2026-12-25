import AVFoundation
import Combine
import SwiftUI

/// 开场全片，什么时候放见 `Opening`。
///
/// 第一帧和系统启动屏一模一样（底色加正中那枚印）；片子能放了，印化掉，露出片子的第一帧（同色的空底），接着放。
/// 底下的界面在片尾定住的那几帧里挂上，放完整层 0.35 秒淡出；点一下提前走。日记没读好就停在最后一帧等。片子读不出来时印还在原处，直接换成原来的开屏。
struct OpeningFilm: View {
    let ready: Bool
    /// 底下的界面这时才挂上（和 `LaunchSplash` 一样）。不早挂：系统的导航栏、列表不理会 `accessibilityHidden`，
    /// 片子还在放，旁白就读得到底下的日记；带着链接启动时，编辑器还会弹在片子上面。
    let onUncover: () -> Void
    /// 没有合适的片子，或读不出来。
    let onUnavailable: () -> Void
    let onFinish: () -> Void

    /// 和 `-holdSplash` 一起用：最后一帧多停 6 s，截图和界面测试用。
    private static let hold: Duration = ProcessInfo.processInfo.arguments.contains("-holdSplash") ? .seconds(6) : .zero
    /// 这么久还没有第一帧就不放了。
    static let loadLimit: Duration = .seconds(1.5)
    /// 最后十来帧是定住的：从这时起挂底下的界面，主线程忙一下看不出来。
    static let stillFrom: Duration = .seconds(2.9) + hold
    /// 片长 3.2 秒，这么久还没收到“放完了”就当放完了。
    static let playLimit: Duration = .seconds(5) + hold
    /// 放完以后日记最多再等这么久。
    static let readyLimit: Duration = .seconds(10)
    static let fade = 0.35

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system

    @State private var playback: OpeningPlayback?
    @State private var markGone = false
    @State private var playing = false
    /// 放完了，或者点了跳过、退到后台。
    @State private var ended = false
    @State private var still = false
    @State private var mounted = false
    /// 放完 1.5 秒日记还没读好才显示转圈，和原来的开屏一样。
    @State private var slow = false
    @State private var waitedEnough = false
    @State private var leaving = false
    @State private var exit: CGFloat = 0

    private var isDark: Bool { appearance == .system ? colorScheme == .dark : appearance == .dark }
    private var inBackground: Bool { scenePhase == .background }
    private var canLeave: Bool { ended && (ready || waitedEnough) && !inBackground }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color("LaunchBackground")
                if let playback {
                    OpeningPlayerView(player: playback.player) { filmIsReady() }
                }
                Image(decorative: "LaunchMark")
                    .opacity(markGone ? 0 : 1)
                if slow && !leaving {
                    InkSpinner(.medium)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 72)
                        .transition(.opacity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onAppear { load(size: proxy.size) }
        }
        .environment(\.colorScheme, isDark ? .dark : .light)
        .contentShape(.rect)
        .onTapGesture { skip() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("开场动画")
        .accessibilityIdentifier("opening-film")
        .accessibilityAddTraits(.isModal)
        .accessibilityAction { skip() }
        .accessibilityAction(named: "跳过") { skip() }
        .statusBarHidden(!leaving)
        .opacity(1 - exit)
        .ignoresSafeArea()
        .allowsHitTesting(!leaving)
        .task(id: playback?.finished) {
            guard playback?.finished == true else { return }
            if Self.hold > .zero { try? await Task.sleep(for: Self.hold) }
            ended = true
        }
        .onChange(of: playback?.failed == true) { _, failed in if failed { filmFailed() } }
        // 没放完就退到后台：回来时不接着放，直接进主界面。
        .onChange(of: inBackground) { _, background in if background, playing { skip() } }
        .task(id: inBackground) {
            guard !inBackground, !playing else { return }
            try? await Task.sleep(for: Self.loadLimit)
            guard !Task.isCancelled, !playing, !markGone else { return }
            filmFailed()
        }
        .task(id: playing) {
            guard playing else { return }
            try? await Task.sleep(for: Self.stillFrom)
            guard !Task.isCancelled else { return }
            still = true
            try? await Task.sleep(for: Self.playLimit - Self.stillFrom)
            guard !Task.isCancelled else { return }
            ended = true
        }
        .task(id: ended) { if ended { await waitForDiary() } }
        .task(id: still && ready) { if still, ready { mount() } }
        .task(id: canLeave) { if canLeave, !leaving { await leave() } }
    }

    private func load(size: CGSize) {
        guard playback == nil else { return }
        guard let film = Opening.film(isPad: UIDevice.current.userInterfaceIdiom == .pad, isDark: isDark, size: size),
              let url = film.url else {
            filmFailed()
            return
        }
        playback = OpeningPlayback(url: url)
    }

    private func filmIsReady() {
        guard !markGone, !ended else { return }
        withAnimation(.easeOut(duration: 0.15)) {
            markGone = true
        } completion: {
            guard !ended else { return }
            playing = true
            playback?.player.play()
        }
    }

    private func filmFailed() {
        // 放到一半才坏的：停在哪算哪，照常淡出。
        guard !playing else { ended = true; return }
        guard !leaving else { return }
        onUnavailable()
    }

    private func skip() {
        guard !ended else { return }
        ended = true
        // 日记还没读好就让片子接着放，别停在半路上等。
        if ready { playback?.player.pause() }
    }

    private func waitForDiary() async {
        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled else { return }
        withAnimation(.easeIn(duration: 0.2)) { slow = true }
        try? await Task.sleep(for: Self.readyLimit)
        guard !Task.isCancelled else { return }
        waitedEnough = true
    }

    private func mount() {
        guard !mounted else { return }
        mounted = true
        onUncover()
    }

    private func leave() async {
        leaving = true
        if !mounted {
            mount()
            // 等底下第一次画完再开始淡，不然淡出的头几帧被它占掉。
            try? await Task.sleep(for: .milliseconds(50))
        }
        Opening.finished = true
        withAnimation(.easeInOut(duration: Self.fade)) {
            exit = 1
        } completion: {
            playback?.player.pause()
            onFinish()
        }
    }
}

/// 一条片子的播放。系统不保证在哪条线程上通知：先切回主线程，再碰主线程隔离的闭包（和 `AVPlayer.playing` 一样）。
///
/// 片子没有声轨，再静音：不碰 AVAudioSession。
@Observable
final class OpeningPlayback {
    let player: AVPlayer
    private(set) var finished = false
    private(set) var failed = false
    @ObservationIgnored private var subscriptions: Set<AnyCancellable> = []

    init(url: URL) {
        let item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        player.allowsExternalPlayback = false
        let center = NotificationCenter.default
        center.publisher(for: AVPlayerItem.didPlayToEndTimeNotification, object: item)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.finished = true }
            .store(in: &subscriptions)
        center.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification, object: item)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.failed = true }
            .store(in: &subscriptions)
        item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in if status == .failed { self?.failed = true } }
            .store(in: &subscriptions)
    }
}

/// 只有画面，没有控件；铺满，多出来的边裁掉。
private struct OpeningPlayerView: UIViewRepresentable {
    let player: AVPlayer
    /// 第一帧解好了，可以画。
    let onReady: () -> Void

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.isUserInteractionEnabled = false
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        view.ready = view.playerLayer.publisher(for: \.isReadyForDisplay)
            .receive(on: DispatchQueue.main).filter { $0 }.first()
            .sink { _ in onReady() }
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {}

    final class LayerView: UIView {
        var ready: AnyCancellable?
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
