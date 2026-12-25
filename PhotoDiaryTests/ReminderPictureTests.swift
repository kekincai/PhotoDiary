import Testing
import UIKit
import UserNotifications
@testable import PhotoDiary

/// 晚间提醒带的图：今天那张照片印成一枚票，只跟着“今天拍了几张”的那条走。
@MainActor
struct ReminderPictureTests {
    private let day = DayStamp(year: 2026, month: 12, day: 25)!
    private var photo: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).image { UIColor.systemTeal.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 80, height: 60)) }
    }

    /// 真的做一个附件出来：系统收得下，文件是张图。
    @Test func attachmentIsAcceptedBySystem() async throws {
        let attachment = try await ReminderPicture.attachment(photo: photo, day: day)
        let image = try #require(UIImage(data: try Data(contentsOf: attachment.url)))
        #expect(attachment.type == "public.jpeg")
        #expect(image.size == CGSize(width: ReminderPicture.size.width * 3, height: ReminderPicture.size.height * 3))
        try? FileManager.default.removeItem(at: attachment.url)
    }

    /// 收着时的小方块整个落在照片里，不带齿孔和纸边。
    @Test func thumbnailShowsOnlyThePhoto() {
        let size = ReminderPicture.size, clip = ReminderPicture.clip
        let square = CGRect(x: clip.minX * size.width, y: clip.minY * size.height, width: clip.width * size.width, height: clip.height * size.height)
        #expect(abs(square.width - square.height) < 0.01)
        #expect(ReminderPicture.window.insetBy(dx: 4, dy: 4).contains(square))
    }

    @Test func onlyTodaysReminderCarriesThePhoto() async throws {
        let picture = try await ReminderPicture.attachment(photo: photo, day: day)
        defer { try? FileManager.default.removeItem(at: picture.url) }
        let photos = [DayPhotos.Photo(id: "a", date: .now, isFavorite: false)]
        let today = ReminderScheduler.content(for: .init(dayOffset: 0, date: .now, photoCount: 1), photos: photos, picture: picture)
        #expect(today.attachments == [picture])
        #expect(today.userInfo[Reminder.assetKey] as? String == "a")
        #expect(today.categoryIdentifier == Reminder.category)
        let later = ReminderScheduler.content(for: .init(dayOffset: 1, date: .now, photoCount: nil), photos: photos, picture: picture)
        #expect(later.attachments.isEmpty && later.userInfo.isEmpty)
        // 图没做出来，提醒照样有。
        let bare = ReminderScheduler.content(for: .init(dayOffset: 0, date: .now, photoCount: 1), photos: photos, picture: nil)
        #expect(bare.attachments.isEmpty && !bare.body.isEmpty && bare.userInfo[Reminder.assetKey] as? String == "a")
    }

    /// 照片库里没有这张（删了、没权限）：不带图，不出错。
    @Test func missingPhotoMeansNoPicture() async {
        #expect(await ReminderPicture.attachment(for: "没有这张/L0/001", day: day) == nil)
    }
}
