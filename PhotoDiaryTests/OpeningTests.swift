import Testing
import AVFoundation
import Foundation
@testable import PhotoDiary

/// 开场片子什么时候放、放哪条，和片子本身。
struct OpeningTests {
    private func isDue(last: Int?, version: String = "1.1", reduceMotion: Bool = false,
                       uiTesting: Bool = false, forced: Bool = false) -> Bool {
        Opening.isDue(lastMajor: last, version: version, reduceMotion: reduceMotion, isUITesting: uiTesting, forced: forced)
    }

    @Test func playsOnFirstLaunchAfterInstall() {
        #expect(isDue(last: nil))
    }

    @Test func sameVersionAgainDoesNotPlay() {
        #expect(!isDue(last: 1))
    }

    @Test func minorUpdateDoesNotPlay() {
        #expect(!isDue(last: 1, version: "1.2"))
        #expect(!isDue(last: 1, version: "1.10.3"))
    }

    @Test func majorUpdatePlays() {
        #expect(isDue(last: 1, version: "2.0"))
        #expect(isDue(last: 1, version: "2"))
        #expect(isDue(last: 9, version: "10.0"))
    }

    @Test func reduceMotionDoesNotPlay() {
        #expect(!isDue(last: nil, reduceMotion: true))
        #expect(!isDue(last: 1, version: "2.0", reduceMotion: true))
    }

    @Test func uiTestingDoesNotPlay() {
        #expect(!isDue(last: nil, uiTesting: true))
        #expect(!isDue(last: 1, version: "2.0", uiTesting: true))
    }

    @Test func playOpeningArgumentForcesIt() {
        #expect(isDue(last: 1, forced: true))
        #expect(isDue(last: 1, reduceMotion: true, uiTesting: true, forced: true))
    }

    @Test func unreadableVersionDoesNotPlay() {
        #expect(!isDue(last: nil, version: ""))
        #expect(!isDue(last: 1, version: "beta"))
    }

    // MARK: 哪条片子

    @Test func phoneFollowsAppearance() {
        for size in [CGSize(width: 390, height: 844), CGSize(width: 375, height: 667), .zero] {
            #expect(Opening.film(isPad: false, isDark: false, size: size) == .phone)
            #expect(Opening.film(isPad: false, isDark: true, size: size) == .phoneDark)
        }
    }

    /// iPad 没有深色版：深色下不放，窗口拉窄了也一样。
    @Test func padPlaysOnlyInLight() {
        for size in [CGSize(width: 820, height: 1180), CGSize(width: 1180, height: 820), CGSize(width: 375, height: 1180)] {
            #expect(Opening.film(isPad: true, isDark: false, size: size) == .pad)
            #expect(Opening.film(isPad: true, isDark: true, size: size) == nil)
        }
    }

    /// 展开的折叠屏手机接近方形，和 iPad 一样。
    @Test func unfoldedPhoneUsesPadFilm() {
        let size = CGSize(width: 700, height: 900)
        #expect(Opening.film(isPad: false, isDark: false, size: size) == .pad)
        #expect(Opening.film(isPad: false, isDark: true, size: size) == nil)
    }

    // MARK: 片子

    /// 都打进了 App，3.2 秒，没有声轨（有的话会打断正在放的音乐）。
    @Test(arguments: Opening.Film.allCases)
    func filmIsBundledAndSilent(_ film: Opening.Film) async throws {
        let asset = AVURLAsset(url: try #require(film.url))
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
        #expect(abs(try await asset.load(.duration).seconds - 3.2) < 0.05)
    }

    /// 系统的“放完了”真的回得来，线程不对的话这里会闪退；放一条不改音频会话。
    @Test func playbackReportsTheEnd() async throws {
        let session = AVAudioSession.sharedInstance()
        let before = (session.category, session.categoryOptions)
        let playback = OpeningPlayback(url: try #require(Opening.Film.phone.url))
        playback.player.play()
        #expect(await eventually(timeout: .seconds(12)) { playback.finished })
        #expect(!playback.failed)
        #expect((session.category, session.categoryOptions) == before)
    }

    @Test func unreadableFilmReportsFailure() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "broken-\(UUID().uuidString).mp4")
        try Data("不是视频".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let playback = OpeningPlayback(url: url)
        #expect(await eventually(timeout: .seconds(8)) { playback.failed })
        #expect(!playback.finished)
    }
}
