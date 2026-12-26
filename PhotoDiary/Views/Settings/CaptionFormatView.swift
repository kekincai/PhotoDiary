import SwiftUI

/// 说明格式：同一篇示例日记的两种读法。上面是在 App 里读到的样子（明信片、第一段、隔了多久、第二段、标签），
/// 下面一张单据，是照片说明里实际存的原文，可以选中，也可以整段拷贝。两边同时看得见，不用切换。
/// 示例只是排版，不能分享、追加、编辑、删除，也没有真实地点。
struct CaptionFormatView: View {
    @Environment(\.brand) private var brand
    /// 拷贝了几次，和“已拷贝”是不是还亮着。
    @State private var copies = 0
    @State private var copied = false
    @State private var width: CGFloat = 358

    var body: some View {
        let sample = CaptionSample.current
        let segments = sample.display.displaySegments
        // 分两栏时两种读法并排：左边读到的，右边存着的。
        SettingsSpread(spacing: 40) { _ in
            VStack(alignment: .leading, spacing: 0) {
                // 量这一栏有多宽。量在一条不占地方的线上，不量整栏：明信片是按量到的宽画的定宽，栏变窄时（先按一列排、再分成两栏）整栏被它撑着，量不到变窄。
                Color.clear.frame(height: 0)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                SamplePostcard(width: min(width, 480))
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 0) {
                    Text(DiaryDates.fullWithWeekday(sample.firstDay.date))
                        .font(.footnote)
                        .foregroundStyle(Color.meta)
                    if let first = segments.first {
                        let split = CaptionFormat.splitTitle(first.text)
                        Text(split.title)
                            .font(.diary(24, bold: true, relativeTo: .title2))
                            .foregroundStyle(Color.ink)
                            .padding(.top, 8)
                        if !split.rest.isEmpty {
                            Text(split.rest)
                                .font(.diary(18.5, relativeTo: .body))
                                .foregroundStyle(Color.ink)
                                .padding(.top, 6)
                        }
                    }
                    ForEach(Array(segments.enumerated().dropFirst()), id: \.offset) { index, segment in
                        VStack(alignment: .leading, spacing: 8) {
                            if let day = segment.date {
                                let gap = DiaryDates.gap(from: segments[index - 1].date, to: day)
                                SegmentDateLine(primary: gap.relative, secondary: gap.date)
                            } else {
                                SegmentDateLine(primary: String(localized: "未注明日期", bundle: .app, locale: .app))
                            }
                            Text(segment.text)
                                .font(.diary(18.5, relativeTo: .body))
                                .foregroundStyle(Color.ink)
                        }
                        .padding(.top, 32)
                    }
                    if !sample.display.tags.isEmpty {
                        // App 里读到的是荷札（和日记卡片上同一档），原文里才是“#旅行#”。只是样子，不能点。
                        FlowLayout(spacing: 6) {
                            ForEach(sample.display.tags, id: \.self) { TagLabel(name: $0, size: .small) }
                        }
                        .padding(.top, 20)
                    }
                }
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, SettingsMetrics.inset)
                .padding(.top, 24)
            }
        } trailing: { _ in
            SettingsCard(title: Text("照片中的说明"), footer: Text("日记在照片的说明里，删除 App 不会丢失。")) {
                // 原文：换行、标签、日期行都原样保留，日期行是存储格式，不按界面语言改写。
                Text(verbatim: sample.caption)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(Color.ink)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(SettingsMetrics.inset)
                Button {
                    UIPasteboard.general.string = sample.caption
                    copies += 1
                } label: {
                    Text(copied ? "已拷贝" : "拷贝")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(brand)
                        .padding(.horizontal, SettingsMetrics.inset)
                        .frame(maxWidth: .infinity, minHeight: SettingsMetrics.rowHeight, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.row)
                .sensoryFeedback(.selection, trigger: copies)
                .flash($copied, on: copies)
                .accessibilityIdentifier("caption-copy")
            }
        }
        .navigationTitle("说明格式")
        .navigationBarTitleDisplayMode(.inline)
    }
}
