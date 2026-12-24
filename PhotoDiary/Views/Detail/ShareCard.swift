import OSLog
import SealKit
import SwiftUI
import Photos
import UniformTypeIdentifiers

/// 两张分享图（单篇、一年回顾）共用的相纸：宽度、边距、纸色、标签行、最底下的面值和落款印，和怎么导出成图。固定浅色，不跟深色模式。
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

    /// 最底下一行：左边是面值，右边是落款——日期后面跟一枚印，代替 App 名。浅色纸配色。
    struct Signature: View {
        static let width: CGFloat = 22
        /// 邮票有面值，这枚的面值是当年第几篇（一年回顾是年份）。
        let value: String?
        let date: String?

        /// “No. 15”：邮票上的编号，三种语言写法一样，数字也不按语言分节，所以不进文字表。
        static func value(number: Int?) -> String? { number.map { "No. \($0)" } }

        var body: some View {
            HStack(spacing: 7) {
                // 和上面的正文同一条左边。
                if let value { line(value).padding(.leading, 6) }
                Spacer(minLength: 0)
                if let date { line(date) }
                SealMark(width: Self.width)
            }
        }

        private func line(_ text: String) -> some View {
            Text(verbatim: text)
                .font(.footnote.weight(.semibold).monospacedDigit()).fontDesign(.rounded)
                .foregroundStyle(Color.meta)
        }
    }

    // MARK: 导出

    @MainActor static func jpegData(_ card: some View) async throws -> Data {
        let renderer = ImageRenderer(content: card)
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        let image = try await redrawingBlank { renderer.cgImage }
        guard let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
        return data
    }

    /// 设备刚开机、GPU 第一次用时要现编管线，慢过系统等的两秒，`ImageRenderer` 给回来的是一张全透明的图，不报错。
    /// 等一下重画一次，那时管线已经编好了；还是空的就算没导出来，不把一张白纸分享出去。
    @MainActor static func redrawingBlank(after pause: Duration = .seconds(1), _ draw: () -> CGImage?) async throws -> CGImage {
        if let image = draw(), !isBlank(image) { return image }
        Log.app.error("分享图画出来是空的，重画一次")
        try await Task.sleep(for: pause)
        guard let image = draw(), !isBlank(image) else { throw CocoaError(.fileWriteUnknown) }
        return image
    }

    /// 整张都是透明的。相纸底下垫着一层不透明的底色，画出来的图不会有透明的地方。
    nonisolated static func isBlank(_ image: CGImage) -> Bool {
        let side = 8
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer in
            guard let cg = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            cg.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn && stride(from: 3, to: bytes.count, by: 4).allSatisfy { bytes[$0] == 0 }
    }
}

/// 分享出去的是一张图：照片和日记排在同一张相纸上。
/// 多段日记按详情页的样子排，段落之间是同样的分隔线。
struct ShareCard: View {
    let entry: DiaryEntry
    let photo: UIImage
    /// 当年第几篇，印成面值；不知道就不印。
    var number: Int?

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
            SharePaper.Signature(value: SharePaper.Signature.value(number: number), date: DiaryDates.fullWithWeekday(entry.displayDate))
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
    /// 分享时才去数这是当年第几篇：菜单挂在每一行上，不能每排一行都数一遍。
    let store: DiaryStore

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
        return try await SharePaper.jpegData(ShareCard(entry: entry, photo: photo, number: store.numberInYear(entry.id))
            .environment(\.brand, brand)
            .environment(\.sealFace, face))
    }
}

extension View {
    /// 分享图的相纸是一枚邮票：齿孔边的纸，平放在一层浅蓝上。
    func stampPaper() -> some View {
        background(SharePaper.color, in: StampEdge(radius: 4.5))
            .background { PaperShadow(edge: 4.5) }
            .padding(SharePaper.border)
            .background(SharePaper.ground)
    }
}

/// 相纸的投影：只落在下边以外。普通的投影会漏进齿孔，孔看起来是灰的。垫在相纸后面用。
struct PaperShadow: View {
    /// 齿孔的半径，和相纸的一样。
    let edge: CGFloat

    var body: some View {
        StampEdge(radius: edge)
            .fill(.black)
            .shadow(color: Color(red: 0.08, green: 0.14, blue: 0.23).opacity(0.10), radius: 6, y: 3)
            .mask(alignment: .bottom) {
                Rectangle()
                    .padding(.horizontal, -SharePaper.border)
                    .frame(height: SharePaper.border)
                    .offset(y: SharePaper.border)
            }
    }
}
