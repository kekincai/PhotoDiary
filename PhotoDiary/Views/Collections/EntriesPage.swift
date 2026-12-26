import SwiftUI

/// 一组日记的页面：某个标签、某个地点、某一天。大标题写在内容里，下面是明信片（`PostcardList`）。
/// 横着的 iPad 上标题挪到返回钮那一行，日记和日记列表一样排版面：头条在左，后面几篇叠在右。
struct EntriesPage<Empty: View>: View {
    let title: String
    var subtitle: Text? = nil
    var tag = false
    var rounded = false
    let entries: [DiaryEntry]
    /// 整页都是同一天时不要版铭。
    var plates = true
    @ViewBuilder var empty: Empty
    @State private var viewport: CGSize = .zero

    private var months: Int { Set(entries.map { $0.day.year * 12 + $0.day.month }).count }

    var body: some View {
        let spread = viewport.width >= SpreadLayout.spreadWidth
        ScrollView {
            // 标题和版铭挨着的时候，只有一个月的不再写一遍篇数：版铭的票根上有。
            PageTitle(title: title, subtitle: spread && plates && months == 1 ? nil : subtitle, tag: tag, rounded: rounded, inline: spread)
            PostcardList(entries: entries, plates: plates, viewportHeight: spread ? viewport.height : nil)
                .padding(.top, spread ? Metrics.Spacing.l : plates ? Metrics.Spacing.xl : Metrics.Spacing.m)
                .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { viewport = $0 }
        .reachesTop(spread)
        .overlay { if entries.isEmpty { empty } }
    }
}
