import SwiftUI

// 各页的卡片（日记的明信片和地图票、搜索的邮票和定期券、回顾的回忆卡和标签栏）共用的：投影、按下、跟着字号放大多少、按名字算出来的小歪斜。

extension View {
    /// 纸搁在页面上的一层轻投影；按下时贴着台面，投影收紧。
    func cardShadow(dark: Bool, pressed: Bool = false) -> some View {
        shadow(color: dark ? .black.opacity(0.4) : Color.ink.opacity(0.14), radius: pressed ? 1.5 : 3, y: pressed ? 0.5 : 1.5)
    }
}

extension View {
    /// 明信片的纸：白卡，下沿露一线厚度，一层轻投影。列表里的卡和详情页的背面是同一张。
    func postcardPaper(pressed: Bool = false) -> some View { modifier(PostcardPaper(pressed: pressed)) }
}

private struct PostcardPaper: ViewModifier {
    let pressed: Bool
    @Paper private var stock
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let inks = stock(), dark = scheme == .dark
        content.background {
            ZStack {
                if !pressed { RoundedRectangle(cornerRadius: 3).fill(inks.edge).offset(y: 1) }
                RoundedRectangle(cornerRadius: 3).fill(inks.ticket(dark: dark))
            }
            .compositingGroup()
            .cardShadow(dark: dark, pressed: pressed)
        }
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

extension EnvironmentValues {
    /// iPad 那么宽的屏幕上纸件再放大多少，乘在 `CardType.scale` 上：回顾页的七联票、空白明信片、荷札，搜索页的地点票、定期券。别处是 1。
    @Entry var paperGrowth: CGFloat = 1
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
