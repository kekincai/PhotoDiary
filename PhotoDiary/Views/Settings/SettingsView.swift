import SealKit
import SwiftUI
import Photos
import UniformTypeIdentifiers
import UIKit

/// 设置：一张表单，每次改动立即生效。
/// 最上面是一篇示例日记：换主题色、深浅色时直接看到标签和底色的变化，点开是这篇日记存在照片说明里的原文。
/// 行首不放图标，只用行尾符号说明动作：› 进下一页，↗ 去系统设置，分享符号是导出。
struct SettingsView: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Intelligence.self) private var intelligence
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(SealPreference.storageKey) private var sealData: Data?
    @AppStorage(BrandColor.storageKey) private var brandHex = BrandColor.lake.rawValue
    @AppStorage(BrandColor.customKey) private var customHex = "#C0603A"
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .system
    @AppStorage(WeekStart.storageKey) private var weekStart: WeekStart = .default
    @AppStorage(Reminder.enabledKey) private var reminderOn = false
    @AppStorage(Reminder.timeKey) private var reminderMinutes = Reminder.defaultMinutes
    @State private var confirmRebuild = false
    /// 正在问通知权限：开关先显示成打开的，等系统弹窗的结果；这时不能再点。
    @State private var requestingNotifications = false
    @State private var notificationsDenied = false
    /// 色板展开着：只在这一页记住，下次打开设置是收起的。
    @State private var paletteOpen = false
    @State private var width: CGFloat = 0

    var body: some View {
        NavigationStack {
            Form {
                appearanceSection
                dailySection
                libraryGroup
                watchSection
                helpSection
                versionFooter
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            // 横屏、iPad、Mac 上也是一条阅读列，不铺满整个窗口。手机上用表单自己的边距（nil）：
            // 写 0 会把分组撑成通栏，跟两个子页的圆角分组不一样。
            .contentMargins(.horizontal, width > 640 ? (width - 600) / 2 : nil, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", glyph: "checkmark") { dismiss() }
                }
            }
            .confirmationDialog("重建索引？", isPresented: $confirmRebuild, titleVisibility: .visible) {
                Button(store.isLimited ? "重新读取允许访问的照片" : "重新读取整个照片库") {
                    store.rebuildIndex()
                    router.warn()
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
            .alert("通知未允许", isPresented: $notificationsDenied) {
                Button("打开设置") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                Button("取消", role: .cancel) {}
            }
            // 在系统设置里关了通知：开关跟着关掉，不显示成还在提醒。回到前台再查一次。
            .task { await checkNotifications() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                Task { await checkNotifications() }
            }
        }
        .tint(.brand(hex: brandHex))
        // 设置表单在按语言重建的那层外面：主题色自己传给子页（说明格式页的示例标签）。
        .environment(\.brand, .brand(hex: brandHex))
        // 设置表单是从 App 层弹出的，不在根视图的环境里：印面自己注入，印章页一改这里的印也跟着换。
        .sealFaceFromSettings()
    }

    private func checkNotifications() async {
        if reminderOn, await ReminderScheduler.shared.isDenied() { reminderOn = false }
    }

    // MARK: 外观：示例日记、深浅色、主题色

    private var appearanceSection: some View {
        Section {
            NavigationLink {
                CaptionFormatView()
            } label: {
                SampleEntryRow(brand: .brand(hex: brandHex))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("示例日记"))
            .accessibilityHint(Text("查看说明格式"))
            .accessibilityAddTraits(.isButton)

            // 大字号时三个词挤不下：换成一行菜单。
            if typeSize.isAccessibilitySize {
                Picker("外观", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.menu)
                .tint(Color.inkSecondary)
            } else {
                Picker("外观", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .listRowSeparator(.hidden, edges: .top)
            }

            Picker("字体", selection: Binding { DiaryFonts.shared.typeface } set: { DiaryFonts.shared.typeface = $0 }) {
                ForEach(DiaryTypeface.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.menu)
            .tint(Color.inkSecondary)
            .accessibilityIdentifier("settings.typeface")

            themeRow
            if paletteOpen {
                palette
                    .listRowSeparator(.hidden, edges: .top)
            }
            sealRow
        } header: {
            Text("外观")
        }
        .listRowBackground(Color.paperCard)
    }

    /// 印章：右边是当前的印（22 pt），点进去换印面。
    private var sealRow: some View {
        NavigationLink {
            SealSettingsView()
        } label: {
            HStack(spacing: 8) {
                Text("印章").foregroundStyle(Color.ink)
                Spacer(minLength: 12)
                SealMark(width: 22, style: SealInk.Style(tone: colorScheme == .dark ? .dark : .light))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("印章"))
        .accessibilityValue(Text(SealSettings.spoken(sealFace)))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("settings-seal")
    }

    private var sealFace: SealFace { SealSettings.face(from: sealData) }

    private var currentPreset: BrandColor? { BrandColor.allCases.first { $0.rawValue == brandHex } }

    /// 主题色：右边当前颜色的小圆点和名字，点整行展开或收起色板。
    private var themeRow: some View {
        Button {
            withAnimation(.snappy) { paletteOpen.toggle() }
        } label: {
            HStack(spacing: 8) {
                Text("主题色").foregroundStyle(Color.ink)
                Spacer(minLength: 12)
                Circle()
                    .fill(Color(hex: brandHex))
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
                Text(currentPreset?.name ?? String(localized: "自定义", bundle: .app, locale: .app))
                    .foregroundStyle(Color.inkSecondary)
                Image(paletteOpen ? "glyph.chevron.up" : "glyph.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.meta)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(currentPreset?.name ?? String(localized: "自定义", bundle: .app, locale: .app)))
        .accessibilityHint(paletteOpen ? Text("收起") : Text("展开"))
    }

    /// 九个预设，最后一格是系统调色板。原色平涂；选中的那格外面有一圈，里面有对勾，不只靠颜色区分。
    private var palette: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 44), spacing: 0),
                                 count: typeSize.isAccessibilitySize ? 4 : 5),
                  spacing: 8) {
            ForEach(BrandColor.allCases) { option in
                swatch(option)
            }
            customSwatch
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: brandHex)
    }

    private func swatch(_ option: BrandColor) -> some View {
        let selected = brandHex == option.rawValue
        return Button {
            withAnimation(.snappy) { brandHex = option.rawValue }
        } label: {
            SwatchRing(selected: selected) {
                Circle()
                    .fill(option.color)
                    .overlay {
                        Image("glyph.checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Self.checkColor(on: option.rawValue))
                            .opacity(selected ? 1 : 0)
                    }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 自选：系统调色板，格子里是上次自选的颜色。回到预设时保留它，随时可以再调。
    private var customSwatch: some View {
        let selected = currentPreset == nil
        return SwatchRing(selected: selected) {
            ColorPicker("自定义颜色", selection: Binding {
                Color(hex: selected ? brandHex : customHex)
            } set: { color in
                customHex = color.hex
                brandHex = customHex
            }, supportsOpacity: false)
            .labelsHidden()
            .scaleEffect(1.15)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 对勾在浅色块上用黑、深色块上用白：纯白、亮黄这种自选色上也看得见。
    static func checkColor(on hex: String) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(Color(hex: hex)).getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance > 0.6 ? .black : .white
    }

    // MARK: 日常：提醒、语言、一周起始日、Apple Intelligence

    private var dailySection: some View {
        Section {
            Toggle("晚间提醒", isOn: reminderBinding)
                .disabled(requestingNotifications)
            if reminderOn {
                DatePicker("提醒时间", selection: reminderTime, displayedComponents: .hourAndMinute)
            }
            Picker("界面语言", selection: languageBinding) {
                ForEach(AppLanguage.allCases) { option in
                    Text(option.displayName).tag(option)
                }
            }
            // 右边的值跟“主题色”那行一样是墨色：主题色留给开关和选中态。
            .tint(Color.inkSecondary)
            Picker("一周从", selection: $weekStart) {
                ForEach(WeekStart.allCases) { option in
                    Text(option.name).tag(option)
                }
            }
            .tint(Color.inkSecondary)
            // 机型支持 Apple Intelligence 才有这一行：搜索、建议标签、本周回顾的总开关。
            if intelligence.isEligible {
                @Bindable var intelligence = intelligence
                Toggle(isOn: $intelligence.enabled) { Text(verbatim: "Apple Intelligence") }
            }
        } header: {
            Text("日常")
        }
        .listRowBackground(Color.paperCard)
    }

    // MARK: 照片与日记：访问范围、隐藏的说明、说明格式、导出

    private var libraryGroup: some View {
        let hiddenCount = store.hiddenCaptionCounts().values.reduce(0, +)
        return Section {
            accessRow
            if store.isLimited {
                Button {
                    LimitedLibrary.present(store: store)
                } label: {
                    TrailingSymbolRow(title: Text("选择更多照片"), symbol: "glyph.plus")
                }
            }
            NavigationLink {
                HiddenCaptionsView()
            } label: {
                LabeledContent {
                    if hiddenCount > 0 { Text("\(hiddenCount) 张").monospacedDigit().foregroundStyle(Color.inkSecondary) }
                } label: {
                    Text("隐藏的说明").foregroundStyle(Color.ink)
                }
            }
            NavigationLink {
                CaptionFormatView()
            } label: {
                Text("说明格式").foregroundStyle(Color.ink)
            }
            let export = MarkdownExport(store: store, filename: String(localized: "照片日记", bundle: .app, locale: .app) + ".md")
            ShareLink(item: export, preview: SharePreview(export.filename, image: Image.bridged("doc"))) {
                TrailingSymbolRow(title: Text("导出全部日记"), value: Text(verbatim: "Markdown"), symbol: "glyph.share")
            }
        } header: {
            Text("照片与日记")
        } footer: {
            // 导出的只是现在列出来的日记：有限访问、隐藏了说明、索引还没读完时，说清楚不是整个照片库的备份。
            if store.isLimited || hiddenCount > 0 || !store.hasLoaded {
                Text("仅导出当前列出的日记，不含照片。")
            }
        }
        .listRowBackground(Color.paperCard)
    }

    /// 照片访问：显示当前范围；能打开系统设置时整行就是去设置的按钮。
    @ViewBuilder private var accessRow: some View {
        if let url = URL.photoAccessSettings {
            Button {
                openURL(url)
            } label: {
                TrailingSymbolRow(title: Text("照片访问"), value: Text(accessText), symbol: "glyph.arrow.out")
            }
        } else {
            LabeledContent {
                Text(accessText).foregroundStyle(Color.inkSecondary)
            } label: {
                Text("照片访问").foregroundStyle(Color.ink)
            }
        }
    }

    private var accessText: String {
        switch store.authorization {
        case .authorized: String(localized: "完整访问", bundle: .app, locale: .app)
        case .limited: String(localized: "有限访问", bundle: .app, locale: .app)
        case .denied, .restricted: String(localized: "未允许", bundle: .app, locale: .app)
        default: String(localized: "未设置", bundle: .app, locale: .app)
        }
    }

    // MARK: Apple Watch

    @ViewBuilder private var watchSection: some View {
        let bridge = WatchBridge.shared
        if bridge.status != .unsupported {
            Section {
                LabeledContent {
                    Text(watchStatusText(bridge)).foregroundStyle(Color.inkSecondary)
                } label: {
                    Text("状态").foregroundStyle(Color.ink)
                }
                if bridge.status == .ready {
                    Button {
                        Task { await bridge.syncNow() }
                    } label: {
                        TrailingSymbolRow(title: bridge.isSending ? Text("正在发送…") : Text("立即同步到手表"),
                                          symbol: "glyph.refresh", working: bridge.isSending)
                    }
                    .disabled(bridge.isSending)
                }
            } header: {
                Text(verbatim: "Apple Watch")
            } footer: {
                if bridge.status == .appNotInstalled {
                    Text("在 iPhone 的 Watch App 里安装“照片日记”，就能在手表上回看日记、口述感想。")
                }
            }
            .listRowBackground(Color.paperCard)
        }
    }

    private func watchStatusText(_ bridge: WatchBridge) -> String {
        switch bridge.status {
        case .unsupported: ""
        case .notPaired: String(localized: "未配对", bundle: .app, locale: .app)
        case .appNotInstalled: String(localized: "未安装", bundle: .app, locale: .app)
        case .ready:
            if let sent = bridge.lastSent {
                // 只说发出去的时间：没有手表的回执，不说手表已经收到。相对时间按界面语言写。
                String(localized: "上次发送 · \(DiaryDates.relative(sent))", bundle: .app, locale: .app)
            } else {
                String(localized: "已连接", bundle: .app, locale: .app)
            }
        }
    }

    // MARK: 帮助：诊断日志、重建索引

    private var helpSection: some View {
        Section {
            ShareLink(item: DiagnosticLog(), preview: SharePreview(DiagnosticLog.filename, image: Image.bridged("doc"))) {
                TrailingSymbolRow(title: Text("导出诊断日志"), symbol: "glyph.share")
            }
            Button {
                confirmRebuild = true
            } label: {
                TrailingSymbolRow(title: Text("重建索引"), symbol: "glyph.refresh", working: isReading)
            }
        } header: {
            Text("帮助")
        } footer: {
            Text("联系开发者时附上诊断日志，里面没有日记正文。")
        }
        .listRowBackground(Color.paperCard)
    }

    /// 正在整库读取（重建索引，或第一次读取）。
    private var isReading: Bool {
        if case .scanning = store.syncState { true } else { false }
    }

    /// 页尾一行：App 名和版本（构建号）。
    private var versionFooter: some View {
        Section {
            EmptyView()
        } footer: {
            // 页尾署名：App 名和版本上方一枚小印。
            VStack(spacing: 10) {
                SealMark(width: 22, style: SealInk.Style(tone: colorScheme == .dark ? .dark : .light))
                HStack(spacing: 12) {
                    Text("照片日记")
                    Text(verbatim: Self.versionText).monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
    }

    private static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    // MARK: 晚间提醒

    /// 打开时先问通知权限；没允许就弹回关闭。
    private var reminderBinding: Binding<Bool> {
        Binding {
            reminderOn || requestingNotifications
        } set: { on in
            guard on else {
                reminderOn = false
                Task { await ReminderScheduler.shared.reschedule(store: store) }
                return
            }
            guard !requestingNotifications else { return }
            requestingNotifications = true
            Task {
                let granted = await ReminderScheduler.shared.requestAuthorization()
                withAnimation { reminderOn = granted }
                requestingNotifications = false
                notificationsDenied = !granted
                await ReminderScheduler.shared.reschedule(store: store)
            }
        }
    }

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: reminderMinutes / 60, minute: reminderMinutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            reminderMinutes = (c.hour ?? 21) * 60 + (c.minute ?? 0)
            ReminderScheduler.shared.rescheduleSoon(store: store)
        }
    }

    /// 先切换语言再写入设置，App 按新语言重建界面。
    private var languageBinding: Binding<AppLanguage> {
        Binding {
            language
        } set: { new in
            AppLanguage.apply(new)
            language = new
        }
    }
}

/// 一行：左边标题，右边可选的值和一个说明动作的符号（↗ 去系统设置、分享、↻）。
private struct TrailingSymbolRow: View {
    let title: Text
    var value: Text? = nil
    let symbol: String
    /// 这一行的事正在做：行尾的符号转起来。
    var working = false

    var body: some View {
        HStack(spacing: 8) {
            title.foregroundStyle(Color.ink)
            Spacer(minLength: 12)
            if let value { value.foregroundStyle(Color.inkSecondary) }
            Group {
                if working {
                    InkSpinner(.small, color: .meta)
                } else {
                    Image(symbol)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.meta)
                }
            }
            .accessibilityHidden(true)
        }
        .contentShape(.rect)
    }
}

/// 色板的一格：44pt 点按区，30pt 色面；选中时隔一道缝再加一圈外环。
private struct SwatchRing<Content: View>: View {
    let selected: Bool
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(width: 30, height: 30)
            .padding(4)
            .overlay(Circle().strokeBorder(selected ? Color.ink : .clear, lineWidth: 2))
            .frame(width: 44, height: 44)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
    }
}

/// 设置顶上的示例日记：一张样片、日期、第一句和标签。标签用当前主题色，换色时跟着变。
/// 示例是写死在包里的，不读相册、不进索引；标签不能点开用户的同名标签。
private struct SampleEntryRow: View {
    let brand: Color

    var body: some View {
        let sample = CaptionSample.current
        HStack(alignment: .center, spacing: 14) {
            Image("CaptionSample")
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 88, height: 88)
                .clipShape(.rect(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("示例 · \(DiaryDates.full(sample.firstDay))")
                    .font(.caption)
                    .foregroundStyle(Color.meta)
                Text(sample.display.title)
                    .font(.diary(17, bold: true, relativeTo: .headline))
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !sample.tagLine.isEmpty {
                    Text(verbatim: sample.tagLine)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(brand)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// 说明格式的示例：设置顶上的示例日记和说明格式页用同一段，三种语言各一份。
struct CaptionSample {
    let caption: String
    let display: CaptionDisplay

    static var current: CaptionSample {
        let caption = String(localized: "风很舒服，第一次用新镜头拍日落 #旅行#\n— 2026.10.31\n\n三年后再看，还是喜欢这张\n— 2029.11.02", bundle: .app, locale: .app)
        return CaptionSample(caption: caption, display: CaptionDisplay(caption: caption))
    }

    /// 第一段的写作日期，示例里当作拍摄日。
    var firstDay: DayStamp { display.displaySegments.first?.date ?? DayStamp(year: 2026, month: 10, day: 31)! }
    var tagLine: String { display.tags.map { "#\($0)#" }.joined(separator: " ") }
}

/// 本次运行以来的日志，分享时才读取。日志里从不记说明正文。
struct DiagnosticLog: Transferable {
    static let filename = "PhotoDiary-log.txt"

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { _ in
            let url = URL.temporaryDirectory.appending(path: filename)
            try await Log.export().write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}

/// 全部日记的 Markdown，分享时才拼（拼一遍要遍历全部日记，不能在设置页每次重绘时做）。
struct MarkdownExport: Transferable {
    let store: DiaryStore
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { export in
            let text = await export.store.markdownExport()
            let url = URL.temporaryDirectory.appending(path: export.filename)
            try text.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}

