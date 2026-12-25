import SwiftUI

// 自绘的输入框：一条纸，细墨线的边，墨色光标。搜索框和便笺里的改名共用。

extension View {
    /// 输入框的纸：垫在输入文字（和它的图标、清除键）底下。
    func paperField(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        return background {
            shape.fill(Color.paperCard)
                .overlay { shape.strokeBorder(Color.ink.opacity(0.4), lineWidth: 0.5) }
        }
        .foregroundStyle(Color.ink)
        .tint(Color.ink)
    }
}

/// 行尾的清除键：一笔“乂”，有字才放。只清空文字，键盘留着接着写。
struct PaperClearButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image("glyph.xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.inkSecondary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.press)
        .accessibilityLabel(Text("清除"))
    }
}
