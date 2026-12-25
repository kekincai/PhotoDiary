import SealKit
import SwiftUI

/// 日记列表里的一个月：年月和篇数，第一篇是开篇（照片按原比例铺满宽度，下面日期、第一句和后来写的那段），
/// 其余几篇收成一行一行：左边方形缩略图，右边日期、第一句、最近一次的感想。
///
/// 月份按照片拍摄的月份算（entry.day）：今天给三年前的照片追加，照片还在三年前那个月。
struct MonthSpread: View {
    let month: DiaryStore.MonthGroup
    let layout: SpreadLayout
    var isFirst = false
    var onAppear: (DiaryEntry) -> Void = { _ in }
    @Environment(\.zoomNamespace) private var namespace

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 月和月之间是一排齿孔：从这里撕下一页。
            if !isFirst {
                PerforationLines(columns: 1, rows: 2)
                    .frame(height: 4)
                    .padding(.horizontal, Metrics.text)
                    .padding(.vertical, 18)
            }
            MonthTitle(date: month.start, count: month.entries.count)
                .padding(.horizontal, Metrics.text)
                .padding(.top, isFirst ? 12 : 0)
                .padding(.bottom, 16)
            if let lead = month.entries.first {
                link(lead) { OpeningEntry(entry: lead, layout: layout, namespace: namespace) }
                    .buttonStyle(PressStyle(scale: 0.985))
            }
            let rest = month.entries.dropFirst()
            if !rest.isEmpty {
                LazyVGrid(columns: layout.rowColumns, alignment: .leading, spacing: 0) {
                    ForEach(rest) { entry in
                        link(entry) { EntryLine(entry: entry, namespace: namespace) }
                            .buttonStyle(EntryLine.pressStyle)
                    }
                }
                .padding(.horizontal, layout.wide ? Metrics.text - 8 : 0)
                .padding(.top, 6)
            }
        }
    }

    private func link(_ entry: DiaryEntry, @ViewBuilder label: () -> some View) -> some View {
        NavigationLink(value: Route.entry(entry.id), label: label)
            .entryContextMenu(entry)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.spokenSummary)
            .accessibilityAddTraits(.isButton)
            .onAppear { onAppear(entry) }
    }
}

/// 列表的版面：可用宽度和视口高度决定开篇照片多大、余篇排一列还是两列。
struct SpreadLayout: Equatable {
    var width: CGFloat
    var viewportHeight: CGFloat

    /// 够宽时（iPad 全屏、横屏）开篇左图右文，余篇两列；分屏变窄就退回一列。
    var wide: Bool { width >= 700 }

    /// 开篇照片最多占可用视口的 48%，底栏上方还能读到下一篇的第一句。
    var leadMaxHeight: CGFloat { max(220, viewportHeight * 0.48) }

    /// 开篇照片区域的宽度：手机通栏，宽屏左边约六成。
    var leadWidth: CGFloat { wide ? (width - Metrics.text * 2) * 0.58 : width }

    /// 照片完整显示的尺寸：宽图按宽度、高图按高度上限，绝不拉伸。不知道尺寸时先按 4:3 占位。
    func leadPhotoSize(for entry: DiaryEntry) -> CGSize {
        let ratio = entry.pixelWidth > 0 && entry.pixelHeight > 0 ? entry.aspectRatio : 4 / 3
        let box = leadWidth
        let height = min(box / ratio, leadMaxHeight)
        return CGSize(width: min(box, height * ratio).rounded(), height: height.rounded())
    }

    var rowColumns: [GridItem] {
        wide ? [GridItem(.flexible(), spacing: 24, alignment: .top), GridItem(.flexible(), spacing: 24, alignment: .top)]
             : [GridItem(.flexible(), alignment: .top)]
    }

    static let thumb: CGFloat = 80
}

/// 10月 2023　　　　　3 篇
private struct MonthTitle: View {
    let date: Date
    let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // 辅助功能大字号时一行放不下：篇数换到下一行。
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(DiaryDates.monthName(date))
                    .font(.diary(28, bold: true, relativeTo: .title))
                    .foregroundStyle(Color.ink)
                Text(DiaryDates.year(date))
                    .font(.subheadline.weight(.medium).monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                    .fixedSize()
            }
            if !stacked { Spacer(minLength: 0) }
            Text("\(count) 篇")
                .font(.footnote.monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(DiaryDates.yearMonth(date))，\(count) 篇", bundle: .app, locale: .app))
        .accessibilityAddTraits(.isHeader)
    }
}

/// 一个月的第一篇。
private struct OpeningEntry: View {
    let entry: DiaryEntry
    let layout: SpreadLayout
    let namespace: Namespace.ID?

    var body: some View {
        if layout.wide {
            HStack(alignment: .top, spacing: Metrics.Spacing.xl) {
                photo.frame(width: layout.leadWidth)
                words.padding(.top, 2)
            }
            .padding(.horizontal, Metrics.text)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                photo
                words.padding(.horizontal, Metrics.text)
            }
        }
    }

    /// 照片完整显示，直角；高图居中，两边露出同一底色。
    private var photo: some View {
        let size = layout.leadPhotoSize(for: entry)
        return AssetImage(id: entry.id, allowNetwork: true, pointSize: size)
            .frame(width: size.width, height: size.height)
            // 明暗交界不清的照片（白墙、雪地）靠一道很淡的内边和底色分开。
            .overlay { Rectangle().strokeBorder(Color.photoRim, lineWidth: 0.5).allowsHitTesting(false) }
            .overlay(alignment: .topTrailing) { MediaBadge(kind: entry.mediaKind).padding(Metrics.Spacing.m) }
            .zoomSource(entry.id, in: namespace, cornerRadius: 0)
            .frame(maxWidth: .infinity, alignment: layout.wide ? .leading : .center)
    }

    private var words: some View {
        ExcerptText(entry: entry, meta: EntryMeta.line(entry), sealsToday: true)
    }
}

/// 开篇的字：日期地点、第一句、同一段的余文，或者隔了多久、最近一次写的那段。
/// 首页每月开篇和回顾的“那年今日”共用，两处读到的是同一套摘录。
struct ExcerptText: View {
    let entry: DiaryEntry
    let meta: String
    /// 今天写的那一篇，日期行里“日”的数字换成日期印（列表用；回顾里是往年的，不会有）。
    var sealsToday = false

    var body: some View {
        let excerpt = DiaryExcerpt(entry)
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if sealsToday { EntryMetaLine(entry: entry) } else { Text(meta) }
            }
            .font(.footnote)
            .foregroundStyle(Color.meta)
            .lineLimit(2)
            if !excerpt.title.isEmpty {
                ExcerptTitle(entry: entry, excerpt: excerpt, size: 22, relativeTo: .title2)
                    .lineSpacing(6)
                    .lineLimit(2)
                    .padding(.top, 8)
            }
            if !excerpt.rest.isEmpty {
                Text(excerpt.rest)
                    .font(.diary(17, relativeTo: .body))
                    .lineSpacing(7)
                    .lineLimit(2)
                    .foregroundStyle(Color.inkSecondary)
                    .padding(.top, 6)
            }
            if let later = excerpt.later {
                Text(later.when)
                    .font(.footnote.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.inkSecondary)
                    .padding(.top, 14)
                Text(later.text)
                    .font(.diary(17, relativeTo: .body))
                    .lineSpacing(7)
                    .lineLimit(2)
                    .foregroundStyle(Color.ink)
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 余篇的一行：方形缩略图，右边日期、第一句、最近一次的感想。细线从文字左缘起。
struct EntryLine: View {
    let entry: DiaryEntry
    var namespace: Namespace.ID? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    static var pressStyle: PressStyle { PressStyle(scale: 1, highlight: Color.tile) }

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.Spacing.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Metrics.Spacing.l))
        layout {
            thumbnail
            words
        }
        .padding(.top, 18)
        .padding(.bottom, 2)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.hairline)
                .frame(height: 0.5)
                .padding(.leading, stacked ? 0 : SpreadLayout.thumb + Metrics.Spacing.l)
        }
        .padding(.horizontal, Metrics.text)
        .padding(.bottom, 16)
        .contentShape(.rect)
    }

    private var thumbnail: some View {
        let side = SpreadLayout.thumb
        return AssetImage(id: entry.id, pointSize: CGSize(width: side, height: side))
            .frame(width: side, height: side)
            .editorialPhotoFrame(cornerRadius: Metrics.Radius.photo)
            .overlay(alignment: .topTrailing) { MediaBadge(kind: entry.mediaKind).padding(5) }
            .zoomSource(entry.id, in: namespace, cornerRadius: Metrics.Radius.photo)
    }

    private var words: some View {
        let excerpt = DiaryExcerpt(entry)
        return VStack(alignment: .leading, spacing: 4) {
            EntryMetaLine(entry: entry)
                .font(.footnote)
                .foregroundStyle(Color.meta)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            if !excerpt.title.isEmpty {
                ExcerptTitle(entry: entry, excerpt: excerpt, size: 17, relativeTo: .body)
                    .lineSpacing(5)
                    .lineLimit(2)
            }
            if let later = excerpt.later {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(later.when)
                        .font(.footnote.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                        .fixedSize()
                    Text(later.text)
                        .font(.diary(15, relativeTo: .subheadline))
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                }
                .foregroundStyle(Color.inkSecondary)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 第一句；只有标签时是那几枚荷札。
private struct ExcerptTitle: View {
    let entry: DiaryEntry
    let excerpt: DiaryExcerpt
    let size: CGFloat
    let relativeTo: Font.TextStyle

    var body: some View {
        if excerpt.isTagsOnly {
            FlowLayout(spacing: 6) {
                ForEach(entry.tags, id: \.self) { TagLabel(name: $0, size: size > 20 ? .medium : .small) }
            }
        } else {
            Text(excerpt.title)
                .font(.diary(size, bold: true, relativeTo: relativeTo))
                .foregroundStyle(Color.ink)
        }
    }
}

enum EntryMeta {
    /// 31日 周二 · Höfn：年月已经在月份标题里，日期只写一次。
    static func line(_ entry: DiaryEntry) -> String {
        [DiaryDates.dayOfMonth(entry.displayDate), entry.placeName].compactMap { $0 }.joined(separator: " · ")
    }

    /// 今天写的那一篇：把这一行从“日”的数字处拆开，中间放日期印；别的日子是 nil。
    /// 数字和星期谁在前由系统的语言数据决定：“25 周五 · Höfn” → “” [25] “周五 · Höfn”；“Fri 25 · Höfn” → “Fri” [25] “· Höfn”。
    static func sealed(_ entry: DiaryEntry, today: DayStamp) -> (before: String, day: String, after: String)? {
        guard SealPlaces.sealsDate(of: entry, today: today) else { return nil }
        let line = line(entry), day = String(entry.day.day)
        guard let number = line.range(of: day) else { return nil }
        return (line[..<number.lowerBound].trimmingCharacters(in: .whitespaces), day,
                line[number.upperBound...].trimmingCharacters(in: .whitespaces))
    }
}

/// 列表里一篇的日期地点。今天写的那一篇，数字本身是一枚日期印：一眼看得出今天写了。
private struct EntryMetaLine: View {
    let entry: DiaryEntry
    @ScaledMetric(relativeTo: .footnote) private var seal: CGFloat = 18
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let parts = EntryMeta.sealed(entry, today: .today) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if !parts.before.isEmpty { Text(parts.before).fixedSize() }
                DateSeal(parts.day, width: seal, style: SealInk.Style(tone: colorScheme == .dark ? .dark : .light))
                    // 印里的数字和两边的字在同一条线上：印心对着数字的半高。
                    .alignmentGuide(.firstTextBaseline) { $0.height * 0.755 }
                if !parts.after.isEmpty { Text(parts.after) }
            }
        } else {
            Text(EntryMeta.line(entry))
        }
    }
}

/// 第一次读取照片库时的占位：和开篇、余篇一样的形状，读到的日记会直接替换掉占位。
struct SpreadPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().frame(width: 150, height: 22)
                .padding(.horizontal, Metrics.text)
                .padding(.bottom, 16)
            Rectangle().aspectRatio(4 / 3, contentMode: .fit)
            VStack(alignment: .leading, spacing: 10) {
                Capsule().frame(width: 110, height: 11)
                Capsule().frame(maxWidth: 280).frame(height: 18)
                Capsule().frame(maxWidth: 220).frame(height: 18)
            }
            .padding(.horizontal, Metrics.text)
            .padding(.top, 14)
            ForEach(0..<2, id: \.self) { _ in
                HStack(alignment: .top, spacing: Metrics.Spacing.l) {
                    RoundedRectangle(cornerRadius: Metrics.Radius.photo, style: .continuous)
                        .frame(width: SpreadLayout.thumb, height: SpreadLayout.thumb)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().frame(width: 90, height: 11)
                        Capsule().frame(maxWidth: 220).frame(height: 15)
                    }
                }
                .padding(.horizontal, Metrics.text)
                .padding(.top, 24)
            }
        }
        .foregroundStyle(Color.tile)
        .shimmer()
        .accessibilityHidden(true)
    }
}
