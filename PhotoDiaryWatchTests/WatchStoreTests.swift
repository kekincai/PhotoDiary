import Foundation
import Testing
import WatchKit
@testable import PhotoDiaryWatch

/// 手表的数据源：回执、刷新、触感、主题色。不连真的 WCSession，直接把收到的东西交给它。
@Suite(.serialized)
@MainActor
struct WatchStoreTests {
    final class Taps { var played: [WKHapticType] = [] }

    private func store() -> (WatchStore, Taps) {
        for key in ["failedWrites", "sentWrites"] { UserDefaults.standard.removeObject(forKey: key) }
        let store = WatchStore(), taps = Taps()
        store.haptic = { taps.played.append($0) }
        return (store, taps)
    }

    /// 发出去震一下，写进去了再震一下；同一段的回执来两次只算一次。
    @Test func writeThenReceipt() {
        let (store, taps) = store(), write = WatchWrite(assetID: "a", text: "海边", mode: .new)
        store.send(write)
        #expect(taps.played == [.click])
        store.receive(.wrote(write.id))
        store.receive(.wrote(write.id))
        #expect(taps.played == [.click, .success])
        #expect(store.confirmed == [write.id] && store.failed.isEmpty)
    }

    /// 没写进去：原文留着，删了才没有。
    @Test func failedWriteKeepsTheText() {
        let (store, taps) = store(), write = WatchWrite(assetID: "a", text: "照片已经删了", mode: .append)
        store.send(write)
        store.receive(.failed(write.id))
        store.receive(.failed(write.id))
        #expect(store.failed == [write])
        #expect(taps.played == [.click, .failure])
        store.dismissFailed(write.id)
        #expect(store.failed.isEmpty)
    }

    /// 刷新：转着的时候再点不重发；回来了震一下，没回来就只是停下。
    @Test func refreshSpinsUntilAnswered() async {
        let (store, taps) = store()
        var asked = 0
        await store.refresh(atLeast: .zero) {
            asked += 1
            #expect(store.isRefreshing)
            await store.refresh(atLeast: .zero) { asked += 1; return .ok }
            return .ok
        }
        #expect(asked == 1 && !store.isRefreshing && taps.played == [.click])
        await store.refresh(atLeast: .zero) { nil }
        #expect(!store.isRefreshing && taps.played == [.click])
    }

    /// 主题色跟 iPhone；旧版本的快照里没有就是湖蓝。
    @Test func brandFollowsThePhone() {
        let (store, _) = store()
        #expect(store.brand == WatchPaper.defaultBrand)
        store.apply(WatchSnapshot(generated: .now, today: .today))
        #expect(store.brand == WatchPaper.defaultBrand)
        store.apply(WatchSnapshot(generated: .now, today: .today, brand: "#687A35"))
        #expect(store.brand == "#687A35")
    }

    /// 实况、视频各有角标，普通照片没有。
    @Test func kindBadges() {
        #expect(KindBadge.glyph(.photo) == nil && KindBadge.glyph(.video) == "glyph.video" && KindBadge.glyph(.livePhoto) == "glyph.live")
    }
}
