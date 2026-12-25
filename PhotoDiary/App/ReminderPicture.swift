import OSLog
import SwiftUI
import UserNotifications

/// 晚间提醒带的图：今天那张照片印成一枚票，票角印着今天的日期，旁边一圈联珠是还没盖印的位置——今天还没写。
/// 通知收着时系统只露一个小方块，取的是照片中间那块；展开后是整枚票。图是提前画好的，固定浅色。
struct ReminderPicture: View {
    let photo: UIImage
    let day: DayStamp

    static let size = CGSize(width: 360, height: 270)
    private static let border: CGFloat = 12
    private static let margin: CGFloat = 14
    private static let foot: CGFloat = 42
    /// 小方块取整张图正中这么大一块，四边都在照片里。
    static let thumbnail: CGFloat = 140
    static var clip: CGRect {
        CGRect(x: (1 - thumbnail / size.width) / 2, y: (1 - thumbnail / size.height) / 2, width: thumbnail / size.width, height: thumbnail / size.height)
    }
    /// 照片在图里的位置（没算那一点点歪）。画的时候不用它，测试拿它核对收着时的小方块整个落在照片里。
    static var window: CGRect {
        let inset = border + margin
        return CGRect(x: inset, y: inset, width: size.width - inset * 2, height: size.height - inset - foot - border)
    }

    var body: some View {
        let edge = StampEdge(radius: 5)
        VStack(spacing: 0) {
            Color.clear
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .clipShape(.rect(cornerRadius: 2))
                .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Color.photoRim, lineWidth: 0.5) }
            HStack {
                Text(verbatim: DiaryDates.postmark(day.date))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.ink)
                Spacer()
                BeadRing(beads: 18, bead: 0.075)
                    .foregroundStyle(Color.meta)
                    .frame(width: 26, height: 26)
            }
            .padding(.horizontal, 4)
            .frame(height: Self.foot)
        }
        .padding([.horizontal, .top], Self.margin)
        .background {
            edge.fill(Color.paperCard).overlay { edge.stroke(Color.rim, lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
        }
        .padding(Self.border)
        .drawingGroup()
        .rotationEffect(.degrees(-1.2))
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color.perforation)
        .environment(\.colorScheme, .light)
    }

    // MARK: 做成附件

    /// 画成 JPEG，做成通知的附件。文件交给系统以后会被它搬走。
    static func attachment(photo: UIImage, day: DayStamp) async throws -> UNNotificationAttachment {
        let renderer = ImageRenderer(content: ReminderPicture(photo: photo, day: day))
        renderer.scale = 3
        let image = try await SharePaper.redrawingBlank { renderer.cgImage }
        guard let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileWriteUnknown) }
        let url = URL.temporaryDirectory.appending(path: "reminder-\(UUID().uuidString).jpg")
        try data.write(to: url)
        return try UNNotificationAttachment(identifier: "photo", url: url,
                                            options: [UNNotificationAttachmentOptionsThumbnailClippingRectKey: clip.dictionaryRepresentation])
    }

    /// 某张照片的附件。只用本地已有的图，取不到就不带图，提醒照样排。
    static func attachment(for id: String, day: DayStamp) async -> UNNotificationAttachment? {
        var photo: UIImage?
        for await image in AssetImages.shared.images(for: id, pixelSize: CGSize(width: 1000, height: 750)) { photo = image }
        guard let photo else { return nil }
        do {
            return try await attachment(photo: photo, day: day)
        } catch {
            Log.app.error("提醒的配图没做出来：\(error, privacy: .public)")
            return nil
        }
    }
}
