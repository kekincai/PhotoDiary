import Foundation
import SealKit

/// 当前用的印面，存在 `UserDefaults.standard` 的 `seal.face`（JSON）。解不出来退回原印。
nonisolated enum SealPreference {
    static let storageKey = "seal.face"

    static var current: SealFace {
        get {
            guard let data = UserDefaults.standard.data(forKey: storageKey),
                  let face = try? JSONDecoder().decode(SealFace.self, from: data) else { return .original }
            return face
        }
        set {
            if newValue.isOriginal {
                UserDefaults.standard.removeObject(forKey: storageKey)
            } else if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: storageKey)
            }
        }
    }
}
