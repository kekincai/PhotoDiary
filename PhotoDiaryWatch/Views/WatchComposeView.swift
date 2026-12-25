import SwiftUI

/// 口述一段：系统输入（听写、涂写、键盘），发给 iPhone 写进照片说明。
struct WatchComposeView: View {
    let assetID: String
    let mode: WatchWrite.Mode
    let day: DayStamp?

    @Environment(WatchStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sent: WatchWrite?

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                PostcardBack(assetID: assetID, day: day, text: sent?.text, state: sent.map(state))
                if let sent {
                    SentState(state: state(sent))
                    Button("完成") { dismiss() }.buttonStyle(SlipButton())
                } else {
                    dictate
                }
            }
            .padding(.horizontal, 3)
            .padding(.bottom, 8)
        }
        .watchPage()
        .navigationTitle(mode == .append ? "追加感想" : "写日记")
    }

    private var dictate: some View {
        TextFieldLink(prompt: Text(mode == .append ? "过了些日子，再看这张照片…" : "写下当时的感受")) {
            DictateLabel(mode: mode)
        } onSubmit: { text in
            send(text)
        }
        .buttonStyle(BrandButton())
    }

    private func state(_ write: WatchWrite) -> SentState.Kind {
        store.failed.contains { $0.id == write.id } ? .failed : store.confirmed.contains(write.id) ? .confirmed : .sent
    }

    private func send(_ text: String) {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        let write = WatchWrite(assetID: assetID, text: body, mode: mode)
        store.send(write)
        withAnimation(.snappy) { sent = write }
    }
}

struct DictateLabel: View {
    let mode: WatchWrite.Mode

    var body: some View { Label(mode == .append ? "口述感想" : "口述日记", image: "glyph.mic.fill") }
}

/// 明信片的背面：几道横格，照片是贴在右上角的邮票。口述的字写在格子上；iPhone 写进去了，邮票盖上今天的邮戳。
struct PostcardBack: View {
    let assetID: String
    let day: DayStamp?
    var text: String?
    var state: SentState.Kind?
    var today: DayStamp = .today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 13

    var body: some View {
        let pitch = (size * 1.5).rounded(), lines = 3
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                caption
                Spacer(minLength: 0)
                stamp
            }
            ZStack(alignment: .topLeading) {
                Path { path in
                    for i in 1...lines {
                        path.move(to: CGPoint(x: 0, y: CGFloat(i) * pitch - 0.5))
                        path.addLine(to: CGPoint(x: 400, y: CGFloat(i) * pitch - 0.5))
                    }
                }
                .stroke(Color.ink.opacity(0.22), lineWidth: 0.75)
                if let text {
                    Text(verbatim: text)
                        .font(.system(size: size))
                        .lineHeight(.exact(points: pitch))
                        .foregroundStyle(Color.ink)
                        .lineLimit(lines)
                        .transition(.opacity)
                }
            }
            .frame(height: pitch * CGFloat(lines))
            .clipped()
        }
        .padding(9)
        .paperCard()
    }

    @ViewBuilder private var caption: some View {
        if let day {
            Text(day == today ? String(localized: "今天的照片") : String(localized: "拍摄于 \(DiaryDates.full(day))"))
                .font(.caption.weight(.semibold))
                .fontDesign(.rounded)
                .foregroundStyle(Color.inkSecondary)
                .padding(.top, 2)
        }
    }

    /// 照片做成的邮票。盖戳：从大一圈落到位。
    private var stamp: some View {
        let edge = StampEdge(radius: 2), confirmed = state == .confirmed
        return WatchPicture(id: assetID, radius: 1)
            .padding(5)
            .frame(width: 66, height: 66)
            .background {
                edge.fill(.black.opacity(0.45)).offset(x: 0.5, y: 1)
                // 票的纸比明信片再亮一层，贴在上面才分得开。
                edge.fill(WatchPaper.stamp).overlay { edge.stroke(Color.rim, lineWidth: 0.5) }
            }
            .overlay(alignment: .bottomLeading) {
                if confirmed {
                    Postmark(place: DiaryDates.year(today.date), date: DiaryDates.postmark(today.date), scale: 0.84)
                        .foregroundStyle(.white.opacity(0.95))
                        .shadow(color: .black.opacity(0.7), radius: 1.5)
                        .offset(x: -19, y: -5)
                        .transition(reduceMotion ? .opacity : .scale(scale: 1.25).combined(with: .opacity))
                }
            }
            .rotationEffect(.degrees(2))
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .drawer, value: confirmed)
            .accessibilityHidden(true)
    }
}

/// 发出去以后走到哪一步：纸飞机、勾、吹歪的短册。
struct SentState: View {
    enum Kind { case sent, confirmed, failed }
    let state: Kind
    @Environment(\.brand) private var brand

    var body: some View {
        HStack(spacing: 7) {
            Group {
                switch state {
                case .sent: ToneGlyph(name: "send", size: 22)
                case .confirmed: Image("glyph.check.circle.fill").foregroundStyle(brand)
                case .failed: Image("glyph.alert").foregroundStyle(Color.ink)
                }
            }
            .font(.system(size: 22, weight: .medium))
            .transition(.opacity)
            .accessibilityHidden(true)
            Text(label)
                .font(.headline)
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: state)
        .accessibilityElement(children: .combine)
    }

    private var label: LocalizedStringKey {
        switch state {
        case .sent: "已发到 iPhone"
        case .confirmed: "已写进照片说明"
        case .failed: "没写进照片说明"
        }
    }
}
