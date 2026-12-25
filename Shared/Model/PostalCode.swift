import Foundation

/// 拍摄地的邮编，连同是哪个国家的：日本的排成 3 格加 4 格、前面有邮便记号，别处按实际有几位排几格。
/// 存成一行字“JP 107-0061”；查过、但那里没有邮编的存成“JP ”或空字，和还没查过（nil）分开，不会反复去查。
nonisolated struct PostalCode: Hashable, Sendable {
    var country: String
    var code: String

    init(country: String?, code: String?) {
        self.country = country ?? ""
        self.code = code ?? ""
    }

    init(stored: String) {
        let parts = stored.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        self.init(country: parts.first, code: parts.count > 1 ? parts[1] : nil)
    }

    var stored: String { country.isEmpty && code.isEmpty ? "" : "\(country) \(code)" }

    static let japaneseLength = 7
    static let most = 8

    /// 一格一个字：去掉空格和连字符，字母也照填，最多 8 格。
    var characters: [Character] { Array(code.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(Self.most)) }
    var isJapanese: Bool { country == "JP" && [0, Self.japaneseLength].contains(characters.count) }
}
