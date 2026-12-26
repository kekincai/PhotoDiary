import SwiftUI

/// 地图的图名，印在图的左上角：几处，和列表顶上的月份一样大的字，跟着“几篇”的小票根（`CountStub`）。四种视图顶上是同一种写法。
/// 字直接落在图上，不垫纸；底下描一圈陆地的颜色，和图上的地名一样，海岸线从底下过时还读得清。不收点按，地图照样能拖。
struct MapTitle: View {
    let places: Int
    let count: Int
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let land = Color(CoastInks(dark: scheme == .dark, high: contrast == .increased).land)
        HStack(alignment: .lastTextBaseline, spacing: 12) {
            name(Color.ink)
                .background {
                    ZStack {
                        // 两圈：外面一圈盖住笔画之间露出来的海岸线。
                        ForEach(0..<28, id: \.self) { i in
                            let inner = i < 12, a = Double(inner ? i : i - 12) / (inner ? 12 : 16) * 2 * .pi, r = inner ? 1.8 : 3.4
                            name(land).offset(x: cos(a) * r, y: sin(a) * r)
                        }
                    }
                }
            CountStub(count: count)
        }
        .fixedSize()
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [String(localized: "\(places) 处", bundle: .app, locale: .app),
                                            String(localized: "\(count) 篇", bundle: .app, locale: .app)].joined(separator: " · ")))
        .accessibilityAddTraits(.isStaticText)
    }

    private func name(_ ink: Color) -> some View {
        Text("\(places) 处")
            .font(.diary(30, bold: true, relativeTo: .title))
            .foregroundStyle(ink)
            .lineLimit(1)
    }
}
