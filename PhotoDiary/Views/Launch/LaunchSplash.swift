import SealKit
import SwiftUI

/// 开屏，见 docs/seal-design.md“启动屏和开屏”。
///
/// 第一帧和系统启动屏一模一样：纸色底，正中一枚印。日记读好了，印往下按一下（一次轻的触感），整屏淡出，露出日记。
/// 没有故事、不用人按，每次打开都一样，从出现到离开半秒左右。
struct LaunchSplash: View {
    let ready: Bool
    /// 底下的界面这时才挂上：日记界面第一次画要占主线程，挂在印按下去的那一拍，正好被停顿盖住。
    let onUncover: () -> Void
    let onFinish: () -> Void
    static private(set) var finished = false
    /// `-holdSplash`：开屏多停 6 s，截图用。
    private static let holds = ProcessInfo.processInfo.arguments.contains("-holdSplash")

    /// 开屏一开始是否整屏盖住、底下先不挂界面。界面测试直接跳过开屏，不盖。
    static var coversAtStart: Bool { holds || !PhotoDiaryApp.isUITesting }

    /// 第一帧至少停这么久再走，免得印一闪就没。
    static let minimumStay: Duration = .milliseconds(280)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    @State private var appeared = ContinuousClock.now
    @State private var pressed = false
    @State private var presses = 0
    /// 1.5 s 还没读好才显示转圈。
    @State private var slow = false
    @State private var exit: CGFloat = 0
    @State private var leaving = false

    private var palette: MarkPalette { colorScheme == .dark ? .dark : .light }
    /// 不能把 `leaving` 算进来：它一变，下面按这个值起的任务就被取消，停留的那一拍跟着没了。
    private var canLeave: Bool { ready && scenePhase != .background }

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            // 印面跟设置走（设置 → 印章）。直接写进 style：开屏在根视图注入环境之前就要画。
            SealMark(width: DiarySeal.launchSize, style: SealInk.Style(tone: palette.inkTone, face: SealPreference.current))
                .scaleEffect(pressed ? 0.9 : 1)
            if slow && !leaving {
                // 印的下沿往下 28 pt。
                InkSpinner(.medium)
                    .offset(y: DiarySeal.launchSize / 2 + 28 + InkSpinner.Size.medium.rawValue / 2)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .sensoryFeedback(.impact(weight: .light), trigger: presses)
        .accessibilityAddTraits(.isModal)
        .opacity(1 - exit)
        .onAppear { appeared = .now }
        .task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(.easeIn(duration: 0.2)) { slow = true }
        }
        .task(id: canLeave) {
            guard canLeave, !leaving else { return }
            await leave()
        }
    }

    private func leave() async {
        leaving = true
        if PhotoDiaryApp.isUITesting && !Self.holds {
            onUncover()
            finish(fade: 0.12)
            return
        }
        try? await Task.sleep(until: appeared + (Self.holds ? .seconds(6) : Self.minimumStay))
        onUncover()
        guard !reduceMotion else {
            finish(fade: 0.25)
            return
        }
        // 按下去，弹回来，同时淡出。
        presses += 1
        withAnimation(.easeOut(duration: 0.11)) { pressed = true }
        try? await Task.sleep(for: .milliseconds(120))
        withAnimation(.spring(duration: 0.32, bounce: 0.3)) { pressed = false }
        try? await Task.sleep(for: .milliseconds(90))
        finish(fade: 0.24)
    }

    private func finish(fade: Double) {
        Self.finished = true
        withAnimation(.easeInOut(duration: fade)) {
            exit = 1
        } completion: {
            onFinish()
        }
    }
}
