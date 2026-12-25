import SwiftUI

/// 左上角的图名票：几处、几篇，点了回到全部地点。有票跑出屏幕时右边多出一截票根。
struct MapTitleTicket: View {
    let places: Int
    let count: Int
    /// 有票跑出屏幕了。
    let away: Bool
    let home: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: home) { face }
            .buttonStyle(.card)
            .accessibilityLabel(Text(verbatim: summary))
            .accessibilityHint(Text("显示全部地点"))
        .animation(reduceMotion ? nil : .move, value: away)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var parts: [String] {
        [String(localized: "\(places) 处", bundle: .app, locale: .app), String(localized: "\(count) 篇", bundle: .app, locale: .app)]
    }
    private var summary: String { parts.joined(separator: " · ") }

    private var face: some View {
        let pieces = parts.map { FaceValue.text($0, large: 17, small: 11) }
        var dot = AttributedString("  ·  ")
        dot.font = .system(size: 11, weight: .bold)
        return TicketFace(text: pieces[0] + dot + pieces[1], away: away)
    }

    /// 票根的宽度从纸的总宽算：抽出来、收回去的每一帧都是一张完整的票。
    private struct Drawing: PaperDrawing, Equatable {
        let stub: CGFloat, body: CGFloat
        let inks: PaperInks
        let pixel: CGFloat

        func marks(in size: CGSize) -> [TagDrawing.Mark] {
            let out = size.width - body
            return SlipDrawing(radius: 4, leading: stub, trailing: body > 0 && out > 7 ? out : nil, inks: inks, pixel: pixel).marks(in: size)
        }
    }

    private struct TicketFace: View {
        let text: AttributedString
        let away: Bool
        @State private var width: CGFloat = 0
        @Paper private var stock
        @Environment(\.colorScheme) private var scheme
        @ScaledMetric(relativeTo: .footnote) private var stub: CGFloat = 34

        var body: some View {
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    Image.bridged("map").renderingMode(.template)
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: stub)
                    Text(text)
                        .lineLimit(1)
                        .padding(.horizontal, 13)
                }
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
                // 从票后面抽出来的一截。
                Image.bridged("map.all").renderingMode(.template)
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: stub)
                    .frame(width: away ? stub : 0, alignment: .trailing)
                    .clipped()
                    .opacity(away ? 1 : 0)
            }
            .foregroundStyle(Color.ink)
            .frame(height: 38)
            .background {
                PaperCanvas(drawing: Drawing(stub: stub, body: width, inks: stock(), pixel: stock.pixel)).equatable()
                    .cardShadow(dark: scheme == .dark)
            }
            .contentShape(.rect)
        }
    }
}
