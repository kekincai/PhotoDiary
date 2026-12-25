import SealKit
import SwiftUI
import Photos

/// 首次打开：说明为什么需要完整的照片库读写权限。系统“欢迎页”的样式：一枚小票（图标那幅画）、标题、三条要点、底部一个主要按钮。
/// 授权通过后太阳先升一次，再由 `onGranted` 换成主界面。
struct PermissionView: View {
    let onGranted: () -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @Environment(\.displayScale) private var displayScale
    @Environment(\.sealFace) private var sealFace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var requesting = false
    @State private var appeared = false
    /// 授权通过后正在升的太阳；平时是空的，画停在清晨（深色是没有太阳的夜里）。
    @State private var sunrise: CGFloat?

    private var denied: Bool { store.authorization == .denied || store.authorization == .restricted }

    var body: some View {
        // 大字号时一屏放不下：可以滚动，字号小时内容不够一屏就照常居中。
        ViewThatFits(in: .vertical) {
            page
            ScrollView { page.padding(.vertical, Metrics.Spacing.xl) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas.ignoresSafeArea())
        .opacity(appeared ? 1 : 0)
        .task {
            withAnimation(.easeOut(duration: 0.35)) { appeared = true }
        }
        .task(id: store.canRead) { await greet() }
    }

    /// 允许了（在系统弹框里，或去设置里改了回来）：太阳从山后升起来，再进主界面。
    private func greet() async {
        guard store.canRead else { return }
        if !reduceMotion {
            sunrise = 0
            // 先让没有太阳的那一帧画出来，再往上升。
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.easeOut(duration: Self.sunriseSeconds)) { sunrise = 1 }
            try? await Task.sleep(for: .seconds(Self.sunriseSeconds))
        }
        guard !Task.isCancelled else { return }
        onGranted()
    }

    private static let sunriseSeconds = 0.8

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            ticket
                .padding(.bottom, Metrics.Spacing.xl)
            Text("照片里有光\n字里有那天的风")
                .font(.largeTitle.bold())
                .lineSpacing(6)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Metrics.Spacing.xxl)

            VStack(alignment: .leading, spacing: Metrics.Spacing.xl) {
                point("glyph.album", "落笔", "日记就写在原照片的「说明」里，无需另存一份。")
                point("glyph.pencil", "续写", "在「照片」里起个头，回到这里慢慢写。")
                point("glyph.cloud", "重读", "日记随 iCloud 照片同步。在「照片」里搜几个字，就能找回那一天。")
            }
            Spacer(minLength: 0)
            Spacer(minLength: 0)

            Button {
                // 请求中不用 disabled：按钮会变灰，白色的转圈就看不见了。
                guard !requesting else { return }
                if denied {
                    if let url = URL.photoAccessSettings { openURL(url) }
                } else {
                    requesting = true
                    Task {
                        await store.requestAccess()
                        // 允许了就一直转到换成主界面，按钮上的字不再闪回来。
                        requesting = store.canRead
                    }
                }
            } label: {
                (denied ? Text("前往“设置”允许访问照片") : Text("允许访问照片"))
                    .font(.headline)
                    .opacity(requesting ? 0 : 1)
                    .overlay { if requesting { InkSpinner(.small, color: .white) } }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.capsule)
            .tint(brand)

            // 第一次请求时系统弹窗自带用途说明；只有被拒绝后才说明需要什么权限。
            if denied {
                Text("需要“完整访问”才能读取和写入照片说明。也可以只选部分照片。")
                    .font(.footnote)
                    .foregroundStyle(Color.meta)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, Metrics.Spacing.l)
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, Metrics.Spacing.m)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }

    /// 一枚小票：齿孔边的相纸，票面是图标那幅画。画里的太阳就是印，这一页不再另盖一枚。
    private var ticket: some View {
        let night = colorScheme == .dark, edge = StampEdge(radius: 3.4)
        return edge
            // 夜里用图标深色版的纸色：和夜空分得开，看得出是一枚票。
            .fill(night ? Color(cgColor: MarkPalette.rgb(StampScene.Look.night.paper)) : Color.paperCard)
            .overlay { edge.stroke(Color.rim, lineWidth: 0.5) }
            .shadow(color: .black.opacity(0.14), radius: 7, y: 4)
            .overlay {
                ScenePicture(rise: sunrise ?? (night ? 0 : 1), climb: 0, look: night ? .night : .day, night: night,
                             sun: ScenePicture.sun(sealFace, night: night, pixels: Int(40 * displayScale)), zoom: 1.107, left: 0.05)
                    .clipShape(.rect(cornerRadius: 1.5))
                    .padding(10)
            }
            .frame(width: Self.ticketSize.width, height: Self.ticketSize.height)
            .rotationEffect(.degrees(-3))
            .accessibilityHidden(true)
    }

    static let ticketSize = CGSize(width: 132, height: 160)

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: Metrics.Spacing.l) {
            Image(symbol)
                .font(.system(size: 24, weight: .medium))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.ink, Color.glyphTone, Color.sun)
                .frame(width: 28, alignment: .leading)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).foregroundStyle(Color.ink)
                Text(text).font(.subheadline).foregroundStyle(Color.meta)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
