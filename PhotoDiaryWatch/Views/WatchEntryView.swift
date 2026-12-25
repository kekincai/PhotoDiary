import SealKit
import SwiftUI

/// 一篇日记：明信片的正面（照片、邮票、邮戳）、日期地点、正文，底部“追加感想”。
struct WatchEntryView: View {
    let id: String
    @Environment(WatchStore.self) private var store

    var body: some View {
        Group {
            if let entry = store.entry(id) {
                ScrollView { WatchEntryContent(entry: entry) }
                    .navigationTitle(DiaryDates.short(entry.day))
                    .navigationDestination(for: ComposeRequest.self) { request in
                        WatchComposeView(assetID: request.assetID, mode: .append, day: entry.day)
                    }
            } else {
                MissingEntry()
            }
        }
        .watchPage()
    }
}

/// 快照换过，这一篇不在里面了。
struct MissingEntry: View {
    var body: some View {
        WatchTicket(title: "这篇不在手表上") { ToneGlyph(name: "phone", size: 44).frame(maxWidth: .infinity, maxHeight: .infinity) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WatchEntryContent: View {
    let entry: DiaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            card
            meta
            article
            if !entry.tags.isEmpty {
                TagFlow { ForEach(entry.tags, id: \.self) { WatchTag(name: $0) } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(localized: "标签：\(entry.tags.formatted(.list(type: .and)))"))
            }
            NavigationLink(value: ComposeRequest(assetID: entry.id)) {
                Label("追加感想", image: "glyph.mic")
            }
            .buttonStyle(BrandButton())
            .padding(.top, 6)
        }
        .padding(.horizontal, 3)
        .padding(.bottom, 8)
    }

    /// 明信片：和 iPhone 的详情页一样，右上角贴邮票，邮戳压着票角。
    private var card: some View {
        let scale: CGFloat = 0.74, stamp = CGSize(width: PostageStamp.size.width * scale, height: PostageStamp.size.height * scale)
        return WatchPicture(id: entry.id, radius: 2)
            .aspectRatio(4 / 3, contentMode: .fit)
            // 白的邮戳要有一点暗底才读得出。
            .overlay {
                RadialGradient(colors: [.black.opacity(0.42), .clear], center: UnitPoint(x: 0.76, y: 0.28), startRadius: 6, endRadius: 58)
                    .clipShape(.rect(cornerRadius: 2))
            }
            .overlay(alignment: .topLeading) { KindBadge(kind: entry.mediaKind, size: 14).padding(7) }
            .padding(6)
            .paperCard(radius: 4)
            .overlay(alignment: .topTrailing) {
                ZStack(alignment: .topTrailing) {
                    // 印面在 iPhone 上选，表上不知道：票上只是一轮红日，不刻字。
                    PostageStamp(moment: PostageStamp.moment(of: entry), carved: false, scale: scale)
                        .padding(3)
                    Postmark(place: Postmark.legend(for: entry), date: DiaryDates.postmark(entry.displayDate), year: DiaryDates.year(entry.displayDate), scale: 0.82)
                        .foregroundStyle(.white.opacity(0.94))
                        .shadow(color: .black.opacity(0.35), radius: 1)
                        .offset(x: -stamp.width * 0.78, y: stamp.height * 0.42)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.mediaKind == .photo ? Text("照片") : entry.mediaKind == .video ? Text("视频") : Text("实况照片"))
    }

    private var meta: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: DiaryDates.fullWithWeekday(entry.displayDate))
                .fontDesign(.rounded)
                .monospacedDigit()
            if let place = entry.placeName {
                HStack(spacing: 3) {
                    Image("glyph.place").accessibilityHidden(true)
                    Text(verbatim: place)
                }
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(Color.meta)
    }

    private var article: some View {
        let segments = entry.displaySegments
        return VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                if index == 0 {
                    let split = CaptionFormat.splitTitle(segment.text)
                    Text(split.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if !split.rest.isEmpty {
                        Text(split.rest)
                            .font(.body)
                            .foregroundStyle(Color.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    SegmentTear(label: segment.date.map { DiaryDates.gap(from: segments[index - 1].date, to: $0).relative } ?? String(localized: "未注明日期"))
                    Text(segment.text)
                        .font(.body)
                        .foregroundStyle(Color.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct ComposeRequest: Hashable {
    var assetID: String
}
