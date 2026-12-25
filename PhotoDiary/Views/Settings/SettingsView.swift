import SealKit
import SwiftUI
import Photos
import UniformTypeIdentifiers
import UIKit

/// 设置：一间邮局的大厅。最上面是一张明信片样张，换外观、主题色、印面时它跟着变；
/// 下面四个编了号的窗口：邮票、收寄、信箱、问询，每个窗口压着一张单据。每次改动立即生效。
/// 行首不放图标，只用行尾符号说明动作：› 进下一页，↗ 去系统设置，分享符号是导出。件在 SettingsParts.swift 和 SettingsStationery.swift。
struct SettingsView: View {
    @Environment(DiaryStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Intelligence.self) private var intelligence
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SealPreference.storageKey) private var sealData: Data?
    @AppStorage(BrandColor.storageKey) private var theme: BrandColor = .lake
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .system
    @AppStorage(Reminder.enabledKey) private var reminderOn = false
    @AppStorage(Reminder.timeKey) private var reminderMinutes = Reminder.defaultMinutes
    @State private var confirmRebuild = false
    /// 正在问通知权限：开关先显示成打开的，等系统弹窗的结果；这时不能再点。
    @State private var requestingNotifications = false
    @State private var notificationsDenied = false
    /// 主题色的一版票、界面语言的选项、提醒时间的滚轮：只在这一页记住，下次打开设置是收起的。
    @State private var paletteOpen = false
    @State private var languagesOpen = false
    @State private var timeOpen = false
    /// 诊断日志有几条。读系统的日志要一两秒：先写上次数到的，数完原地换；没数过、读不出来是 nil。
    @State private var logCount = SettingsView.lastLogCount
    /// 上次数到的。日志只有本次运行的，所以只记在内存里：存下来的话，下次启动会先显示上次运行的条数。
    static var lastLogCount: Int?

    var body: some View {
        NavigationStack {
            SettingsPage {
                SamplePostcardHeader()
                stampsWindow
                postWindow
                boxWindow
                enquiriesWindow
                VersionPostmark()
            }
            .paperBar()
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PaperToolbarItem(placement: .confirmationAction, primary: true) {
                    Button("完成", glyph: "checkmark", color: .white) { dismiss() }
                }
            }
            .noteDialog("重建索引？", isPresented: $confirmRebuild, actions: [
                .stay("取消"),
                .primary(store.isLimited ? "重新读取允许访问的照片" : "重新读取整个照片库") {
                    store.rebuildIndex()
                    router.warn()
                    dismiss()
                },
            ])
            .noteDialog("通知未允许", isPresented: $notificationsDenied, actions: [
                .stay("取消"),
                .primary("打开设置") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                },
            ])
            // 在系统设置里关了通知：开关跟着关掉，不显示成还在提醒。回到前台再查一次。
            .task { await checkNotifications() }
            .task {
                guard let count = try? await Log.count() else { return }
                Self.lastLogCount = count
                logCount = count
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                Task { await checkNotifications() }
            }
        }
        .tint(.brand(hex: theme.rawValue))
        // 设置表单在按语言重建的那层外面：主题色自己传给子页（印章页的选中点、说明格式页的示例标签）。
        .environment(\.brand, .brand(hex: theme.rawValue))
        // 设置表单是从 App 层弹出的，不在根视图的环境里：印面自己注入，印章页一改这里的印也跟着换。
        .sealFaceFromSettings()
    }

    private func checkNotifications() async {
        if reminderOn, await ReminderScheduler.shared.isDenied() { reminderOn = false }
    }

    // MARK: 1 邮票：深浅色、主题色、印章

    private var stampsWindow: some View {
        SettingsCard(window: 1, title: Text("邮票")) {
            SettingsRow(title: Text("外观")) { AppearanceSegments(selection: $appearance) }
            ExpandingRow(title: Text("主题色"), spoken: theme.name, isOpen: $paletteOpen) {
                HStack(spacing: 10) {
                    BrandStamp(color: theme, size: CGSize(width: 20, height: 24))
                    Text(theme.name)
                }
            }
            if paletteOpen {
                ExpandedCell { BrandSheet(selection: $theme) }.joinsPreviousRow()
            }
            sealRow
        }
    }

    /// 印章：填写格里写着是哪一枚，点进去换印面。印本身盖在顶上样张的邮票里，这里不再盖一枚（一屏最多一枚）。
    private var sealRow: some View {
        NavigationLink {
            SealSettingsView().paperBackButton()
        } label: {
            SettingsRow(title: Text("印章"), value: Text(verbatim: SealSettings.written(sealFace)), symbol: "glyph.chevron.right")
        }
        .buttonStyle(.formRow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("印章"))
        .accessibilityValue(Text(SealSettings.spoken(sealFace)))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("settings-seal")
    }

    private var sealFace: SealFace { SealSettings.face(from: sealData) }

    // MARK: 2 收寄：提醒、语言、Apple Intelligence

    private var postWindow: some View {
        SettingsCard(window: 2, title: Text("收寄")) {
            SunSwitchRow(title: Text("晚间提醒"), isOn: reminderBinding)
                .disabled(requestingNotifications)
            if reminderOn {
                ExpandingRow(title: Text("提醒时间"), spoken: TimeWheels.text(reminderMinutes), isOpen: $timeOpen) {
                    PickupPlate(time: TimeWheels.text(reminderMinutes))
                }
                .accessibilityIdentifier("reminder-time")
                if timeOpen {
                    ExpandedCell { TimeWheels(minutes: reminderTime) }.joinsPreviousRow()
                }
            }
            ExpandingRow(title: Text("界面语言"), spoken: language.displayName, isOpen: $languagesOpen) {
                Text(verbatim: language.displayName)
            }
            if languagesOpen {
                ExpandedCell { OptionList(options: AppLanguage.allCases, selection: languageBinding, title: \.displayName) }.joinsPreviousRow()
            }
            // 机型支持 Apple Intelligence 才有这一行：搜索、建议标签、本周回顾的总开关。
            if intelligence.isEligible {
                @Bindable var intelligence = intelligence
                SunSwitchRow(title: Text(verbatim: "Apple Intelligence"), isOn: $intelligence.enabled)
            }
        }
    }

    // MARK: 3 信箱：访问范围、隐藏的说明、说明格式、导出

    private var boxWindow: some View {
        let hiddenCount = store.hiddenCaptionCounts().values.reduce(0, +)
        // 导出的只是现在列出来的日记：有限访问、隐藏了说明、索引还没读完时，说清楚不是整个照片库的备份。
        let partial = store.isLimited || hiddenCount > 0 || !store.hasLoaded
        return SettingsCard(window: 3, title: Text("信箱"), footer: partial ? Text("仅导出当前列出的日记，不含照片。") : nil) {
            accessRow
            if store.isLimited {
                Button {
                    LimitedLibrary.present(store: store)
                } label: {
                    SettingsRow(title: Text("选择更多照片"), symbol: "glyph.plus")
                }
                .buttonStyle(.formRow)
            }
            NavigationLink {
                HiddenCaptionsView().paperBackButton()
            } label: {
                SettingsRow(title: Text("隐藏的说明"), value: hiddenCount > 0 ? Text("\(hiddenCount) 张").font(.formNumber) : nil, symbol: "glyph.chevron.right")
            }
            .buttonStyle(.formRow)
            NavigationLink {
                CaptionFormatView().paperBackButton()
            } label: {
                SpanningRow(title: Text("说明格式"), symbol: "glyph.chevron.right") { FormatSpecimen() }
            }
            .buttonStyle(.formRow)
            let export = MarkdownExport(store: store, filename: String(localized: "照片日记", bundle: .app, locale: .app) + ".md")
            ShareLink(item: export, preview: SharePreview(export.filename, image: Image.bridged("doc"))) {
                SettingsRow(title: Text("导出全部日记"), value: Text(verbatim: "Markdown"), symbol: "glyph.share")
            }
            .buttonStyle(.formRow)
        }
    }

    /// 照片访问：显示当前范围；能打开系统设置时整行就是去设置的按钮。
    @ViewBuilder private var accessRow: some View {
        if let url = URL.photoAccessSettings {
            Button {
                openURL(url)
            } label: {
                SettingsRow(title: Text("照片访问"), value: Text(accessText), symbol: "glyph.arrow.out")
            }
            .buttonStyle(.formRow)
        } else {
            SettingsRow(title: Text("照片访问"), value: Text(accessText))
                .accessibilityElement(children: .combine)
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

    // MARK: 4 问询：诊断日志，和出了状况才有的两行

    private var enquiriesWindow: some View {
        SettingsCard(window: 4, title: Text("问询"), footer: Text("联系开发者时附上诊断日志，里面没有日记正文。")) {
            ShareLink(item: DiagnosticLog(), preview: SharePreview(DiagnosticLog.filename, image: Image.bridged("doc"))) {
                SettingsRow(title: Text("导出诊断日志"), value: logCount.map { Text("\($0) 条").font(.formNumber) }, symbol: "glyph.share")
            }
            .buttonStyle(.formRow)
            if store.indexDoubtful || LaunchOptions.current.showsRebuildIndex {
                Button {
                    confirmRebuild = true
                } label: {
                    SettingsRow(title: Text("重建索引"), symbol: "glyph.refresh", working: isReading)
                }
                .buttonStyle(.formRow)
            }
            if WatchHintRow.shows(for: WatchBridge.shared.status) { WatchHintRow() }
        }
    }

    /// 正在整库读取（重建索引，或第一次读取）。
    private var isReading: Bool {
        if case .scanning = store.syncState { true } else { false }
    }

    // MARK: 晚间提醒

    /// 打开时先问通知权限；没允许就弹回关闭。
    private var reminderBinding: Binding<Bool> {
        Binding {
            reminderOn || requestingNotifications
        } set: { on in
            guard on else {
                withAnimation(reduceMotion ? nil : .snappy) { reminderOn = false }
                Task { await ReminderScheduler.shared.reschedule(store: store) }
                return
            }
            guard !requestingNotifications else { return }
            requestingNotifications = true
            Task {
                let granted = await ReminderScheduler.shared.requestAuthorization()
                withAnimation(reduceMotion ? nil : .snappy) { reminderOn = granted }
                requestingNotifications = false
                notificationsDenied = !granted
                await ReminderScheduler.shared.reschedule(store: store)
            }
        }
    }

    private var reminderTime: Binding<Int> {
        Binding {
            reminderMinutes
        } set: { minutes in
            reminderMinutes = minutes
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

/// 配了手表却没装手表上的 App 时才有的一行，点了去 Watch App 里装。同步是自动的，别的状态什么都不显示。
struct WatchHintRow: View {
    @Environment(\.openURL) private var openURL

    static func shows(for status: WatchBridge.Status) -> Bool { status == .appNotInstalled }

    var body: some View {
        Button {
            openURL(Self.watchApp)
        } label: {
            SettingsRow(title: Text(verbatim: "Apple Watch"), symbol: "glyph.arrow.out") {
                Text("在 iPhone 的 Watch App 里安装“照片日记”，就能在手表上回看日记、口述感想。")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(.formRow)
        .accessibilityIdentifier("watch-hint")
    }

    static let watchApp = URL(string: "itms-watchs://")!
}

/// 说明格式的示例：设置顶上的明信片样张和说明格式页用同一段，三种语言各一份。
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

    /// 第一段写的话，和原文里认得出格式的那一小截：标签和第一段的日期行，照存进照片的样子写。
    var opening: String { display.displaySegments.first?.text ?? "" }
    var specimen: String {
        let signed = caption.split(separator: "\n").first { $0.hasPrefix("— ") }.map(String.init)
        return [tagLine, signed ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// “说明格式”那一行填着的一行原文，和说明格式页下面的单据同一种字。放不下时省掉写的话，标签和日期行留全：
/// 格式就在这两样上，用墨色，话淡一点。只给眼睛看，旁白只读行名。
struct FormatSpecimen: View {
    var body: some View {
        let sample = CaptionSample.current
        HStack(spacing: 6) {
            Text(verbatim: sample.opening)
                .foregroundStyle(Color.meta)
                .truncationMode(.tail)
            Text(verbatim: sample.specimen)
                .foregroundStyle(Color.ink)
                .truncationMode(.middle)
                .layoutPriority(1)
        }
        .font(.system(.footnote, design: .monospaced))
        .lineLimit(1)
        .accessibilityHidden(true)
    }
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

