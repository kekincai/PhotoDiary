import Foundation
import Photos

/// 某一天拍的照片。按拍摄日期直接问照片库要那一天的，不读说明、不扫全库；用到时才问。
nonisolated enum DayPhotos {
    /// 这一天从零点到第二天零点（不含）。
    static func range(of day: DayStamp) -> Range<Date> {
        day.start..<day.adding(days: 1).start
    }

    /// 这一天还没写日记的照片（日历里点空日子、某一天页要不要给“从照片写”）。
    @MainActor
    static func unwritten(on day: DayStamp, store: DiaryStore) async -> [String] {
        let photos = await Task.detached(priority: .userInitiated) { Self.photos(on: day) }.value
        return photos.map(\.id).filter { store.entry($0) == nil }
    }

    /// 某一天的一张照片或视频。
    struct Photo: Equatable, Sendable {
        var id: String
        var date: Date
        var isFavorite: Bool
        /// 写过日记了。照片库不知道，调用方按手里的日记填。
        var hasDiary = false
    }

    /// 这一天拍的照片和视频（不读说明）。没有照片权限时是空的。
    static func photos(on day: DayStamp) -> [Photo] {
        // 不去取：没授权时取照片会让系统自己弹出授权框。
        guard PhotoAccess.canRead else { return [] }
        let range = range(of: day)
        let (start, end) = (range.lowerBound, range.upperBound)
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@ AND (mediaType == %d OR mediaType == %d)",
                                        start as NSDate, end as NSDate, PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        options.includeAssetSourceTypes = LibraryScanner.sourceTypes
        let result = PHAsset.fetchAssets(with: options)
        var out: [Photo] = []
        result.enumerateObjects { asset, _, _ in
            out.append(Photo(id: asset.localIdentifier, date: asset.creationDate ?? start, isFavorite: asset.isFavorite))
        }
        return out
    }

    static func exists(_ id: String) -> Bool {
        guard PhotoAccess.canRead else { return false }
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = LibraryScanner.sourceTypes
        return PHAsset.fetchAssets(withLocalIdentifiers: [id], options: options).count > 0
    }
}
