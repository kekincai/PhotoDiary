import SealKit
import SwiftUI

/// `MarkPalette` 在 SealKit 里（不带 SwiftUI），这两个颜色给界面用。
extension MarkPalette {
    var background: Color { Color(cgColor: Self.rgb(paper)) }
    var ink: Color { Color(cgColor: Self.rgb(self == .light ? 0x34251F : 0xFFF8E6)) }
}
