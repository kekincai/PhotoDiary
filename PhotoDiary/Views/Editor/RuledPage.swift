import SwiftUI
import UIKit

/// 明信片背面的横格：线距就是正文的行高，每一行字都坐在线上。右上角贴着邮票，头几行的格子短一截，字绕开它。
/// 正文、以前写的字、占位的提示都按这一份排，行和线才对得齐。
struct RuledPage: Equatable {
    /// 正文的字号，跟动态字体缩放。
    static let size: CGFloat = 19
    /// 第一行离卡边，和字离两侧卡边。
    static let top: CGFloat = 10
    static let side: CGFloat = 20

    /// 一行多高，也是两条线之间的距离。
    let pitch: CGFloat
    /// 字的基线、线，在一行里离行顶多远：字坐在线上。
    let baseline: CGFloat
    let rule: CGFloat
    /// 正文前面以前写的字占几行（追加感想）。
    var earlier = 0
    /// 右上角留给邮票和邮戳的地方：从字的右边算起多宽，占头几行。
    var stamp = Notch.none

    struct Notch: Equatable {
        var width: CGFloat
        var rows: Int
        static let none = Notch(width: 0, rows: 0)
    }

    init(font: UIFont = DiaryFonts.shared.uiFont(size: RuledPage.size)) {
        pitch = Self.pitch(of: font)
        // 行高固定以后，中文、英文、表情的基线都在行底往上一个 descender。中文的字脚比基线低一点，线让出这一点。
        baseline = pitch + font.descender
        rule = baseline + font.pointSize * 0.15
    }

    /// 横格是淡淡的墨；增强对比度时深一档。写字的纸和详情页的背面是同一种线。
    static func ruleOpacity(dark: Bool, high: Bool) -> Double { high ? 0.3 : (dark ? 0.16 : 0.13) }

    /// 中文行自然的高度再加一截行距，和详情页的正文一样疏。
    static func pitch(of font: UIFont) -> CGFloat { (font.pointSize * 1.4 + 9.5).rounded() }

    /// 把第一行、头几行让给邮票的那个角：`size` 是邮票和邮戳从卡的右上角量起占的地方。
    mutating func reserve(_ size: CGSize) {
        stamp = Notch(width: max(0, size.width - Self.side), rows: Int(((size.height - Self.top) / pitch).rounded(.up)))
    }

    /// 文字从第几行开始排，前面的那几行就不再绕了。
    func notch(from row: Int) -> Notch {
        row >= stamp.rows ? .none : Notch(width: stamp.width, rows: stamp.rows - row)
    }

    /// 排这一段字时要绕开的地方，容器坐标。底边收一点，不碰到下一行。
    func exclusion(from row: Int, width: CGFloat) -> [UIBezierPath] {
        let notch = notch(from: row)
        guard notch.rows > 0, notch.width > 0, width > 0 else { return [] }
        return [UIBezierPath(rect: CGRect(x: width - notch.width, y: 0, width: notch.width + 1, height: CGFloat(notch.rows) * pitch - 2))]
    }

    /// 一行一行正好 `pitch` 高的段落。行里夹着英文、表情也一样高。
    static func paragraph(pitch: CGFloat) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = pitch
        style.maximumLineHeight = pitch
        return style
    }
}

/// 写字的那张纸：横格画在字的后面，跟着字一起滚。
final class RuledTextView: UITextView {
    /// 换了字号、宽度、前面几行，都从这里来。
    var page = RuledPage() {
        didSet {
            if page != oldValue { fitPage() }
        }
    }

    private func fitPage() {
        textContainerInset = UIEdgeInsets(top: RuledPage.top + CGFloat(page.earlier) * page.pitch, left: RuledPage.side,
                                          bottom: page.pitch * 2, right: RuledPage.side)
        laidOut = .zero
        setNeedsLayout()
    }

    private let lines = CAShapeLayer()
    private var laidOut = CGSize.zero
    private var ruled = CGSize.zero
    /// 刚打开、键盘第一次升起来：反正要滚的话，光标下面多留两行，不贴着工具条写。
    private var opened = false

    func prepareLines() {
        lines.fillColor = nil
        lines.lineWidth = 0.5
        lines.zPosition = -1
        fitPage()
        layer.insertSublayer(lines, at: 0)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (view: RuledTextView, _) in view.tintLines() }
        tintLines()
    }

    /// 横格是淡淡的墨；增强对比度时深一档。
    private func tintLines() {
        let alpha = RuledPage.ruleOpacity(dark: traitCollection.userInterfaceStyle == .dark, high: traitCollection.accessibilityContrast == .high)
        lines.strokeColor = UIColor(Color.ink).resolvedColor(with: traitCollection).withAlphaComponent(alpha).cgColor
    }

    override func layoutSubviews() {
        let resized = laidOut != bounds.size
        if resized {
            textContainer.exclusionPaths = page.exclusion(from: page.earlier, width: bounds.width - RuledPage.side * 2)
        }
        super.layoutSubviews()
        drawLines()
        guard resized else { return }
        let shrank = bounds.height < laidOut.height || laidOut == .zero
        laidOut = bounds.size
        if shrank, isFirstResponder { revealCaret() }
        // 转场、键盘来回时矮过一下：装得下了就回到顶上，邮票不被切掉半枚。
        let furthest = max(0, contentSize.height - bounds.height)
        if !shrank, !isDragging, contentOffset.y > furthest { contentOffset.y = furthest }
    }

    /// 从第一行一直画到纸外面一屏：往上拉过头也看不到格子断掉。
    private func drawLines() {
        let size = CGSize(width: bounds.width, height: ((contentSize.height + bounds.height) / 400).rounded(.up) * 400)
        guard size != ruled || lines.name != key else { return }
        ruled = size
        lines.name = key
        let path = CGMutablePath(), right = size.width - RuledPage.side
        var row = 0
        while true {
            let y = RuledPage.top + CGFloat(row) * page.pitch + page.rule + 0.25
            guard y < size.height else { break }
            // 隔开新旧的那一行是一排齿孔，不画线。
            if row != page.earlier - 1 {
                path.move(to: CGPoint(x: RuledPage.side, y: y))
                path.addLine(to: CGPoint(x: right - (row < page.stamp.rows ? page.stamp.width : 0), y: y))
            }
            row += 1
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lines.frame = CGRect(origin: .zero, size: size)
        lines.path = path
        CATransaction.commit()
    }

    /// 横格的样子只跟这几样有关，没变就不重画。
    private var key: String { "\(page.pitch)|\(page.rule)|\(page.stamp.width)|\(page.stamp.rows)|\(page.earlier)" }

    /// 纸变矮了（键盘升起来）：光标那一行还在眼前。
    private func revealCaret() {
        guard let range = selectedTextRange else { return }
        let caret = super.caretRect(for: range.end)
        guard caret.minY.isFinite, !caret.isNull else { return }
        let snug = page.pitch * 0.3, fits = caret.maxY + snug <= contentOffset.y + bounds.height
        let room = opened || fits ? snug : page.pitch * 2
        opened = true
        let bottom = caret.maxY + room
        if bottom > contentOffset.y + bounds.height {
            // 停在整行上，顶上不露半行字。
            let past = min(bottom, contentSize.height) - bounds.height - RuledPage.top
            let hidden = RuledPage.top + max(0, (past / page.pitch).rounded(.up)) * page.pitch
            setContentOffset(CGPoint(x: 0, y: hidden), animated: false)
        } else if caret.minY < contentOffset.y {
            setContentOffset(CGPoint(x: 0, y: max(0, caret.minY)), animated: false)
        }
    }

    /// 光标跟字一样高，坐在线上；系统给的是整行那么高，会顶到上一行的字脚。
    override func caretRect(for position: UITextPosition) -> CGRect {
        let rect = super.caretRect(for: position)
        guard rect.height > 0, rect.minY.isFinite else { return rect }
        // 从行距倒推字有多高：pitch = 字号 × 1.4 + 9.5。
        let height = ((page.pitch - 9.5) / 1.4 * 1.25).rounded()
        // 这一行的线在哪：从第一行数下来，不管系统给的框是高是矮。
        let first = textContainerInset.top, row = ((rect.midY - first) / page.pitch).rounded(.down)
        return CGRect(x: rect.minX, y: first + row * page.pitch + page.rule - height + 1, width: rect.width, height: height)
    }
}

/// 印在横格上的字，只看不改：以前写的几段、还没写时的提示。
struct RuledText: UIViewRepresentable {
    let text: NSAttributedString
    let page: RuledPage
    /// 从第几行开始。
    var row = 0

    func makeUIView(context: Context) -> UITextView {
        let view = Self.blank()
        // 名字由外面给：系统把它当成一个输入框读出来就乱了。
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        if view.attributedText != text { view.attributedText = text }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        view.textContainer.exclusionPaths = page.exclusion(from: row, width: width)
        return CGSize(width: width, height: CGFloat(Self.rows(of: view, width: width, pitch: page.pitch)) * page.pitch)
    }

    private static func blank() -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = false
        view.isScrollEnabled = false
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        return view
    }

    private static func rows(of view: UITextView, width: CGFloat, pitch: CGFloat) -> Int {
        max(1, Int((view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height / pitch).rounded()))
    }

    private static let ruler = blank()

    /// 这么宽的地方要排几行。
    static func rows(_ text: NSAttributedString, page: RuledPage, width: CGFloat) -> Int {
        guard text.length > 0, width > 0 else { return 0 }
        if let last, last.page == page, last.width == width, last.text == text { return last.rows }
        ruler.textContainer.exclusionPaths = page.exclusion(from: 0, width: width)
        ruler.attributedText = text
        let rows = rows(of: ruler, width: width, pitch: page.pitch)
        last = (text, page, width, rows)
        return rows
    }

    /// 每打一个字都会问一次，字没变就不重排。
    private static var last: (text: NSAttributedString, page: RuledPage, width: CGFloat, rows: Int)?
}
