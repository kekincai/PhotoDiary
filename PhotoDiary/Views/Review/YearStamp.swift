import SwiftUI

/// 一年的封面：一版邮票。齿孔边的相纸，上面是那一年的照片，年份和篇数印在下边的纸边上。
/// 回顾页和一年回顾的第一张是同一枚，只是大小不同（点开时从小的放大成大的），所以里面的尺寸都按宽度算。
/// 纸是实物，固定浅色，不跟深色模式（和分享图的相纸一样）。
struct YearStamp<Photo: View>: View {
    let review: YearInReview
    var width: CGFloat = 166
    /// 166 宽时齿孔的半径。
    static var edge: CGFloat { 3 }
    /// 照片 id 和这一格的大小。
    @ViewBuilder let photo: (String, CGSize) -> Photo

    /// 照片够四张就排成四方连，票与票之间一排齿孔；不够就一张大的。
    static func photos(in review: YearInReview) -> [String] {
        review.mosaic.count >= 4 ? Array(review.mosaic.prefix(4)) : [review.cover]
    }

    var body: some View {
        let k = width / 166, edge = StampEdge(radius: Self.edge * k)
        VStack(spacing: 0) {
            photos(size: CGSize(width: 142 * k, height: 148 * k), gap: 5 * k)
            caption(k)
                .padding(.horizontal, 1 * k)
                .frame(maxHeight: .infinity)
        }
        .padding([.horizontal, .top], 12 * k)
        .padding(.bottom, 4 * k)
        .frame(width: width, height: 220 * k)
        .background {
            edge.fill(SharePaper.color)
                // 纸和页面差不多白，齿孔边靠这一圈细线看出来。
                .overlay { edge.stroke(Color.ink.opacity(0.18), lineWidth: 0.5) }
        }
        .environment(\.colorScheme, .light)
        // 外面加的投影跟着整枚票走，不落在照片和字上。
        .compositingGroup()
    }

    private func photos(size: CGSize, gap: CGFloat) -> some View {
        let ids = Self.photos(in: review), side = ids.count == 4 ? 2 : 1
        let cell = side == 1 ? size : CGSize(width: (size.width - gap) / 2, height: (size.height - gap) / 2)
        return Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(0..<side, id: \.self) { row in
                GridRow {
                    ForEach(0..<side, id: \.self) { column in
                        photo(ids[row * side + column], cell)
                            .frame(width: cell.width, height: cell.height)
                            .clipped()
                    }
                }
            }
        }
        .overlay { if side == 2 { PerforationLines(columns: 2, rows: 2, radius: gap * 0.24) } }
    }

    private func caption(_ k: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
            Text(verbatim: String(review.year))
                .font(.diary(22 * k, bold: true, relativeTo: .title2))
                .foregroundStyle(Color.ink)
            Spacer(minLength: 0)
            Text("\(review.count) 篇")
                .font(.numeral(13 * k, weight: .semibold, relativeTo: .footnote))
                .foregroundStyle(Color.meta)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        // 印在固定大小的纸边上，不能无限变大；篇数读屏会念。
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
