import SwiftUI

// 设置页上从邮局搬来的几样东西：顶上的明信片样张、主题色的一版小邮票、取件时间牌、页尾的日戳。

// MARK: 明信片样张

/// 设置顶上的样张：和详情页一样的一张明信片，缩小、斜着放。它是活的：换深浅色、主题色时，
/// 纸边、纸边上那枚标签、邮票里的太阳都跟着变。只是给人看的，不能点。
struct SamplePostcardHeader: View {
    /// 占这一栏多宽，最宽多少。分两栏时一栏比手机窄不了多少，样张占得满一些。
    var share: CGFloat = 0.68
    var widest: CGFloat = 300
    @State private var page: CGFloat = 358

    var body: some View {
        SamplePostcard(width: min(page * share, widest), tag: true)
            // 先画成一张图再转，斜边不起锯齿；四周留出投影的地方。
            .padding(12)
            .drawingGroup()
            .padding(-12)
            .rotationEffect(.degrees(-2))
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { page = $0 }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 示例日记的明信片：样片嵌在纸卡里，右上贴一枚小邮票、压一枚邮戳（和 `Postcard` 同一套件）。
/// 示例是写死在包里的，不读相册、不进索引。
struct SamplePostcard: View {
    let width: CGFloat
    /// 下边的纸边上挂不挂示例的标签（荷札）。
    var tag = false
    @Environment(\.colorScheme) private var colorScheme

    /// 样片是 3:2。
    private static let ratio: CGFloat = 1.5

    var body: some View {
        let sample = CaptionSample.current
        // 按手机上那张明信片（约 366 宽）缩小，邮票和邮戳别缩得认不出来。
        let scale = min(max(width / 366, 0.8), 1.5)
        let margin = (PostcardLayout.margin * min(scale, 1)).rounded()
        let photo = CGSize(width: max(width - margin * 2, 1), height: (max(width - margin * 2, 1) / Self.ratio).rounded())
        // 钢印和 `PostcardLayout` 一样压在邮票上：印心落在邮票的下沿。只压它碰到的邮票、照片和卡纸。
        let seal = CGPoint(x: photo.width + margin * 2 - (6 + PostageStamp.size.width / 2 - 2) * scale, y: (6 + PostageStamp.size.height) * scale), sealSide = 46 * scale
        VStack(spacing: 0) {
            Image("CaptionSample")
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: photo.width, height: photo.height)
                .clipShape(.rect(cornerRadius: 2))
                .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Color.photoRim, lineWidth: 0.5) }
                .steelSeal(at: CGPoint(x: seal.x - margin, y: seal.y - margin), side: sealSide)
                .padding(.top, margin)
            if tag {
                // 画的一部分，不跟着动态字体变。
                HStack(spacing: 6) {
                    ForEach(sample.display.tags, id: \.self) { TagLabel(name: $0) }
                }
                .dynamicTypeSize(.large)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, margin)
                .padding(.vertical, 8)
            } else {
                Color.clear.frame(height: margin)
            }
        }
        .frame(width: photo.width + margin * 2)
        .background {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.paperCard)
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.rim, lineWidth: 0.5) }
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.4 : 0.12), radius: 5, y: 3)
                .overlay(alignment: .topLeading) { SteelSealLight(side: sealSide).position(seal) }
        }
        .overlay(alignment: .topTrailing) { postage(sample.firstDay, scale: scale) }
    }

    /// 邮票和邮戳的相对位置和 `PostcardLayout` 差不多，邮戳高一点，让开山尖。样片右上角一直是亮的晚霞：邮戳总是墨色。
    private func postage(_ day: DayStamp, scale: CGFloat) -> some View {
        // 样片是日落，票上的天也是傍晚。
        let sunset = Calendar.diary.date(bySettingHour: 17, minute: 30, second: 0, of: day.date) ?? day.date
        return PostageStamp(moment: SceneCard.Moment(sunset), scale: scale)
            .overlay {
                Postmark(place: DiaryDates.year(day.date), date: DiaryDates.postmark(day.date), scale: scale)
                    .foregroundStyle(Postmark.Ink.onPhoto(bright: true))
                    .fixedSize()
                    .offset(x: -42 * scale, y: 14 * scale)
            }
            // 钢印压着邮票的下半（印心在票自己的坐标里）。
            .steelSeal(at: CGPoint(x: (PostageStamp.size.width / 2 + 2) * scale, y: PostageStamp.size.height * scale), side: 46 * scale)
            .offset(x: -6 * scale, y: 6 * scale)
    }
}

// MARK: 主题色：一版小邮票

/// 预设的主题色排成一版 3×3 的小邮票，每枚是一种颜色，面值是第几枚。用着的那枚盖了一枚小邮戳。
struct BrandSheet: View {
    @Binding var selection: BrandColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let columns = 3
    static let stamp = CGSize(width: 48, height: 58)
    static let gap: CGFloat = 4
    static let margin: CGFloat = 10

    var body: some View {
        let all = Array(BrandColor.allCases.enumerated())
        VStack(alignment: .leading, spacing: Self.gap) {
            ForEach(Array(stride(from: 0, to: all.count, by: Self.columns)), id: \.self) { start in
                HStack(spacing: Self.gap) {
                    ForEach(all[start..<min(start + Self.columns, all.count)], id: \.element) { index, option in
                        let selected = option == selection
                        Button {
                            withAnimation(reduceMotion ? nil : .drawer) { selection = option }
                        } label: {
                            BrandStamp(color: option, value: index + 1, size: Self.stamp)
                                .overlay {
                                    if selected {
                                        CancelMark().transition(.scale(scale: 1.3).combined(with: .opacity))
                                    }
                                }
                                .contentShape(.rect)
                        }
                        .buttonStyle(.press)
                        .accessibilityLabel(Text(option.name))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
        .padding(Self.margin)
        .background(Color.tile, in: .rect(cornerRadius: 2))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// 一枚单色的小邮票：齿孔边的纸，票面平涂，下沿一道白线和圆体的面值。`value` 不给时只有颜色（行里那枚小的）。
struct BrandStamp: View {
    let color: BrandColor
    var value: Int? = nil
    let size: CGSize
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        StampEdge(radius: value == nil ? 0.9 : 1.6)
            .fill(EditorStamp.paper(scheme))
            .overlay {
                Rectangle()
                    .fill(color.color)
                    .overlay(alignment: .bottom) {
                        if let value {
                            VStack(alignment: .trailing, spacing: 1.5) {
                                Rectangle().fill(.white).frame(height: 0.75)
                                Text(verbatim: "\(value)")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 3.5)
                            .padding(.bottom, 2)
                        }
                    }
                    .padding(value == nil ? 2.5 : 4.5)
            }
            .frame(width: size.width, height: size.height)
            .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.14), radius: 0.8, y: 0.5)
    }
}

/// 盖在选中那枚票上的小邮戳：一轮墨，里面一圈细线和一个レ，斜着。墨色的底，压在哪种颜色上都看得清。
struct CancelMark: View {
    static let side: CGFloat = 27

    var body: some View {
        Circle()
            .fill(Color.ink)
            .overlay { Circle().strokeBorder(Color.paperCard, lineWidth: 0.8).padding(2) }
            .overlay {
                Image("glyph.checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.paperCard)
            }
            .frame(width: Self.side, height: Self.side)
            .rotationEffect(.degrees(-12))
            .offset(y: -5)
            .accessibilityHidden(true)
    }
}

// MARK: 取件时间牌

/// 邮筒上钉着的取件时间牌：墨线边的小牌，两边各一颗钉。
struct PickupPlate: View {
    let time: String

    var body: some View {
        HStack(spacing: 7) {
            rivet
            Text(verbatim: time)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.ink)
                .lineLimit(1)
                .fixedSize()
            rivet
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(Color.paperCard, in: .rect(cornerRadius: SettingsMetrics.cardRadius))
        .overlay { RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius).strokeBorder(Color.ink.opacity(0.75), lineWidth: 1) }
    }

    private var rivet: some View {
        Circle().fill(Color.ink.opacity(0.75)).frame(width: 3, height: 3)
    }
}

// MARK: 页尾的日戳

/// 页尾：App 名和版本号做成一枚日戳。构建号读给旁白，导出的诊断日志里也有。
struct VersionPostmark: View {
    static let diameter: CGFloat = 64

    var body: some View {
        let name = String(localized: "照片日记", bundle: .app, locale: .app)
        Postmark(place: name, date: Self.version, scale: Self.diameter / Postmark.diameter)
            .foregroundStyle(Postmark.Ink.onPaper(.ink))
            // 邮戳自己斜 12°，这里只要斜 8°。
            .rotationEffect(.degrees(-8) - Postmark.tilt)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(name) \(Self.version) (\(Self.build))"))
            .accessibilityIdentifier("version-postmark")
    }

    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    static let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
}
