import SwiftUI

/// 说明格式：同一篇示例日记的两种读法。上面是在 App 里读到的样子（照片、第一段、隔了多久、第二段、标签），
/// 下面是照片说明里实际存的原文，可以选中复制。两边同时看得见，不用切换。
/// 示例只是排版，不能分享、追加、编辑、删除，也没有真实地点。
struct CaptionFormatView: View {
    @Environment(\.brand) private var brand

    var body: some View {
        let sample = CaptionSample.current
        let segments = sample.display.displaySegments
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Image("CaptionSample")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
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
                    if !sample.tagLine.isEmpty {
                        // 示例里的标签只是样子，不是胶囊、不能点。
                        Text(verbatim: sample.tagLine)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(brand)
                            .padding(.top, 20)
                    }
                }
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Metrics.text)
                .padding(.top, 18)

                VStack(alignment: .leading, spacing: 10) {
                    Text("照片中的说明")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.inkSecondary)
                        .accessibilityAddTraits(.isHeader)
                        // 标题和脚注比卡片再进 4 pt，跟上面的正文同一条左边。
                        .padding(.horizontal, Metrics.text - Metrics.page)
                    // 原文：换行、标签、日期行都原样保留，日期行是存储格式，不按界面语言改写。
                    Text(verbatim: sample.caption)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(Color.ink)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(Color.paperCard, in: .rect(cornerRadius: 12, style: .continuous))
                    Text("日记在照片的说明里，删除 App 不会丢失。")
                        .font(.footnote)
                        .foregroundStyle(Color.meta)
                        .padding(.horizontal, Metrics.text - Metrics.page)
                }
                .padding(.horizontal, Metrics.page)
                .padding(.top, 40)
                .padding(.bottom, 32)
            }
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(Color.canvas)
        .navigationTitle("说明格式")
        .navigationBarTitleDisplayMode(.inline)
    }
}
