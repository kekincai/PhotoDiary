import Testing
import AVFoundation
import Foundation
@testable import PhotoDiary

/// 开场片子什么时候放、放哪条，和片子本身。
struct OpeningTests {
    private func isDue(last: String?, version: String = "1.1", reduceMotion: Bool = false,
                       uiTesting: Bool = false, forced: Bool = false) -> Bool {
        Opening.isDue(lastVersion: last, version: version, reduceMotion: reduceMotion, isUITesting: uiTesting, forced: forced)
    }

    @Test func playsOnFirstLaunchAfterInstall() {
        #expect(isDue(last: nil))
    }

    @Test func sameVersionAgainDoesNotPlay() {
        #expect(!isDue(last: "1.1"))
        #expect(!isDue(last: "1.10.3", version: "1.10.3"))
        #expect(!isDue(last: " 1.1\n"))
    }

    /// 小版本也放：1.1 到 1.2 放一次。
    @Test func minorUpdatePlays() {
        #expect(isDue(last: "1.1", version: "1.2"))
        #expect(isDue(last: "1.1", version: "1.1.1"))
        #expect(isDue(last: "1.9", version: "1.10"))
    }

    @Test func majorUpdatePlays() {
        #expect(isDue(last: "1.1", version: "2.0"))
        #expect(isDue(last: "1.1", version: "2"))
        #expect(isDue(last: "9.0", version: "10.0"))
    }

    /// 往回装旧版本，版本号也是变了。
    @Test func downgradePlays() {
        #expect(isDue(last: "1.2", version: "1.1"))
    }

    @Test func reduceMotionDoesNotPlay() {
        #expect(!isDue(last: nil, reduceMotion: true))
        #expect(!isDue(last: "1.1", version: "1.2", reduceMotion: true))
    }

    @Test func uiTestingDoesNotPlay() {
        #expect(!isDue(last: nil, uiTesting: true))
        #expect(!isDue(last: "1.1", version: "1.2", uiTesting: true))
    }

    @Test func playOpeningArgumentForcesIt() {
        #expect(isDue(last: "1.1", forced: true))
        #expect(isDue(last: "1.1", reduceMotion: true, uiTesting: true, forced: true))
    }

    @Test func unreadableVersionDoesNotPlay() {
        #expect(!isDue(last: nil, version: ""))
        #expect(!isDue(last: "1.1", version: "  "))
    }

    // MARK: 记录

    /// 一份只给这条用例用的设置，用完删掉。
    private func withScratchDefaults(_ body: (UserDefaults) -> Void) throws {
        let suite = "opening-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        body(defaults)
    }

    @Test func nothingRecordedBeforeTheFirstLaunch() throws {
        try withScratchDefaults { defaults in
            #expect(Opening.lastVersion(in: defaults) == nil)
        }
    }

    /// 放过就记下这个版本：再启动不放，升到下一个小版本再放一次。
    @Test func recordedVersionStopsTheFilmUntilTheVersionChanges() throws {
        try withScratchDefaults { defaults in
            Opening.record("1.1", in: defaults)
            #expect(Opening.lastVersion(in: defaults) == "1.1")
            #expect(!isDue(last: Opening.lastVersion(in: defaults), version: "1.1"))
            #expect(isDue(last: Opening.lastVersion(in: defaults), version: "1.2"))
            Opening.record("1.2", in: defaults)
            #expect(!isDue(last: Opening.lastVersion(in: defaults), version: "1.2"))
        }
    }

    /// 从只记主版本号的那一版升上来：旧键不读，上次的版本不知道，放一次；记下新键时把旧键清掉。
    @Test func upgradeFromTheMajorOnlyRecordPlaysOnceAndClearsIt() throws {
        try withScratchDefaults { defaults in
            defaults.set(1, forKey: Opening.legacyKey)
            #expect(Opening.lastVersion(in: defaults) == nil)
            #expect(isDue(last: Opening.lastVersion(in: defaults), version: "1.1"))
            Opening.record("1.1", in: defaults)
            #expect(defaults.object(forKey: Opening.legacyKey) == nil)
            #expect(!isDue(last: Opening.lastVersion(in: defaults), version: "1.1"))
        }
    }

    @Test func unreadableVersionIsNotRecorded() throws {
        try withScratchDefaults { defaults in
            Opening.record(" ", in: defaults)
            #expect(Opening.lastVersion(in: defaults) == nil)
        }
    }

    /// 界面测试用启动参数 `-openingVersion 0` 造记录：系统把它放进参数域，读出来是字符串。
    @Test func recordGivenAsLaunchArgumentReadsAsAString() throws {
        try withScratchDefaults { defaults in
            defaults.set("0", forKey: Opening.storageKey)
            #expect(isDue(last: Opening.lastVersion(in: defaults), version: "1.1"))
        }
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
