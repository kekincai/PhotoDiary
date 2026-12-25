import SwiftUI

/// 说到这一篇的原件时怎么称呼：视频叫“视频”，照片和实况照片都叫“照片”。
/// 菜单、确认、提示、旁白都从这里取，别处不再自己判断。
struct MediaWords {
    let kind: MediaKind

    init(_ kind: MediaKind) { self.kind = kind }

    private func pick(photo: String, video: String) -> String { kind == .video ? video : photo }

    var name: String {
        pick(photo: String(localized: "照片", bundle: .app, locale: .app),
             video: String(localized: "视频", bundle: .app, locale: .app))
    }

    // MARK: 删除

    var delete: String {
        pick(photo: String(localized: "删除照片…", bundle: .app, locale: .app),
             video: String(localized: "删除视频…", bundle: .app, locale: .app))
    }

    var deleteQuestion: String {
        pick(photo: String(localized: "删除这张照片？", bundle: .app, locale: .app),
             video: String(localized: "删除这段视频？", bundle: .app, locale: .app))
    }

    var deleteNote: String {
        pick(photo: String(localized: "日记写在这张照片的说明里，删除照片后日记也会一起删除。照片会移到“最近删除”。", bundle: .app, locale: .app),
             video: String(localized: "日记写在这段视频的说明里，删除视频后日记也会一起删除。视频会移到“最近删除”。", bundle: .app, locale: .app))
    }

    var deleteConfirm: String {
        pick(photo: String(localized: "删除照片和日记", bundle: .app, locale: .app),
             video: String(localized: "删除视频和日记", bundle: .app, locale: .app))
    }

    // MARK: 写

    var clearQuestion: String {
        pick(photo: String(localized: "清除这张照片的说明？", bundle: .app, locale: .app),
             video: String(localized: "清除这段视频的说明？", bundle: .app, locale: .app))
    }

    var appendPrompt: String {
        pick(photo: String(localized: "过了些日子，再看这张照片…", bundle: .app, locale: .app),
             video: String(localized: "过了些日子，再看这段视频…", bundle: .app, locale: .app))
    }

    var sharedNote: String {
        pick(photo: String(localized: "这张照片在共享图库中，其他成员可能看到这段日记", bundle: .app, locale: .app),
             video: String(localized: "这段视频在共享图库中，其他成员可能看到这段日记", bundle: .app, locale: .app))
    }
}

extension LocalizedStringKey {
    /// 已经按界面语言取好的字，交给只收 `LocalizedStringKey` 的菜单、便笺按钮：查不到同名的词条，原样显示。
    static func ready(_ text: String) -> LocalizedStringKey { LocalizedStringKey(text) }
}

extension DiaryEntry {
    var words: MediaWords { MediaWords(mediaKind) }
}
