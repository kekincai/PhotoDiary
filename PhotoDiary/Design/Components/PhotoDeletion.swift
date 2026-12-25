import SwiftUI

/// “删除照片…”“删除视频…”（措辞见 `MediaWords`）：先在 App 里说清日记也会跟着没了（系统那一问只说照片），再由系统确认，删完配一次 warning 触感。
/// 详情页的“更多”和长按菜单共用这一份。
struct PhotoDeletion: ViewModifier {
    let id: String
    let kind: MediaKind
    /// 每加一问一次。
    let ask: Int
    var onDeleted: () -> Void = {}
    /// 没删成的原因（用户自己在系统确认里取消的不算）。
    let onFailure: (String) -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @State private var confirming = false

    func body(content: Content) -> some View {
        let words = MediaWords(kind)
        content
            .onChange(of: ask, initial: true) { if ask > 0 { confirming = true } }
            .noteDialog(Text(verbatim: words.deleteQuestion), isPresented: $confirming,
                        message: Text(verbatim: words.deleteNote), actions: [
                .destructive(.ready(words.deleteConfirm)) { delete() },
                .stay("取消"),
            ])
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
