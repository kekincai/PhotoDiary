import SwiftUI

/// 卡片右上角“贴邮票处”：这篇的照片做成一枚邮票，左下角压着邮戳。
enum EditorStamp {
    static let size = CGSize(width: 64, height: 80)
    static let tilt: Angle = .degrees(2)
    /// 离卡的上边和右边。
    static let margin: CGFloat = 14

    /// 邮票的中心，从卡的右上角量（x 往左是负的）。
    static let center = CGPoint(x: -margin - size.width / 2, y: margin + size.height / 2)
    /// 邮戳压着邮票的左下角。
    static let mark = CGPoint(x: center.x - size.width / 2 - 5, y: center.y + size.height / 2 - 10)
    /// 正文要让开多大一块，从卡的右上角量起；右边、下边各留一点气口。
    static let reserved = CGSize(width: -mark.x + Postmark.diameter / 2 + 8, height: mark.y + Postmark.diameter / 2)

    /// 票纸：深色下比卡亮一截，白边和齿孔才看得出来。
    static func paper(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.paperCard.mix(with: .ink, by: 0.3) : .paperCard
    }

    static func page() -> RuledPage {
        var page = RuledPage()
        page.reserve(reserved)
        return page
    }
}

/// 照片做的邮票：齿孔边的纸，四周一圈白边。
struct PhotoStamp: View {
    let assetID: String
    /// 照片多大；邮票比它大一圈白边。
    let photo: CGSize
    var border: CGFloat = 5
    var hole: CGFloat = 1.9
    var allowNetwork = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let edge = StampEdge(radius: hole)
        AssetImage(id: assetID, allowNetwork: allowNetwork, pointSize: photo)
            .frame(width: photo.width, height: photo.height)
            .clipShape(.rect(cornerRadius: 0.5))
            .padding(border)
            .background {
                edge.fill(EditorStamp.paper(scheme))
                    .overlay { edge.stroke(Color.rim, lineWidth: 0.5) }
                    .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.22), radius: 2, y: 1)
            }
    }
}

/// 揭起来看的那枚邮票：完整的照片，白边上一行拍摄时间和地点。
struct LiftedStamp: View {
    let assetID: String
    let ratio: CGFloat
    let caption: String
    /// 地方比它大时靠哪边放。
    var alignment: Alignment = .center
    @Environment(\.colorScheme) private var scheme

    static let border: CGFloat = 12
    static let captionHeight: CGFloat = 34

    var body: some View {
        GeometryReader { geo in
            let room = CGSize(width: max(1, geo.size.width - Self.border * 2), height: max(1, geo.size.height - Self.border - Self.captionHeight))
            let width = min(room.width, room.height * ratio), edge = StampEdge(radius: 4)
            VStack(spacing: 0) {
                AssetImage(id: assetID, allowNetwork: true, pointSize: CGSize(width: width, height: width / ratio))
                    .frame(width: width, height: width / ratio)
                    .clipShape(.rect(cornerRadius: 1))
                Text(caption)
                    .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: width)
                    .frame(height: Self.captionHeight)
            }
            .padding([.horizontal, .top], Self.border)
            .background {
                edge.fill(EditorStamp.paper(scheme))
                    .overlay { edge.stroke(Color.rim, lineWidth: 0.5) }
                    .shadow(color: .black.opacity(0.22), radius: 10, y: 5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
