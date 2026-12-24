import SwiftUI

/// “删除照片…”：先在 App 里确认，再由系统确认，删完配一次 warning 触感。详情页的“更多”和长按菜单共用这一份。
/// 确认框从挂着它的视图上长出来。
struct PhotoDeletion: ViewModifier {
    let id: String
    /// 每加一问一次。
    let ask: Int
    var onDeleted: () -> Void = {}
    /// 没删成的原因（用户自己在系统确认里取消的不算）。
    let onFailure: (String) -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @State private var confirming = false

    func body(content: Content) -> some View {
        content
            .onChange(of: ask, initial: true) { if ask > 0 { confirming = true } }
            .confirmationDialog("删除这张照片？", isPresented: $confirming, titleVisibility: .visible) {
                Button("删除照片和日记", role: .destructive) { delete() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("日记写在这张照片的说明里，删除照片后日记也会一起删除。照片会移到“最近删除”。")
            }
    }

    private func delete() {
        Task {
            do {
                try await store.delete(id: id)
                onDeleted()
                router.warn()
            } catch {
                // 用户在系统确认里取消也会走到这里，不提示。
                if !error.isUserCancellation { onFailure(error.localizedDescription) }
            }
        }
    }
}
