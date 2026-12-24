import SealKit
import SwiftUI
import Photos

/// 首次打开：说明为什么需要完整的照片库读写权限。系统“欢迎页”的样式：印章、标题、三条要点、底部一个主要按钮。
struct PermissionView: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.brand) private var brand
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @Environment(\.displayScale) private var displayScale
    @Environment(\.sealFace) private var sealFace
    @State private var requesting = false
    @State private var appeared = false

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
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            icon
                .padding(.bottom, Metrics.Spacing.xl)
            // 像画册的扉页：标题上方一小段主题色细线。
            Capsule()
                .fill(brand)
                .frame(width: 32, height: 2)
                .padding(.bottom, 14)
                .accessibilityHidden(true)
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
                    Task { await store.requestAccess(); requesting = false }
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

    /// 标题上方直接画在页面上的一枚印，不垫图标那样的底板。
    private var icon: some View {
        SealMark(width: Self.sealWidth, style: sealStyle)
    }

    private static let sealWidth: CGFloat = 84
    private var sealStyle: SealInk.Style { SealInk.Style(tone: colorScheme == .dark ? .dark : .light) }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: Metrics.Spacing.l) {
            Image(symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.ink)
                .frame(width: 42, height: 42)
                .galleryCard(cornerRadius: 12)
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
