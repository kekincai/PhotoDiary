import SwiftUI

// 回顾页零散的几样：节标题右边的“全部”、那年今日的页点、本周回顾的附笺、手记建议的单子。

/// 点标题能看全部的那几节：标题右边一个文字按钮的样子，整行是一个按钮。
struct SectionLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @Environment(\.brand) private var brand

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                configuration.label
                Spacer(minLength: 0)
                // 和 `PaperTextStyle` 一样：墨色的字，下面一道主题色的细线。
                Text("全部")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .padding(.bottom, 3)
                    .overlay(alignment: .bottom) { Rectangle().fill(brand).frame(height: 1) }
                    // 附在标题旁边的：最大几档字号下不跟标题抢，整行本来就能点。
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .accessibilityHidden(true)
            }
            .opacity(configuration.isPressed ? 0.45 : 1)
            .contentShape(Rectangle().inset(by: -8))
            .animation(configuration.isPressed ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
        }
    }
}

/// 第几张：空着的小圈，走到的那个填实。
struct PageDots: View {
    let count: Int
    let index: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { i in
                Circle()
                    .strokeBorder(Color.ink.opacity(0.45), lineWidth: 1)
                    .background(Circle().fill(Color.ink.opacity(i == index ? 0.8 : 0)))
                    .frame(width: 7, height: 7)
            }
        }
        .animation(.snappy, value: index)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("第 \(index + 1) 篇，共 \(count) 篇")
    }
}

/// 附在七联票下面的一张笺：左边一截票根里是记号，右边是字。
struct ReviewNote: View {
    let text: String
    @Paper private var stock

    static let stub: CGFloat = 40

    var body: some View {
        Text(text)
            .font(.diary(17, relativeTo: .body))
            .lineSpacing(7)
            .foregroundStyle(Color.ink)
            .contentTransition(.interpolate)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, Self.stub + 16)
            .padding(.trailing, 16)
            .padding(.vertical, 15)
            .overlay(alignment: .topLeading) {
                IntelligenceMark().frame(width: Self.stub).padding(.top, 18)
            }
            .background { PaperCanvas(drawing: SlipDrawing(radius: 7, leading: Self.stub, inks: stock(), pixel: stock.pixel)).equatable() }
    }
}

/// 打开手记建议的那张单子：票根里是图标，右边是名字和箭头。
struct SuggestionSlip: View {
    @Paper private var stock

    var body: some View {
        HStack(spacing: 0) {
            Image("glyph.suggestion")
                .font(.system(size: 24, weight: .medium))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
                .frame(width: 56)
            Text("手记建议")
                .font(.headline)
                .foregroundStyle(Color.ink)
                .padding(.leading, 16)
            Spacer(minLength: 8)
            Image("glyph.chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.meta)
                .padding(.trailing, 16)
        }
        .frame(minHeight: 56)
        .background { PaperCanvas(drawing: SlipDrawing(radius: 7, leading: 56, inks: stock(), pixel: stock.pixel)).equatable() }
        .contentShape(.rect)
    }
}
