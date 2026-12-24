import CoreLocation
import SwiftUI
import UIKit

/// 长按一篇日记：预览照片和标题，可以直接追加感想、编辑、分享、拷贝文字、在地图上看、删除照片。
/// 没有“在照片 App 中打开”：系统没有公开的方式跳到某一张照片，只能打开照片 App 的首页。
/// 列表卡片、日历格子、照片网格都挂这一个。
struct EntryContextMenu: ViewModifier {
    let entry: DiaryEntry
    @Environment(Router.self) private var router
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand
    /// 点了几次“删除照片…”。
    @State private var askDelete = 0

    func body(content: Content) -> some View {
        content
            // 确认框从这一篇上长出来。点过才挂上：每一行、每一格都带一个确认框太重。
            .background { if askDelete > 0 { EntryDeletion(id: entry.id, ask: askDelete) } }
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
                Button("删除照片…") { askDelete += 1 }
            }
            .contextMenu {
            Button("追加感想", menuGlyph: "append") {
                router.editor = EditorRequest(assetID: entry.id, mode: .append)
            }
            Button("编辑", menuGlyph: "edit") {
                router.editor = EditorRequest(assetID: entry.id, mode: .edit)
            }
            Divider()
            let shared = SharedDiary(entry: entry, brand: brand, store: store)
            ShareLink(item: shared, preview: SharePreview(entry.title, image: shared)) {
                Label { Text("分享") } icon: { Image.bridged("share") }
            }
            Button("拷贝文字", menuGlyph: "doc") { copyText() }
            if entry.coordinate != nil {
                Button("在地图上看", menuGlyph: "map") { router.showOnMap(entry.id) }
            }
            Divider()
            Button("删除照片…", menuGlyph: "trash", role: .destructive) { askDelete += 1 }
        } preview: {
            EntryPreview(entry: entry)
        }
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
    let ask: Int
    @State private var errorMessage: String?

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .modifier(PhotoDeletion(id: id, ask: ask, onFailure: { errorMessage = $0 }))
            .alert("没有完成", isPresented: .constant(errorMessage != nil)) {
                Button("好") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .sensoryFeedback(.error, trigger: errorMessage) { _, new in new != nil }
    }
}

/// 上下文菜单的预览：照片按原比例，下面一行日期和标题。
private struct EntryPreview: View {
    let entry: DiaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Spacing.m) {
            Color.clear
                .aspectRatio(min(max(entry.aspectRatio, 0.75), 1.6), contentMode: .fit)
                .overlay { AssetImage(id: entry.id, allowNetwork: true) }
                .clipShape(.rect(cornerRadius: Metrics.Radius.photo, style: .continuous))
                // 照片贴在纸上，四周留一圈纸边。
                .padding([.horizontal, .top], Metrics.mat)
            VStack(alignment: .leading, spacing: Metrics.Spacing.xs) {
                Text(metaLine)
                    .font(.footnote.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                if !entry.title.isEmpty {
                    Text(entry.title)
                        .font(.diary(18, bold: true, relativeTo: .headline))
                        .foregroundStyle(Color.ink)
                        .lineLimit(2)
                }
                if !entry.preview.isEmpty {
                    Text(entry.preview)
                        .font(.diary(15, relativeTo: .subheadline))
                        .lineSpacing(5)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(3)
                }
            }
            .padding(.horizontal, Metrics.Spacing.l)
            .padding(.bottom, Metrics.Spacing.l)
        }
        .frame(width: 320)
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
