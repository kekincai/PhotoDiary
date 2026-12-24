import SealKit
import SwiftUI
import Photos
import UniformTypeIdentifiers

/// 两张分享图（单篇、一年回顾）共用的相纸：宽度、边距、纸色、标签行、右下角的落款印。固定浅色，不跟深色模式。
enum SharePaper {
    static let width: CGFloat = 390
    static let margin: CGFloat = 18
    static let color = Color(red: 0.99, green: 0.985, blue: 0.975)
    /// 导出时按 3 倍渲染。
    static let scale: CGFloat = 3
    /// 相纸底下垫的那层：邮票天空里最浅的蓝。
    static let ground = Color(red: 0.875, green: 0.915, blue: 0.95)
    /// 相纸四周露出多少底。
    static let border: CGFloat = 14

    /// 一行标签，主题色。
    struct Tags: View {
        let tags: [String]
        @Environment(\.brand) private var brand

        var body: some View {
            Text(DiaryEntry.tagLine(tags))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(brand)
        }
    }

    /// 右下角的落款：日期（一年回顾是年份），后面跟一枚印，代替 App 名。浅色纸配色。
    struct Signature: View {
        static let width: CGFloat = 22
        let text: String

        var body: some View {
            HStack(spacing: 7) {
                Text(text)
                    .font(.footnote.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                    .foregroundStyle(Color.meta)
                SealMark(width: Self.width)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// 分享出去的是一张图：照片和日记排在同一张相纸上。
/// 多段日记按详情页的样子排，段落之间是同样的分隔线。
struct ShareCard: View {
    let entry: DiaryEntry
    let photo: UIImage

    var body: some View {
        let inner = SharePaper.width - SharePaper.margin * 2
        let ratio = min(max(photo.size.width / max(photo.size.height, 1), 0.75), 1.6)
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: photo)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: inner, height: inner / ratio)
                .clipShape(.rect(cornerRadius: 4, style: .continuous))
            article
                .padding(.horizontal, 6)
                .padding(.top, 22)
            SharePaper.Signature(text: DiaryDates.fullWithWeekday(entry.displayDate))
                .padding(.top, 16)
        }
        .padding(SharePaper.margin)
        .frame(width: SharePaper.width)
        .stampPaper()
        .environment(\.colorScheme, .light)
    }

    private var article: some View {
        let segments = entry.displaySegments
        return VStack(alignment: .leading, spacing: 0) {
            // 日期在右下角的落款里，这里只留地点。
            if let place = entry.placeName {
                Text(place)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.meta)
            }
            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                if index == 0 {
                    let split = CaptionFormat.splitTitle(segment.text)
                    DiaryText(text: split.title, size: 21, bold: true)
                        .lineSpacing(7)
                        .padding(.top, 8)
                    if !split.rest.isEmpty {
                        DiaryText(text: split.rest, size: 16, color: Color.inkSecondary)
                            .lineSpacing(9)
                            .padding(.top, 10)
                    }
                } else {
                    Group {
                        if let day = segment.date {
                            let gap = DiaryDates.gap(from: segments[index - 1].date, to: day)
                            SegmentDivider(primary: gap.relative, secondary: gap.date)
                        } else {
                            SegmentDivider(primary: String(localized: "未注明日期", bundle: .app, locale: .app))
                        }
                    }
                    .padding(.vertical, 20)
                    DiaryText(text: segment.text, size: 16, color: Color.inkSecondary)
                        .lineSpacing(9)
                }
            }
            if !entry.tags.isEmpty {
                SharePaper.Tags(tags: entry.tags)
                    .padding(.top, 16)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 哪些日记的分享图正在排：详情页的分享按钮据此转圈。
@Observable
final class ShareProgress {
    static let shared = ShareProgress()
    /// 分享面板可能同时要预览和原图，同一篇会排两次：记个数。
    private var counts: [String: Int] = [:]

    func isRendering(_ id: String) -> Bool { counts[id] != nil }
    func begin(_ id: String) { counts[id, default: 0] += 1 }
    func end(_ id: String) {
        let left = counts[id, default: 0] - 1
        counts[id] = left > 0 ? left : nil
    }
}

/// 分享面板里的“照片 + 日记”图片：分享时才取照片、排版、渲染。
nonisolated struct SharedDiary: Transferable, Sendable {
    let entry: DiaryEntry
    let brand: Color

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { item in
            try await item.jpegData()
        }
        .suggestedFileName { $0.entry.title.isEmpty ? String(localized: "照片日记", bundle: .app, locale: .app) : $0.entry.title }
    }

    @MainActor func jpegData() async throws -> Data {
        ShareProgress.shared.begin(entry.id)
        defer { ShareProgress.shared.end(entry.id) }
        var photo: UIImage?
        // 卡片宽 390pt，按 3 倍渲染，照片取 1600px 足够。
        let size = CGSize(width: 1600, height: 1600)
        for await image in AssetImages.shared.images(for: entry.id, pixelSize: size, contentMode: .aspectFit, allowNetwork: true) {
            photo = image
        }
        guard let photo else { throw CocoaError(.fileReadUnknown) }
        let face = SealPreference.current
        let renderer = ImageRenderer(content: ShareCard(entry: entry, photo: photo)
            .environment(\.brand, brand)
            .environment(\.sealFace, face))
        renderer.scale = SharePaper.scale
        renderer.proposedSize = ProposedViewSize(width: SharePaper.width, height: nil)
        guard let data = renderer.uiImage?.jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

extension View {
    /// 分享图的相纸是一枚邮票：齿孔边的纸，平放在一层浅蓝上。
    func stampPaper() -> some View {
        background(SharePaper.color, in: StampEdge(radius: 4.5))
            .compositingGroup()
            .shadow(color: Color(red: 0.08, green: 0.14, blue: 0.23).opacity(0.10), radius: 4, y: 2)
            .padding(SharePaper.border)
            .background(SharePaper.ground)
    }
}
