import Photos
import SwiftUI

// 搜索页“地点”“时间”两排共用的：取图、按下、按名字算出来的小歪斜。票在 `PlaceStamp`，明信片在 `TimeBundle`。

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

extension View {
    /// 纸搁在页面上的一层轻投影；按下时贴着台面，投影收紧。
    func cardShadow(dark: Bool, pressed: Bool = false) -> some View {
        shadow(color: dark ? .black.opacity(0.4) : Color.ink.opacity(0.14), radius: pressed ? 1.5 : 3, y: pressed ? 0.5 : 1.5)
    }
}

nonisolated enum CardLean {
    /// 由名字算出 -1…1 之间的一个数：同一个名字每次都一样，不同的名字略有不同。`hashValue` 每次启动都变，不能用。
    static func value(_ name: String, salt: UInt64 = 0) -> Double {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325 ^ salt
        for byte in name.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        // 再搅一次：只差最后一个字的名字也分得开。
        hash = (hash ^ (hash >> 33)) &* 0xff51_afd7_ed55_8ccd
        hash ^= hash >> 33
        return Double(hash % 2001) / 1000 - 1
    }
}

/// 卡片跟着系统字号放大多少；再大一屏就放不下一张了。
nonisolated enum CardType {
    static let largest: CGFloat = 1.9
    static func scale(_ type: CGFloat) -> CGFloat { min(max(type, 1), largest) }
}

// MARK: 按下

extension EnvironmentValues {
    /// 正按着：纸贴着台面，看不见侧面。
    @Entry var cardPressed = false
}

/// 按下：纸件往下沉 1 点，侧面那一线厚度不见了。减少动态效果时只变淡。
struct CardPressStyle: ButtonStyle {
    static let sink: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .environment(\.cardPressed, down)
            .contentShape(.rect)
            .offset(y: down && !reduceMotion ? Self.sink : 0)
            .opacity(down && reduceMotion ? 0.75 : 1)
            .animation(down ? nil : .ticket, value: down)
    }
}

extension ButtonStyle where Self == CardPressStyle {
    static var card: CardPressStyle { CardPressStyle() }
}
