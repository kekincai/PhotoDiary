import Foundation

/// 某一天拍的照片。按拍摄日期直接问照片库要那一天的，不读说明、不扫全库；用到时才问。
nonisolated enum DayPhotos {
    /// 这一天从零点到第二天零点（不含）。
    static func range(of day: DayStamp) -> Range<Date> {
        let calendar = Calendar.diary
        let start = calendar.startOfDay(for: day.date)
        return start..<(calendar.date(byAdding: .day, value: 1, to: start) ?? start)
    }

    /// 这一天还没写日记的照片（日历里点空日子、某一天页要不要给“从照片写”）。
    @MainActor
    static func unwritten(on day: DayStamp, store: DiaryStore) async -> [String] {
        let photos = await Task.detached(priority: .userInitiated) { Reminder.photos(on: day) }.value
        return photos.map(\.id).filter { store.entry($0) == nil }
    }
}
