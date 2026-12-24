import SwiftUI

/// “2 段”角标：照片上的深色毛玻璃小胶囊。
struct ParagraphBadge: View {
    let count: Int
    var compact = false

    var body: some View {
        Text("\(count) 段")
            .font((compact ? Font.caption2 : .caption).weight(.semibold))
            // 压在照片角上，最多长到盖住一小块；内容已经在卡片的朗读文字里。
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 6 : 8)
            .padding(.vertical, compact ? 2 : 4)
            .background {
                Capsule().fill(.black.opacity(0.3)).background(.ultraThinMaterial, in: .capsule)
            }
            .overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5) }
            .environment(\.colorScheme, .dark)
            .accessibilityHidden(true)
    }
}

/// 写过的照片、写过的今天：一枚朱红的小日，像邮戳。白边让它压在红色照片上也看得出。
struct WrittenSun: View {
    var size: CGFloat = 14

    var body: some View {
        Circle()
            .fill(Color.sun)
            .overlay { Circle().strokeBorder(.white, lineWidth: 1) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// 一格、一个点里有几篇：纸色的小圆，墨色的数字。篇数多到两位时横着长成胶囊。
struct CountDot: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.caption2.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
            // 压在照片角上，最多长到盖住一小块；篇数已经在朗读文字里。
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 4)
            .frame(minWidth: 16, minHeight: 16)
            .background(Color.paperCard, in: .capsule)
            .accessibilityHidden(true)
    }
}

/// 视频、实况照片角标，和照片 App 的一样：白色符号加一点投影。
struct MediaBadge: View {
    let kind: MediaKind
    var body: some View {
        switch kind {
        case .photo: EmptyView()
        case .video:
            Image("glyph.video").font(.caption2).foregroundStyle(.white).shadow(radius: 2)
                .accessibilityHidden(true)
        case .livePhoto:
            Image("glyph.live").font(.caption).foregroundStyle(.white).shadow(radius: 2)
                .accessibilityHidden(true)
        }
    }
}

/// 正文里的标签高亮显示（主题色、半粗）。
struct DiaryText: View {
    let text: String
    var size: CGFloat
    var bold = false
    var color: Color = .ink
    @Environment(\.brand) private var brand

    var body: some View {
        Text(attributed)
            .font(.diary(size, bold: bold))
            .foregroundStyle(color)
    }

    private var attributed: AttributedString {
        var result = AttributedString(text)
        for match in CaptionFormat.tagMatches(in: text) {
            guard let lower = AttributedString.Index(match.range.lowerBound, within: result),
                  let upper = AttributedString.Index(match.range.upperBound, within: result) else { continue }
            result[lower..<upper].foregroundColor = brand
        }
        return result
    }
}

/// 段落之间的分隔线：两侧细线，中间一枚小菱形，接着相对时间（略重）和日期，像书里的章节分隔。
struct SegmentDivider: View {
    let primary: String
    var secondary: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            line
            Rectangle()
                .fill(Color.meta.opacity(0.55))
                .frame(width: 3.5, height: 3.5)
                .rotationEffect(.degrees(45))
                .accessibilityHidden(true)
            HStack(spacing: 6) {
                Text(primary).fontWeight(.semibold).foregroundStyle(Color.inkSecondary)
                if let secondary, !secondary.isEmpty { Text(secondary).foregroundStyle(Color.meta) }
            }
            .font(.caption.monospacedDigit()).fontDesign(.rounded)
            .fixedSize()
            line
        }
        .accessibilityElement(children: .combine)
    }

    private var line: some View {
        Rectangle().fill(Color.hairline).frame(height: 0.5)
    }
}

/// 详情里后来写的每一段上面那一行小字：先说隔了多久，再写那天的日期（“3 年后　2026年10月31日”）。
/// 不画线，靠上面的留白和这行字把两次书写分开。
struct SegmentDateLine: View {
    let primary: String
    var secondary: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(primary)
                .font(.footnote.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.inkSecondary)
            if let secondary, !secondary.isEmpty {
                Text(secondary)
                    .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Apple Intelligence 的标记：模型给的东西（建议的标签、本周回顾、拆出来的搜索条件）前面放一枚，和用户自己写的分开。
struct IntelligenceMark: View {
    var body: some View {
        Image(systemName: "apple.intelligence")
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Color.inkSecondary)
            .accessibilityHidden(true)
    }
}
