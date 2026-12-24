import CoreGraphics
import Foundation

/// 印面：石头上刻的东西，可以在设置里换。印泥、盖法、位置都不跟着变，见 docs/seal-design.md“印蜕怎么画”的“印面”。
public nonisolated struct SealFace: Hashable, Codable, Sendable {
    /// 白文：红底白字；朱文：白底红字带边框。
    public enum Cut: String, Codable, Sendable { case white, red }
    public enum Shape: String, Codable, Sendable { case square, round }

    /// nil 是原印：手绘的“記”（`DiarySeal` 的矢量，只有白文方印）。
    public var text: String?
    public var cut: Cut
    public var shape: Shape

    /// 去掉空白、截到 `maxLength` 个字（按字素算）；空的退回原印。原印只有白文方印。
    public init(text: String?, cut: Cut = .white, shape: Shape = .square) {
        let cleaned = text.map { String($0.filter { !$0.isWhitespace }.prefix(Self.maxLength)) }
        if let cleaned, !cleaned.isEmpty {
            self.text = cleaned
            self.cut = cut
            self.shape = shape
        } else {
            self.text = nil
            self.cut = .white
            self.shape = .square
        }
    }

    public static let original = SealFace(text: nil)
    /// 原印、朱文“記”、圆印“記”、“日記”。
    public static let presets: [SealFace] = [
        .original,
        SealFace(text: "記", cut: .red),
        SealFace(text: "記", shape: .round),
        SealFace(text: "日記"),
    ]
    public static let maxLength = 4

    public var isOriginal: Bool { text == nil }

    /// 圆印只排 1–2 字，多了按方印排。
    public var layoutShape: Shape { shape == .round && characters.count <= 2 ? .round : .square }

    public var characters: [String] { (text ?? "").map(String.init) }

    private enum CodingKeys: String, CodingKey { case text, cut, shape }

    /// 解码也走同一套清理：存的是旧版本或手改过的数据也不会排出 5 个字。
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(text: try c.decodeIfPresent(String.self, forKey: .text),
                  cut: try c.decodeIfPresent(Cut.self, forKey: .cut) ?? .white,
                  shape: try c.decodeIfPresent(Shape.self, forKey: .shape) ?? .square)
    }

    // MARK: - 排字

    /// 每个字的格子，印面坐标（0…1，y 朝下），按读的顺序。`stretch`：这一格的字纵横都拉满（3 字印右列那一个）。
    public struct Cell: Equatable, Sendable {
        public var rect: CGRect
        public var stretch = false
    }

    /// 印文里没有汉字、假名、谚文（全是拉丁字母、数字、符号）时横排读：竖着摞的“K / C”“22 / 60”读不出来。
    public var readsHorizontally: Bool {
        !(text ?? "").unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x1100...0x11FF, 0x2E80...0x2FDF, 0x3040...0x30FF, 0x3100...0x312F, 0x3130...0x318F,
                 0x31A0...0x31FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF,
                 0xFF66...0xFF9D, 0x20000...0x3FFFF:
                true
            default:
                false
            }
        }
    }

    /// 含汉字（姓名印的读法）：1 字居中；2 字上下；3 字右列 1 字、左列 2 字；4 字两列，右上起、从上到下、从右到左。
    /// 横排（全是拉丁字母、数字）：1–3 个排成一行、各自拉满格子；4 个 2×2，从左到右、从上到下。
    public func cells() -> [Cell] {
        let box = contentBox()
        let count = characters.count
        let w = box.width, h = box.height
        func r(_ x: CGFloat, _ y: CGFloat, _ cw: CGFloat, _ ch: CGFloat) -> CGRect {
            CGRect(x: box.minX + x * w, y: box.minY + y * h, width: cw * w, height: ch * h)
        }
        if readsHorizontally && count > 1 {
            if count == 4 {
                return [Cell(rect: r(0, 0, 0.5, 0.5)), Cell(rect: r(0.5, 0, 0.5, 0.5)),
                        Cell(rect: r(0, 0.5, 0.5, 0.5)), Cell(rect: r(0.5, 0.5, 0.5, 0.5))]
            }
            let part = 1 / CGFloat(count)
            return (0..<count).map { Cell(rect: r(CGFloat($0) * part, 0, part, 1), stretch: true) }
        }
        switch count {
        case 0: return []
        case 1: return [Cell(rect: box)]
        case 2: return [Cell(rect: r(0, 0, 1, 0.5)), Cell(rect: r(0, 0.5, 1, 0.5))]
        case 3: return [Cell(rect: r(0.5, 0, 0.5, 1), stretch: true),
                        Cell(rect: r(0, 0, 0.5, 0.5)), Cell(rect: r(0, 0.5, 0.5, 0.5))]
        default: return [Cell(rect: r(0.5, 0, 0.5, 0.5)), Cell(rect: r(0.5, 0.5, 0.5, 0.5)),
                         Cell(rect: r(0, 0, 0.5, 0.5)), Cell(rect: r(0, 0.5, 0.5, 0.5))]
        }
    }

    /// 排字的范围：白文留一圈红边；朱文让出外框和一条空。圆印取圆里内接的方或竖长方。
    public func contentBox() -> CGRect {
        let red = cut == .red
        if layoutShape == .round {
            // 圆里能放字的半径：白文留 0.06，朱文让出外框 0.07 再空 0.03。
            let radius: CGFloat = red ? 0.40 : 0.44
            // 1 字取内接正方；2 字取竖长方（宽:高 ≈ 0.74），横排的两个字母取横长方；四角都在圆里。
            let (w, h): (CGFloat, CGFloat) = characters.count <= 1
                ? (radius * sqrt(2), radius * sqrt(2))
                : readsHorizontally ? (radius * 1.60, radius * 1.18) : (radius * 1.18, radius * 1.60)
            return CGRect(x: 0.5 - w / 2, y: 0.5 - h / 2, width: w, height: h)
        }
        let inset: CGFloat = red ? 0.12 : 0.09
        return CGRect(x: inset, y: inset, width: 1 - 2 * inset, height: 1 - 2 * inset)
    }

    /// 朱文的外框线宽（占印面边长）。
    public static let frameWidth: CGFloat = 0.07
    /// 方印的圆角（占印面边长），和日期印一样。
    public static let corner: CGFloat = 0.08
}
