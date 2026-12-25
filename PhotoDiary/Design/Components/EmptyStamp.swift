import SwiftUI

/// 空状态：一枚小票，票面一个三色图标，票下一句话说清楚是什么空了，最多给一个动作。不再加一行解释。
struct EmptyStamp: View {
    /// 票面上的图标，`glyph.` 后面的名字。
    let glyph: String
    let title: LocalizedStringKey
    /// 票角盖一枚小日：都写过了。
    var stamped = false
    var action: (label: LocalizedStringKey, perform: () -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 小票落到位了。
    @State private var landed = false

    static let size = CGSize(width: 76, height: 92)

    var body: some View {
        VStack(spacing: 0) {
            ticket
                .scaleEffect(landed || reduceMotion ? 1 : 1.04)
                .rotationEffect(.degrees(landed || reduceMotion ? -3 : -6))
                .opacity(landed ? 1 : 0)
                .animation(reduceMotion ? .easeOut(duration: 0.2) : .drawer, value: landed)
                .padding(.bottom, 18)
                .accessibilityHidden(true)
            Text(title)
                .font(.diary(18, bold: true, relativeTo: .headline))
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.center)
            if let action {
                Button(action.label, action: action.perform)
                    .buttonStyle(.paperText)
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, Metrics.Spacing.m)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Metrics.text)
        .padding(.vertical, 32)
        .onAppear { landed = true }
    }

    private var ticket: some View {
        let edge = StampEdge(radius: 2.4)
        return edge
            .fill(Color.paperCard)
            .overlay { edge.stroke(Color.rim, lineWidth: 0.5) }
            // 投影只跟纸走，不落在图标上。
            .shadow(color: .black.opacity(0.12), radius: 5, y: 3)
            .overlay {
                Image("glyph.\(glyph)")
                    .font(.system(size: 36, weight: .medium))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
            }
            .overlay(alignment: .bottomTrailing) {
                if stamped {
                    Circle().fill(Color.sun).frame(width: 13, height: 13).padding(11)
                }
            }
            .frame(width: Self.size.width, height: Self.size.height)
    }
}
