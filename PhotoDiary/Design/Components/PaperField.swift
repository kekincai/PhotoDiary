import SwiftUI

// 自绘的输入框：一张查询单。纸和荷札是同一张，中间印着框和一道填写线，墨色光标；两端可以各带一截票根——
// 左边一截放图标（搜索框的镜子），右边一截是清除键，有字才出现。搜索框、便笺里的改名是同一张单子的两个尺寸。

extension View {
    /// 垫在输入文字（和它的图标、清除键）底下的单子。里面标了 `slipStub` 的那一段做成票根，用撕线隔开。
    /// 里面的输入框拿到键盘时，印框和填写线换成主题色。
    func paperField(cornerRadius: CGFloat) -> some View { modifier(PaperFieldSheet(radius: cornerRadius)) }

    /// 不是用来填的单子：没有填写线，选中时纸面带水色（长按底栏弹出的那几张）。
    func paperSlip(radius: CGFloat = 8, picked: Bool = false) -> some View {
        modifier(SlipSheet(radius: radius, ruled: false, framed: picked, picked: picked, focused: false))
    }

    /// 这一段是单子左端或右端的一截票根。
    func slipStub(_ side: HorizontalEdge) -> some View { anchorPreference(key: SlipStubKey.self, value: .bounds) { [side: $0] } }
}

private struct SlipStubKey: PreferenceKey {
    static var defaultValue: [HorizontalEdge: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [HorizontalEdge: Anchor<CGRect>], nextValue: () -> [HorizontalEdge: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private struct PaperFieldSheet: ViewModifier {
    let radius: CGFloat
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .foregroundStyle(Color.ink)
            .tint(Color.ink)
            .modifier(SlipSheet(radius: radius, ruled: true, framed: true, picked: false, focused: focused))
    }
}

/// 按里面标的票根，把单子画在底下。
private struct SlipSheet: ViewModifier {
    let radius: CGFloat, ruled: Bool, framed: Bool, picked: Bool, focused: Bool
    @Paper private var paper

    func body(content: Content) -> some View {
        content
            .backgroundPreferenceValue(SlipStubKey.self) { stubs in
                GeometryReader { proxy in
                    PaperCanvas(drawing: SlipDrawing(radius: radius, leading: stubs[.leading].map { proxy[$0].maxX },
                                                     trailing: stubs[.trailing].map { proxy.size.width - proxy[$0].minX },
                                                     ruled: ruled, focused: focused, framed: framed, picked: picked, inks: paper(), pixel: paper.pixel))
                        .equatable()
                }
            }
            .transformPreference(SlipStubKey.self) { $0 = [:] }
    }
}

/// 行尾的清除键：一笔“乂”，有字才放。只清空文字，键盘留着接着写。在单子里自己就是右端那截票根。
struct PaperClearButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image("glyph.xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.inkSecondary)
                .frame(width: 44)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.press)
        .slipStub(.trailing)
        .accessibilityLabel(Text("清除"))
    }
}
