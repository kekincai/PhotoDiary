import SwiftUI

/// 地图上的一枚票：照片在上，下面的纸边像面值一样印着字——一篇印哪天，几篇印篇数。
nonisolated struct MapStampLayout: Equatable {
    static let photo: CGFloat = 46, border: CGFloat = 4, foot: CGFloat = 14
    static let size = CGSize(width: photo + border * 2, height: border + photo + foot)
    static let tooth: CGFloat = 1.7

    /// 叠在后面的一枚歪多少、错开多少。两枚一大一小、往两边错，不对称：对称了像一枚毛边的票。
    struct Under: Equatable { let angle: Double, x: CGFloat, y: CGFloat }
    /// 两篇一枚，三篇起两枚。
    static func under(_ count: Int) -> [Under] {
        Array([Under(angle: 7, x: 1.5, y: -1), Under(angle: -4, x: -2, y: 2)].prefix(max(0, min(count - 1, 2))))
    }
}

/// 几篇并在一起是一小摞。
///
/// 放大、拖动时几十个点一起重画：齿孔的轮廓只算一次，投影画在纸的填色里（不另起一层离屏渲染），叠在后面的不取照片。
struct MapStamp: View {
    let cluster: MapCluster
    let namespace: Namespace.ID?
    /// 连票上抬起的那一处：离纸远一点，大一号。
    var raised = false
    /// 抬起来的只数它那一处的，并进来的别处不算。
    var count: Int? = nil
    /// 底下是苹果的街道，比自己画的花：影子加深一档，票才立得起来。
    var onStreets = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardPressed) private var pressed

    /// 齿孔这么小的时候，四个角上会剩一根细须：圆角裁掉。
    private static let outline = StampEdge(radius: MapStampLayout.tooth).path(in: CGRect(origin: .zero, size: MapStampLayout.size))
        .intersection(Path(roundedRect: CGRect(origin: .zero, size: MapStampLayout.size), cornerRadius: 3.5))

    var body: some View {
        ZStack {
            ForEach(Array(MapStampLayout.under(cluster.count).enumerated()).reversed(), id: \.offset) { _, under in
                paper
                    .rotationEffect(.degrees(under.angle))
                    .offset(x: under.x, y: under.y)
            }
            paper
                .overlay(alignment: .top) {
                    AssetImage(id: cluster.lead.id, pointSize: CGSize(width: MapStampLayout.photo, height: MapStampLayout.photo))
                        .frame(width: MapStampLayout.photo, height: MapStampLayout.photo)
                        .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5) }
                        .padding(.top, MapStampLayout.border)
                }
                .overlay(alignment: .bottom) {
                    value.foregroundStyle(TimePass.navy)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: MapStampLayout.photo, height: MapStampLayout.foot - 1)
                        .padding(.bottom, 1)
                }
                .zoomSource(cluster.lead.id, in: opensEntry ? namespace : nil, cornerRadius: 0)
        }
        // 按着的时候从图上拿起来。
        .scaleEffect(raised ? 1.14 : 1, anchor: .bottom)
        .offset(y: raised ? -7 : pressed ? -5 : 0)
    }

    private var value: Text {
        (count ?? cluster.count) > 1
            ? Text(FaceValue.text(String(localized: "\(count ?? cluster.count) 篇", bundle: .app, locale: .app), large: 12, small: 8))
            : Text(verbatim: DiaryDates.postmark(cluster.lead.displayDate)).font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
    }

    /// 夜里也是白边的邮票，只压暗一点：照片才像贴在图上的票，齿孔和叠着的几枚也看得清。
    fileprivate static let paper = Color(UIColor { @Sendable trait in
        trait.userInterfaceStyle == .dark ? UIColor(red: 0.80, green: 0.83, blue: 0.86, alpha: 1) : UIColor(red: 1, green: 1, blue: 0.996, alpha: 1)
    })

    /// 一枚压着一枚时分得开的一线。
    fileprivate static let edge = Color(UIColor { @Sendable trait in
        trait.userInterfaceStyle == .dark ? UIColor(red: 0.05, green: 0.09, blue: 0.16, alpha: 0.4) : UIColor(red: 0.09, green: 0.15, blue: 0.27, alpha: 0.2)
    })

    private var up: Bool { pressed || raised }

    private var paper: some View {
        Self.outline
            .fill(Self.paper.shadow(.drop(color: .black.opacity((scheme == .dark ? 0.5 : 0.24) + (onStreets ? 0.16 : 0)), radius: (up ? 6 : 3) + (onStreets ? 2 : 0), y: (up ? 6 : 1.5) + (onStreets ? 1.5 : 0))))
            .overlay { Self.outline.stroke(Self.edge, lineWidth: 0.5) }
            .frame(width: MapStampLayout.size.width, height: MapStampLayout.size.height)
    }

    /// 点了直接进详情的才是 zoom 的来源；放大地图、进地点页的不是。
    private var opensEntry: Bool {
        if case .open = cluster.action { true } else { false }
    }
}

/// 贴在行程连票上的一枚：和图上的是同一种纸、同一种齿孔，小一号；篇数和日期印在票上了，它只有照片。
struct StuckStamp: View {
    let id: String
    let type: CGFloat
    @Environment(\.colorScheme) private var scheme

    static let photo = CGSize(width: 40, height: 47), border: CGFloat = 3.5
    private static let outline: Path = {
        let box = CGRect(x: 0, y: 0, width: photo.width + border * 2, height: photo.height + border * 2)
        return StampEdge(radius: 1.5).path(in: box).intersection(Path(roundedRect: box, cornerRadius: 3))
    }()

    var body: some View {
        let photo = CGSize(width: Self.photo.width * type, height: Self.photo.height * type), outline = Self.outline.applying(CGAffineTransform(scaleX: type, y: type))
        outline.fill(MapStamp.paper.shadow(.drop(color: .black.opacity(scheme == .dark ? 0.45 : 0.2), radius: 1.2, y: 0.8)))
            .overlay { outline.stroke(MapStamp.edge, lineWidth: 0.5) }
            .overlay {
                AssetImage(id: id, pointSize: photo)
                    .frame(width: photo.width, height: photo.height)
                    .clipped()
                    .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5) }
            }
            .frame(width: photo.width + Self.border * 2 * type, height: photo.height + Self.border * 2 * type)
    }
}
