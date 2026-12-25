import SwiftUI
import Photos
import UIKit

/// 编辑器状态：正文、光标前正在输入的标签，以及插入/补全标签的命令。
@Observable
final class EditorController {
    var text: String
    /// 光标前正在输入的标签（“#朋” → “朋”）；nil 表示不在输入标签。
    private(set) var tagQuery: String?
    var isEditing = false

    /// 正文滚了多少：邮票、以前写的字跟着它走。单独一个，滚动时只有它们重画。
    @ObservationIgnored let scroll = EditorScroll()

    @ObservationIgnored weak var textView: UITextView?
    @ObservationIgnored var brand: UIColor = .systemBlue
    /// 上次高亮时正在输入的标签范围；只移动光标、范围没变时不用重新高亮全文。
    @ObservationIgnored private var highlightedQuery: NSRange?

    init(text: String) { self.text = text }

    func insertHash() {
        guard let tv = textView else { return }
        if !tv.isFirstResponder { tv.becomeFirstResponder() }
        tv.insertText("#")
    }

    /// 把“#朋”补全为“#朋友# ”。
    func complete(_ tag: String) {
        guard let tv = textView, let range = queryRange(in: tv) else { return }
        guard let start = tv.position(from: tv.beginningOfDocument, offset: range.location),
              let end = tv.position(from: start, offset: range.length),
              let textRange = tv.textRange(from: start, to: end) else { return }
        tv.replace(textRange, withText: "#\(tag)# ")
    }

    /// 采纳建议的标签：接在正文末尾（前面留一个空格），光标跟过去。
    /// 整篇编辑时正文后面还有写作时间行：标签接在时间行前面，不接在它后面。
    func appendTag(_ tag: String) {
        guard let tv = textView else {
            text = CaptionFormat.adoptingTag(tag, in: text).text
            return
        }
        let adopted = CaptionFormat.adoptingTag(tag, in: tv.text ?? "")
        tv.text = adopted.text
        tv.selectedRange = NSRange(location: adopted.caret, length: 0)
        textDidChange(in: tv)
    }

    func dismissKeyboard() { textView?.resignFirstResponder() }

    /// 回到正文：光标和选区还在上次的位置（UITextView 收起键盘时不动它们）。
    func focus() { textView?.becomeFirstResponder() }

    /// 换成另一段文字（放回草稿）。
    func restore(_ text: String) {
        self.text = text
        guard let tv = textView else { return }
        tv.text = text
        tv.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        textDidChange(in: tv)
    }

    // MARK: 内部

    fileprivate func textDidChange(in tv: UITextView) {
        text = tv.text
        updateQuery(in: tv)
        // 输入法正在组字时不改属性，避免打断候选。
        if tv.markedTextRange == nil { highlight(tv) }
    }

    fileprivate func selectionDidChange(in tv: UITextView) {
        updateQuery(in: tv)
        // 打字时 textDidChange 已经高亮过一遍；这里只在“正在输入的标签”的下划线要挪动时再来。
        if tv.markedTextRange == nil, queryRange(in: tv) != highlightedQuery { highlight(tv) }
    }

    private func updateQuery(in tv: UITextView) {
        let newQuery: String? = queryRange(in: tv).map { r in
            let ns = tv.text as NSString
            return ns.substring(with: NSRange(location: r.location + 1, length: r.length - 1))
        }
        if newQuery != tagQuery { tagQuery = newQuery }
    }

    /// 光标前未闭合的 “#xxx” 的范围（UTF-16）。
    private func queryRange(in tv: UITextView) -> NSRange? {
        guard tv.selectedRange.length == 0 else { return nil }
        let caret = tv.selectedRange.location
        let ns = tv.text as NSString
        let lineStart = ns.lineRange(for: NSRange(location: caret, length: 0)).location
        let prefix = ns.substring(with: NSRange(location: lineStart, length: caret - lineStart))
        // 去掉已经闭合的标签后，最后一个 # 之后的内容就是正在输入的标签。
        var searchFrom = prefix.startIndex
        if let lastTag = CaptionFormat.tagMatches(in: prefix).last { searchFrom = lastTag.range.upperBound }
        let tail = prefix[searchFrom...]
        guard let hash = tail.lastIndex(where: { $0 == "#" || $0 == "＃" }) else { return nil }
        let query = tail[tail.index(after: hash)...]
        guard query.count <= CaptionFormat.maxTagLength, !query.contains(where: \.isWhitespace) else { return nil }
        let location = lineStart + prefix[..<hash].utf16.count
        return NSRange(location: location, length: caret - location)
    }

    var baseAttributes: [NSAttributedString.Key: Any] {
        let font = DiaryFonts.shared.uiFont(size: RuledPage.size)
        return [
            .font: font,
            .foregroundColor: UIColor(Color.ink),
            .paragraphStyle: RuledPage.paragraph(pitch: RuledPage.pitch(of: font)),
        ]
    }

    /// 标签在正文里高亮；正在输入的标签加下划线。
    func highlight(_ tv: UITextView) {
        let storage = tv.textStorage
        let full = NSRange(location: 0, length: storage.length)
        let text = tv.text ?? ""
        storage.beginEditing()
        storage.setAttributes(baseAttributes, range: full)
        let bold = DiaryFonts.shared.uiFont(size: RuledPage.size, bold: true)
        for match in CaptionFormat.tagMatches(in: text) {
            let r = NSRange(match.range, in: text)
            storage.addAttributes([.foregroundColor: brand, .font: bold], range: r)
        }
        let query = queryRange(in: tv)
        if let q = query {
            storage.addAttributes([.foregroundColor: brand, .underlineStyle: NSUnderlineStyle.single.rawValue], range: q)
        }
        highlightedQuery = query
        storage.endEditing()
        tv.typingAttributes = baseAttributes
    }
}

/// 正文滚动的位置。
@Observable
final class EditorScroll {
    fileprivate(set) var y: CGFloat = 0
}

/// 横格纸上的 UITextView：标签高亮，键盘上方由 SwiftUI 提供工具条。
struct DiaryTextView: UIViewRepresentable {
    let controller: EditorController
    /// 行高、线和让给邮票的地方。
    let page: RuledPage
    /// 空白时的提示，作为 VoiceOver 的提示读出来。
    var hint: String? = nil
    @Environment(\.brand) private var brand

    func makeUIView(context: Context) -> RuledTextView {
        let tv = RuledTextView()
        tv.backgroundColor = .clear
        tv.textContainer.lineFragmentPadding = 0
        tv.prepareLines()
        tv.page = page
        tv.adjustsFontForContentSizeCategory = true
        tv.keyboardDismissMode = .interactive
        tv.alwaysBounceVertical = true
        tv.delegate = context.coordinator
        tv.tintColor = UIColor(brand)
        tv.text = controller.text
        // 整篇编辑：光标落在最后一段正文的末尾，不落在写作时间行后面。
        tv.selectedRange = NSRange(location: CaptionFormat.writingOffset(in: controller.text), length: 0)
        tv.accessibilityLabel = String(localized: "日记正文", bundle: .app, locale: .app)
        tv.accessibilityHint = hint
        controller.textView = tv
        context.coordinator.observeTextSettings(of: tv)
        controller.brand = UIColor(brand)
        controller.highlight(tv)
        Task { tv.becomeFirstResponder() }
        return tv
    }

    func updateUIView(_ tv: RuledTextView, context: Context) {
        let resized = tv.page.pitch != page.pitch
        tv.page = page
        controller.brand = UIColor(brand)
        tv.tintColor = UIColor(brand)
        tv.accessibilityHint = hint
        if resized, tv.markedTextRange == nil { controller.highlight(tv) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(controller) }

    final class Coordinator: NSObject, UITextViewDelegate {
        let controller: EditorController
        private var observers: [NSObjectProtocol] = []
        init(_ controller: EditorController) { self.controller = controller }

        /// 正文的字体属性是自己设的：动态字体、粗体文本一变就重新排一遍，不然要等下一次打字才变。
        func observeTextSettings(of tv: UITextView) {
            let center = NotificationCenter.default
            for name in [UIContentSizeCategory.didChangeNotification, UIAccessibility.boldTextStatusDidChangeNotification] {
                observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self, weak tv] _ in
                    MainActor.assumeIsolated {
                        guard let tv, tv.markedTextRange == nil else { return }
                        self?.controller.highlight(tv)
                    }
                })
            }
        }

        isolated deinit {
            for observer in observers { NotificationCenter.default.removeObserver(observer) }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if controller.scroll.y != scrollView.contentOffset.y { controller.scroll.y = scrollView.contentOffset.y }
        }
        func textViewDidChange(_ tv: UITextView) { controller.textDidChange(in: tv) }
        func textViewDidChangeSelection(_ tv: UITextView) { controller.selectionDidChange(in: tv) }
        func textViewDidBeginEditing(_ tv: UITextView) { controller.isEditing = true }
        func textViewDidEndEditing(_ tv: UITextView) { controller.isEditing = false }
    }
}
