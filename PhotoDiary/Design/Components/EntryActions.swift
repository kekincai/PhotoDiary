import CoreLocation
import SwiftUI
import UIKit

/// 长按一篇日记：预览照片和标题，可以直接追加感想、编辑、分享、拷贝文字、在地图上看、删除照片（视频）。
/// 没有“在照片 App 中打开”：系统没有公开的方式跳到某一张照片，只能打开照片 App 的首页。
/// 列表卡片、日历格子、照片网格都挂这一个。
struct EntryContextMenu: ViewModifier {
    let entry: DiaryEntry
    @Environment(Router.self) private var router
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand
    /// 点了几次删除。
    @State private var askDelete = 0

    func body(content: Content) -> some View {
        content
            // 确认框从这一篇上长出来。点过才挂上：每一行、每一格都带一个确认框太重。
            .background { if askDelete > 0 { EntryDeletion(id: entry.id, kind: entry.mediaKind, ask: askDelete) } }
            // 长按菜单里的操作，VoiceOver 用户上下轻扫就能选到，不用先打开菜单。
            .accessibilityAction(named: Text("追加感想")) {
                router.editor = EditorRequest(assetID: entry.id, mode: .append)
            }
            .accessibilityAction(named: Text("编辑")) {
                router.editor = EditorRequest(assetID: entry.id, mode: .edit)
            }
            .accessibilityActions {
                Button("拷贝文字") { copyText() }
                if entry.coordinate != nil { Button("在地图上看") { router.showOnMap(entry.id) } }
                Button(entry.words.delete) { askDelete += 1 }
            }
            .paperContextMenu(items: { items }) { _ in EntryPreview(entry: entry) }
    }

    private var items: [PaperMenuItem] {
        let shared = SharedDiary(entry: entry, brand: brand, store: store)
        var out: [PaperMenuItem] = [
            .action("追加感想", glyph: "append") { router.editor = EditorRequest(assetID: entry.id, mode: .append) },
            .action("编辑", glyph: "edit") { router.editor = EditorRequest(assetID: entry.id, mode: .edit) },
            .divider,
            .system("分享", glyph: "share") { row in
                AnyView(ShareLink(item: shared, preview: SharePreview(entry.title, image: shared)) { row })
            },
            .action("拷贝文字", glyph: "doc") { copyText() },
        ]
        if entry.coordinate != nil {
            out.append(.action("在地图上看", glyph: "map") { router.showOnMap(entry.id) })
        }
        out += [.divider, .action(.ready(entry.words.delete), glyph: "trash", destructive: true) { askDelete += 1 }]
        return out
    }

    private func copyText() { UIPasteboard.general.string = entry.copyText }
}

extension DiaryEntry {
    /// “拷贝文字”：详情页上读到的整篇正文，段与段之间空一行。段尾单独的标签和写作日期行不带；
    /// 只有标签的日记就拷那行标签。
    var copyText: String {
        let body = displaySegments
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        return body.isEmpty ? tagLine : body
    }
}

/// 长按菜单里的删除：确认、没删成的提示都在这儿；删成了这一行自己就没了。
private struct EntryDeletion: View {
    let id: String
    let kind: MediaKind
    let ask: Int
    @State private var errorMessage: String?

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .modifier(PhotoDeletion(id: id, kind: kind, ask: ask, onFailure: { errorMessage = $0 }))
            .noteDialog("没有完成", isPresented: .constant(errorMessage != nil), message: Text(errorMessage ?? ""),
                        actions: [.stay("好") { errorMessage = nil }])
            .sensoryFeedback(.error, trigger: errorMessage) { _, new in new != nil }
    }
}

/// 长按时浮起来的那一张：和详情页一样的明信片，照片下面的纸上写着日期和第一句。
struct EntryPreview: View {
    let entry: DiaryEntry

    var body: some View {
        // 很长、很扁的照片裁一点，纸上才放得下字。
        let ratio = min(max(entry.aspectRatio, 0.75), 1.9)
        let layout = PostcardLayout(viewport: CGSize(width: 320 + (Metrics.page - 4) * 2, height: 520), ratio: ratio)
        VStack(alignment: .leading, spacing: 0) {
            // 票上只是一轮红日：底下那一页也许已经盖着刻字的印。
            Postcard(entry: entry, layout: layout, carved: false) {
                Color.clear.overlay { AssetImage(id: entry.id, allowNetwork: true) }
            }
            VStack(alignment: .leading, spacing: Metrics.Spacing.xs) {
                Text(metaLine)
                    .font(.footnote.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                Text(entry.title.isEmpty ? entry.preview : entry.title)
                    .font(.diary(18, bold: true, relativeTo: .headline))
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
            }
            .padding(.horizontal, PostcardLayout.margin)
            .padding(.top, 12)
            // 票条压着下沿，字让开。
            .padding(.bottom, 24)
            .frame(width: layout.card.width, alignment: .leading)
            // 接着同一张纸：盖住照片那张卡自己的下边。
            .background(Color.paperCard)
            .padding(.top, -6)
        }
        .background(Color.paperCard)
    }

    private var metaLine: String {
        [DiaryDates.fullWithWeekday(entry.displayDate), entry.placeName].compactMap { $0 }.joined(separator: " · ")
    }
}

extension View {
    func entryContextMenu(_ entry: DiaryEntry) -> some View {
        modifier(EntryContextMenu(entry: entry))
    }
}
