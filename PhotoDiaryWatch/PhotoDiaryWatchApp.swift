import SwiftUI

/// Apple Watch 上的照片日记：回看最近的日记和那年今日，给还没写的照片口述一段。
/// 表上没有照片库，所有内容都是 iPhone 发来的快照；口述的内容发回 iPhone 写进照片说明。
@main
struct PhotoDiaryWatchApp: App {
    @State private var store = WatchStore.shared

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environment(store)
                .watchBrand(store.brand)
                .task { store.start() }
        }
    }
}

extension View {
    /// 强调色跟 iPhone 上选的主题色。导航标题例外：watchOS 只认资源里的 AccentColor，那里放的是墨色，和 iPhone 的标题一样。
    func watchBrand(_ hex: String) -> some View {
        environment(\.brand, .brand(hex: hex))
            .environment(\.brandGround, WatchPaper.ground(hex: hex))
            .tint(.brand(hex: hex))
    }
}
