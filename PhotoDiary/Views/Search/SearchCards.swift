import Photos
import SwiftUI

// 搜索页“地点”“时间”两排共用的取图。按下、投影、按名字算出来的小歪斜各页的卡片都用，在 `CardPieces`；邮票在 `PlaceStamp`，定期券在 `TimePass`。

/// 卡片上那张照片的三种情形。取不到和还没取到分开：没取到之前是一块素底，取不到才换成画好的票面。
enum CardPicture {
    case loading, missing
    case photo(UIImage)

    var image: UIImage? { if case .photo(let image) = self { image } else { nil } }
    var isMissing: Bool { if case .missing = self { true } else { false } }
}

/// 取一张封面，交给里面的卡片去画。没有封面、照片库里已经没有这张、没有拿到图，都是 `missing`。
struct CardPhoto<Card: View>: View {
    let id: String?
    let pointSize: CGSize
    @ViewBuilder let card: (CardPicture) -> Card
    @State private var loaded: (id: String, picture: CardPicture)?
    @Environment(\.displayScale) private var scale

    private struct Request: Equatable { let id: String?, size: CGSize }
    private var pixels: CGSize { AssetImages.pixelSize(points: pointSize, scale: scale, cap: AssetImages.maxPixels) }

    private var picture: CardPicture {
        guard let id else { return .missing }
        if let loaded, loaded.id == id { return loaded.picture }
        // 解码缓存里已有的图直接用，滚回来不闪。
        return AssetImages.shared.cached(id, pixelSize: pixels, contentMode: .aspectFill).map(CardPicture.photo) ?? .loading
    }

    var body: some View {
        card(picture)
            .task(id: Request(id: id, size: pointSize)) {
                guard let id else { return }
                var found = false
                for await image in AssetImages.shared.images(for: id, pixelSize: pixels, contentMode: .aspectFill) {
                    found = true
                    withAnimation(.easeOut(duration: 0.2)) { loaded = (id, .photo(image)) }
                }
                if !found, !Task.isCancelled { loaded = (id, .missing) }
            }
    }
}

/// 照片铺满一块地方，内侧一圈细边；还没取到时是素底。
struct CardImage: View {
    let picture: CardPicture
    let size: CGSize

    var body: some View {
        Color.tile
            .overlay {
                if let image = picture.image {
                    Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5) }
    }
}
