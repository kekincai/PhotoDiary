import SwiftUI

// MARK: 手表上的纸
//
// 和 iPhone 同一套东西的夜色：夜空的底、比底亮一层的纸卡、墨色的字，朱红只给“这一天写了”。
// 手表上那年今日和一篇日记是明信片的正面，口述是背面，这一周是一条七联的票，标签是荷札。

extension EnvironmentValues {
    /// iPhone 上选的主题色，提亮过，用来写字、描边。
    @Entry var brand: Color = .brand(hex: WatchPaper.defaultBrand)
    /// 垫在白字下面的主题色：不提亮，再压深一点，白字才够清楚。
    @Entry var brandGround: Color = WatchPaper.ground(hex: WatchPaper.defaultBrand)
}

enum WatchPaper {
    /// 湖蓝，和 iPhone 的默认一样。
    static let defaultBrand = "#2F6690"
    /// 纸卡：比夜空的底亮两层，小屏上也浮得出来（和深色的荷札同一种纸）。
    static let sheet = Color(red: 0.118, green: 0.165, blue: 0.231)
    /// 贴在纸卡或夜空上的票：再亮一层，齿孔才看得出。
    static let stamp = sheet.mix(with: .white, by: 0.12)
    static let radius: CGFloat = 6

    static func ground(hex: String) -> Color { Color(hex: hex).mix(with: .black, by: 0.12) }
}

extension Animation {
    /// 和 iPhone 的抽屉同一条弹簧。
    static let drawer = Animation.spring(response: 0.3, dampingFraction: 0.8)
}

extension View {
    /// 一页的底：夜空，不是纯黑。
    func watchPage() -> some View { containerBackground(Color.canvas, for: .navigation) }

    /// 垫一张纸卡：右下露一线纸的侧面，沿边一道细描边。
    func paperCard(radius: CGFloat = WatchPaper.radius) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius).fill(Color.ink.opacity(0.34)).offset(x: 0.5, y: 1)
            RoundedRectangle(cornerRadius: radius).fill(WatchPaper.sheet)
                .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Color.rim, lineWidth: 0.5) }
        }
    }
}

/// 三色的图标：图标自己是主角的地方用。
struct ToneGlyph: View {
    let name: String
    let size: CGFloat

    var body: some View {
        Image("glyph.\(name)")
            .font(.system(size: size, weight: .medium))
            .symbolRenderingMode(.palette)
            .foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
            .accessibilityHidden(true)
    }
}

/// 表上的一张照片；还没从 iPhone 传来时是一张空相纸。
struct WatchPicture: View {
    let id: String
    var radius: CGFloat = 3
    @Environment(WatchStore.self) private var store

    var body: some View {
        Color.tile
            .overlay {
                if let image = store.image(id) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    GeometryReader { proxy in
                        ToneGlyph(name: "empty.photo", size: min(proxy.size.width, proxy.size.height) * 0.42)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .opacity(0.6)
                    }
                }
            }
            .clipShape(.rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Color.photoRim, lineWidth: 0.5) }
    }
}

/// 视频、实况的小角标，压在照片上。
struct KindBadge: View {
    let kind: MediaKind
    var size: CGFloat = 12

    var body: some View {
        if let name = Self.glyph(kind) {
            Image("glyph.\(name)")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 2)
                .accessibilityLabel(kind == .video ? Text("视频") : Text("实况照片"))
        }
    }

    static func glyph(_ kind: MediaKind) -> String? {
        switch kind {
        case .photo: nil
        case .video: "video"
        case .livePhoto: "live"
        }
    }
}

// MARK: 按钮

/// 按下去：纸往下沉一点；减少动态效果时只变淡。
struct PaperPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}

/// 一页里最要紧的那一个动作：整块主题色，沿边印一道细框，和选中的荷札同一种印法。
struct BrandButton: ButtonStyle {
    @Environment(\.brandGround) private var ground
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                shape.fill(.black.opacity(0.45)).offset(y: 1)
                shape.fill(ground)
                RoundedRectangle(cornerRadius: 7.5, style: .continuous).strokeBorder(.white.opacity(0.32), lineWidth: 0.75).padding(3)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}

/// 次一等的动作：纸卡上的字。
struct SlipButton: ButtonStyle {
    var color: Color = .ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 40)
            .paperCard(radius: 10)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}

// MARK: 几样小东西

/// 段与段之间：一排短齿孔，中间写隔了多久。
struct SegmentTear: View {
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Holes()
            Text(verbatim: label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.meta)
                .fixedSize()
            Holes()
        }
        .padding(.vertical, 4)
    }
}

/// 一排短齿孔，横着或竖着。
struct Holes: View {
    var vertical = false
    var color = Color.meta.opacity(0.7)

    var body: some View {
        Canvas { context, size in
            let length = vertical ? size.height : size.width, count = max(1, Int(length / 5)), step = length / CGFloat(count)
            var path = Path()
            for i in 0..<count {
                let along = step * (CGFloat(i) + 0.5)
                let c = vertical ? CGPoint(x: size.width / 2, y: along) : CGPoint(x: along, y: size.height / 2)
                path.addEllipse(in: CGRect(x: c.x - 1.1, y: c.y - 1.1, width: 2.2, height: 2.2))
            }
            context.fill(path, with: .color(color))
        }
        .frame(width: vertical ? 4 : nil, height: vertical ? nil : 4)
        .accessibilityHidden(true)
    }
}

/// 写在横格上的字：有几行就画几道格。
struct RuledText: View {
    let text: String
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 15

    var body: some View {
        let pitch = (size * 1.45).rounded()
        Text(verbatim: text)
            .font(.system(size: size))
            .lineHeight(.exact(points: pitch))
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Canvas { context, canvas in
                    var path = Path()
                    for i in 1...max(1, Int((canvas.height / pitch).rounded())) {
                        path.move(to: CGPoint(x: 0, y: CGFloat(i) * pitch - 0.5))
                        path.addLine(to: CGPoint(x: canvas.width, y: CGFloat(i) * pitch - 0.5))
                    }
                    context.stroke(path, with: .color(Color.ink.opacity(0.2)), lineWidth: 0.75)
                }
            }
    }
}

/// 一枚小号的荷札：削去两角的纸，孔外一圈水色的补强纸，右下一线纸的侧面。
struct WatchTag: View {
    let name: String
    @Environment(\.brand) private var brand
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 22

    var body: some View {
        Text(verbatim: name)
            .font(.caption.weight(.semibold))
            .foregroundStyle(brand)
            .lineLimit(1)
            .padding(.leading, height * 0.62)
            .padding(.trailing, height * 0.36)
            .frame(height: height)
            .background {
                Canvas { context, size in
                    let h = size.height, sheet = Self.sheet(CGSize(width: size.width - 0.5, height: h - 1))
                    let hole = CGPoint(x: h * 0.29, y: (h - 1) / 2)
                    func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: hole.x - r, y: hole.y - r, width: r * 2, height: r * 2)) }
                    context.fill(sheet.applying(CGAffineTransform(translationX: 0.5, y: 1)), with: .color(Color.ink.opacity(0.4)))
                    context.drawLayer { layer in
                        layer.fill(sheet, with: .color(WatchPaper.sheet))
                        layer.stroke(sheet, with: .color(Color.rim), lineWidth: 1)
                        layer.fill(disc(h * 0.175), with: .color(Color.glyphTone))
                        layer.blendMode = .destinationOut
                        layer.fill(disc(h * 0.075), with: .color(.black))
                    }
                }
            }
            .accessibilityHidden(true)
    }

    private static func sheet(_ size: CGSize) -> Path {
        let w = size.width, h = size.height, c = h * 0.29
        return Path { path in
            path.addLines([CGPoint(x: c, y: 0), CGPoint(x: w, y: 0), CGPoint(x: w, y: h), CGPoint(x: c, y: h), CGPoint(x: 0, y: h - c), CGPoint(x: 0, y: c)])
            path.closeSubpath()
        }
    }
}

/// 一排排不下就换行。
struct TagFlow: Layout {
    var spacing: CGFloat = 5

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(frame: CGRect, index: Int)] {
        var out: [(CGRect, Int)] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let ideal = view.sizeThatFits(.unspecified), size = CGSize(width: min(ideal.width, width), height: ideal.height)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            out.append((CGRect(origin: CGPoint(x: x, y: y), size: size), i))
            x += size.width + spacing
            line = max(line, size.height)
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity, rows = rows(width, subviews)
        return CGSize(width: proposal.width ?? rows.map(\.frame.maxX).max() ?? 0, height: rows.map(\.frame.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (frame, i) in rows(bounds.width, subviews) {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

/// 整页只有一件事要说：一枚歪一点的小票，票下一句标题。
struct WatchTicket<Face: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let face: Face
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        let edge = StampEdge(radius: 2.6)
        VStack(spacing: 14) {
            face
                .clipShape(.rect(cornerRadius: 1))
                .padding(7)
                .frame(width: 84, height: 102)
                .background {
                    edge.fill(.black.opacity(0.5)).offset(x: 0.5, y: 2)
                    edge.fill(WatchPaper.stamp).overlay { edge.stroke(Color.rim, lineWidth: 0.5) }
                }
                .rotationEffect(.degrees(landed || reduceMotion ? -3 : -6))
                .scaleEffect(landed || reduceMotion ? 1 : 1.04)
                .animation(reduceMotion ? nil : .drawer, value: landed)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 6)
        .onAppear { landed = true }
    }
}
