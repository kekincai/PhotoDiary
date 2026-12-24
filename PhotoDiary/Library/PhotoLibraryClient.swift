import Foundation
import Photos

/// DiaryStore 对照片库的全部依赖。App 里是 PhotoKitLibrary，测试里换成内存里的假照片库。
nonisolated protocol PhotoLibraryClient: Sendable {
    func authorizationStatus() -> PHAuthorizationStatus
    func requestAuthorization() async -> PHAuthorizationStatus
    /// 照片库变化时回调；返回值要一直持有，释放即停止监听。
    func observeChanges(_ onChange: @escaping @MainActor @Sendable () -> Void) -> AnyObject

    func fullScan() -> AsyncStream<LibraryScanner.ScanEvent>
    func incremental(since token: Data) async throws -> LibraryScanner.IncrementalResult
    func fetchEntries(ids: [String]) -> [DiaryEntry]
    /// 照片库里现在的说明（不经过索引）。照片不在时为 nil。
    func currentCaption(for id: String) async -> String?

    func write(_ captions: [String: String?]) async throws
    func reconcileKeywords(ids: [String]) async throws
    func delete(ids: [String]) async throws
}

/// 能不能读照片库。还没授权（notDetermined）时，注册变更观察者、取 PHAsset 都会让系统自己弹出授权框，
/// 盖在开屏和权限页上面；所以 DiaryStore 以外直接碰 PhotoKit 的地方（取图缓存、晚间提醒、最近的照片）都先问这里，
/// 没权限就什么都不做。授权框只在权限页点按钮时（`DiaryStore.requestAccess`）弹出。
nonisolated enum PhotoAccess {
    /// 测试用：在这个任务里假装有 / 没有权限，不影响并行跑的其他测试。
    @TaskLocal static var override: Bool?

    static var canRead: Bool {
        if let override { return override }
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return status == .authorized || status == .limited
    }
}

/// 真实照片库，转给 LibraryScanner。
nonisolated struct PhotoKitLibrary: PhotoLibraryClient {
    func authorizationStatus() -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestAuthorization() async -> PHAuthorizationStatus {
        await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    func observeChanges(_ onChange: @escaping @MainActor @Sendable () -> Void) -> AnyObject {
        let observer = LibraryObserver(onChange: onChange)
        PHPhotoLibrary.shared().register(observer)
        return observer
    }

    func fullScan() -> AsyncStream<LibraryScanner.ScanEvent> { LibraryScanner.fullScan() }

    func incremental(since token: Data) async throws -> LibraryScanner.IncrementalResult {
        try await LibraryScanner.incremental(since: token)
    }

    func fetchEntries(ids: [String]) -> [DiaryEntry] { LibraryScanner.fetchEntries(ids: ids) }

    @concurrent
    func currentCaption(for id: String) async -> String? {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = LibraryScanner.sourceTypes
        options.prefetchAssetExtendedMetadata = true
        return PHAsset.fetchAssets(withLocalIdentifiers: [id], options: options).firstObject?.extendedMetadata.caption
    }

    func write(_ captions: [String: String?]) async throws {
        // 界面测试用：模拟写入失败，看编辑器能不能恢复原样并提示。
        if ProcessInfo.processInfo.arguments.contains("-failCaptionWrites") { throw CocoaError(.fileWriteNoPermission) }
        try await LibraryScanner.write(captions)
    }

    func reconcileKeywords(ids: [String]) async throws { try await LibraryScanner.reconcileKeywords(ids: ids) }

    func delete(ids: [String]) async throws { try await LibraryScanner.delete(ids: ids) }
}

/// PHPhotoLibraryChangeObserver：App 运行时收到变更就做一次增量同步。
nonisolated private final class LibraryObserver: NSObject, PHPhotoLibraryChangeObserver, Sendable {
    let onChange: @MainActor @Sendable () -> Void

    init(onChange: @escaping @MainActor @Sendable () -> Void) {
        self.onChange = onChange
    }

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in onChange() }
    }
}

nonisolated extension Error {
    /// 用户在系统的确认框里点了取消（改说明、删照片时系统会问一次）。这不是失败，不提示。
    var isUserCancellation: Bool {
        let e = self as NSError
        return e.domain == PHPhotosErrorDomain && e.code == PHPhotosError.userCancelled.rawValue
    }
}
