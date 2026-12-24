import SwiftUI

/// 首页的画廊卡片：纸面卡片上衬一圈边的照片（按原比例，限制在 0.82–1.52 之间），
/// 下面左栏是日期和星期，右栏是日期地点、标题、预览和标签。
struct EntryCard: View {
    let entry: DiaryEntry
    var namespace: Namespace.ID?
    @Environment(\.brand) private var brand
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            photo
                .padding(.horizontal, Metrics.mat)
                .padding(.top, Metrics.mat)
            spread
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 18)
        }
        .galleryCard(cornerRadius: Metrics.Radius.hero)
        .contentShape(.rect(cornerRadius: Metrics.Radius.hero))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.spokenSummary)
    }

    private var photo: some View {
        let ratio = min(max(entry.aspectRatio, 0.82), 1.52)
        return Color.tile
            .aspectRatio(ratio, contentMode: .fit)
            // 首页的主画面：原图在 iCloud 时也下载清晰的，不停在模糊的本地预览上。
            .overlay { AssetImage(id: entry.id, allowNetwork: true) }
            .editorialPhotoFrame(cornerRadius: Metrics.Radius.innerPhoto)
            .overlay(alignment: .bottomTrailing) {
                if entry.segments.count > 1 {
                    ParagraphBadge(count: entry.segments.count).padding(Metrics.Spacing.m)
                }
            }
            .overlay(alignment: .topTrailing) {
                MediaBadge(kind: entry.mediaKind).padding(Metrics.Spacing.m)
            }
            .zoomSource(entry.id, in: namespace, cornerRadius: Metrics.Radius.innerPhoto)
    }

    private var spread: some View {
        // 辅助功能大字号时左右两栏会把正文挤窄：改成上下排，日期缩成一行。
        let accessible = typeSize.isAccessibilitySize
        let layout = accessible
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.Spacing.s))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        return layout {
            dateStamp
            if !accessible {
                Rectangle().fill(Color.hairline).frame(width: 0.5).padding(.vertical, 2)
            }
            story
        }
    }

    @ViewBuilder private var dateStamp: some View {
        let day = Text("\(entry.day.day)")
            .font(.numeral(26, weight: .semibold, relativeTo: .title2).monospacedDigit())
            .foregroundStyle(Color.ink)
        let weekday = Text(DiaryDates.weekday(entry.displayDate))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.meta)
        if typeSize.isAccessibilitySize {
            HStack(alignment: .firstTextBaseline, spacing: 6) { day; weekday }
        } else {
            VStack(spacing: 2) { day; weekday }
                .frame(minWidth: 44, alignment: .top)
        }
    }

    private var story: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(metaLine)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.meta)
                // 平时一行；大字号时可以换行，不把地点截掉。
                .lineLimit(2)
            if !entry.title.isEmpty {
                Text(entry.title)
                    .font(.diary(20, bold: true, relativeTo: .title3))
                    .lineSpacing(4)
                    .foregroundStyle(Color.ink)
            }
            if !entry.preview.isEmpty {
                Text(entry.preview)
                    .font(.diary(15.5, relativeTo: .subheadline))
                    .lineSpacing(7)
                    .lineLimit(3)
                    .foregroundStyle(Color.inkSecondary)
            }
            if !entry.tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(entry.tags, id: \.self) { tag in
                        Text(verbatim: "#\(tag)#")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(brand)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(brand.soft(), in: .capsule)
                    }
                }
            }
        }
        .multilineTextAlignment(.leading)
        // 文字按自己需要的高度排，字号再大也不被压成一行加省略号。
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 10月30日 · 杉并区（星期在左栏）。标签页、地点页里几年的日记排在一起：不是今年的带上年份。
    /// 日期用圆体，地点还是系统字体。
    private var metaLine: AttributedString {
        var date = AttributedString(DiaryDates.dated(entry.day))
        date.font = .system(.caption, design: .rounded, weight: .semibold).monospacedDigit()
        return date + AttributedString(entry.placeName.map { " · \($0)" } ?? "")
    }
}

/// 照片日记里的一行：左侧星期与日期，中间首句标题、预览、地点与标签，右侧缩略图。
struct EntryRow: View {
    /// 左栏写什么。整页都是同一天时写日期没有信息，写时间。
    enum Side { case date, time }

    let entry: DiaryEntry
    var showsSeparator = true
    var side: Side = .date
    /// 给了就从缩略图放大进详情。
    var namespace: Namespace.ID? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 行按钮按下时的底色：暖亚麻，不用冷灰的 systemGray6。
    static var pressStyle: PressStyle { PressStyle(scale: 1, highlight: Color.tile) }

    var body: some View {
        // 辅助功能大字号时左边的日期栏和右边的缩略图会把正文挤成一字一行：改成上下排。
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.Spacing.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Metrics.Spacing.m))
        layout {
            switch side {
            case .date:
                VStack(spacing: 1) {
                    Text(DiaryDates.weekday(entry.displayDate))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.meta)
                    Text("\(entry.day.day)")
                        .font(.numeral(23, weight: .semibold, relativeTo: .title3).monospacedDigit())
                        .foregroundStyle(Color.ink)
                }
                .frame(minWidth: 36)
                .padding(.top, 2)
            case .time:
                // 没有拍摄时间的照片，左栏空着，正文还是对齐的。
                Text(DiaryDates.time(of: entry) ?? "")
                    .font(.footnote.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                    .fixedSize()
                    .frame(minWidth: 40, alignment: .leading)
                    .padding(.top, 3)
            }

            VStack(alignment: .leading, spacing: Metrics.Spacing.xs) {
                if !entry.title.isEmpty {
                    Text(entry.title)
                        .font(.diary(16, bold: true, relativeTo: .headline))
                        .lineSpacing(3)
                        .foregroundStyle(Color.ink)
                        .multilineTextAlignment(.leading)
                }
                if !entry.preview.isEmpty {
                    Text(entry.preview)
                        .font(.diary(14, relativeTo: .subheadline))
                        .lineSpacing(5)
                        .lineLimit(2)
                        .foregroundStyle(Color.inkSecondary)
                        .multilineTextAlignment(.leading)
                }
                if let line = metaText {
                    Text(line)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.meta)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, Metrics.Spacing.l)
            .overlay(alignment: .bottom) {
                if showsSeparator { Rectangle().fill(Color.hairline).frame(height: 0.5) }
            }

            thumbnail
        }
        .padding(.horizontal, Metrics.text)
        .padding(.vertical, Metrics.Spacing.l)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(side == .time ? Spoken.sentences([DiaryDates.time(of: entry) ?? "", entry.spokenSummary]) : entry.spokenSummary)
    }

    /// 标签在列表里和地点一样用灰色，主题色留给正文和编辑器。
    private var metaText: String? {
        let place = entry.placeName
        let tags = entry.tagLine
        guard place != nil || !tags.isEmpty else { return nil }
        // 地点和标签之间用空隙分开，不用“·”拼接。
        return place.map { tags.isEmpty ? $0 : $0 + "\u{2003}" + tags } ?? tags
    }

    private var thumbnail: some View {
        let side = Metrics.rowThumb
        return AssetImage(id: entry.id, pointSize: CGSize(width: side, height: side))
            .frame(width: side, height: side)
            .editorialPhotoFrame(cornerRadius: Metrics.Radius.photo)
            .overlay(alignment: .bottomTrailing) {
                if entry.segments.count > 1 {
                    ParagraphBadge(count: entry.segments.count).padding(Metrics.Spacing.xs)
                }
            }
            .overlay(alignment: .topTrailing) {
                MediaBadge(kind: entry.mediaKind).padding(6)
            }
            .zoomSource(entry.id, in: namespace, cornerRadius: Metrics.Radius.photo)
    }
}
