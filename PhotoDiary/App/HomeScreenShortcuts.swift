import UIKit
import OSLog

// MARK: 桌面长按图标的快捷操作
//
// 四项都是已有入口的近路（见 docs/seal-design.md“三、桌面长按图标”）：写日记、拍照、那年今日、搜索。
// 动态设置，不写进 Info.plist：Info.plist 里的文字跟系统语言走，App 内切了语言对不上。
// 启动后读好数据、退到后台、切换界面语言后各重设一次。点了以后转成 DeepLink 放进 DeepLinkInbox，和小组件走同一条路。

enum HomeScreenShortcut: String, CaseIterable {
    case write, camera, onThisDay, search

    /// UIApplicationShortcutItem.type。
    var type: String { "photodiary.shortcut.\(rawValue)" }

    init?(type: String) {
        guard let match = Self.allCases.first(where: { $0.type == type }) else { return nil }
        self = match
    }

    var link: DeepLink {
        switch self {
        case .write: .writeLatest
        case .camera: .camera
        case .onThisDay: .onThisDay
        case .search: .search("")
        }
    }

    init?(link: DeepLink) {
        switch link {
        case .writeLatest: self = .write
        case .camera: self = .camera
        case .onThisDay: self = .onThisDay
        case .search(""): self = .search
        default: return nil
        }
    }

    /// 标题的 key（都在 Localizable.xcstrings 里）。
    private var titleKey: String.LocalizationValue {
        switch self {
        case .write: "写日记"
        case .camera: "拍照"
        case .onThisDay: "那年今日"
        case .search: "搜索"
        }
    }

    func title(in language: AppLanguage) -> String { Self.text(titleKey, in: language) }

    /// 副标题：“写日记”写的是哪张照片，“那年今日”是几年前（往年不止一篇时说最近的那年）。只说这些，不露日记内容。
    func subtitle(yearsAgo: Int?, in language: AppLanguage) -> String? {
        switch self {
        case .write: Self.text("最新一张照片", in: language)
        case .onThisDay: yearsAgo.map { Self.text("\($0) 年前", in: language) }
        case .camera, .search: nil
        }
    }

    private static func text(_ key: String.LocalizationValue, in language: AppLanguage) -> String {
        let resolved = language.resolved
        let bundle = Bundle.main.path(forResource: resolved.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        return String(localized: key, bundle: bundle, locale: resolved.locale)
    }

    /// 自己画的那套图标的单色模板图，由 Tools/Glyphs/generate.sh 导出（快捷操作不收自定义符号）。名字写错的话系统画一块空白。
    var imageName: String {
        switch self {
        case .write: "shortcut.write"
        case .camera: "shortcut.camera"
        case .onThisDay: "shortcut.onthisday"
        case .search: "shortcut.search"
        }
    }

    var icon: UIApplicationShortcutIcon { UIApplicationShortcutIcon(templateImageName: imageName) }
}

@MainActor
enum HomeScreenShortcuts {
    struct Item: Equatable {
        let shortcut: HomeScreenShortcut
        let title: String
        let subtitle: String?
    }

    /// 列哪几项、什么顺序。没有相机不列“拍照”，往年的今天没有日记（`yearsAgo` 是 nil）不列“那年今日”。
    static func items(hasCamera: Bool, yearsAgo: Int?, language: AppLanguage) -> [Item] {
        HomeScreenShortcut.allCases
            .filter { shortcut in
                switch shortcut {
                case .camera: hasCamera
                case .onThisDay: yearsAgo != nil
                case .write, .search: true
                }
            }
            .map { Item(shortcut: $0, title: $0.title(in: language), subtitle: $0.subtitle(yearsAgo: yearsAgo, in: language)) }
    }

    static var deviceHasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    /// 按现在的状态重设桌面快捷操作。`yearsAgo`：那年今日最近的一篇是几年前，没有是 nil。
    static func update(yearsAgo: Int?) {
        let items = items(hasCamera: deviceHasCamera, yearsAgo: yearsAgo, language: AppLanguage.current)
        let shortcutItems = items.map {
            UIApplicationShortcutItem(type: $0.shortcut.type, localizedTitle: $0.title, localizedSubtitle: $0.subtitle,
                                      icon: $0.shortcut.icon, userInfo: nil)
        }
        guard UIApplication.shared.shortcutItems != shortcutItems else { return }
        UIApplication.shared.shortcutItems = shortcutItems
    }

    /// 点了一项（冷启动或从后台回来）：交给 DeepLinkInbox，App 能读照片库时由 Router 打开。
    @discardableResult
    static func perform(_ item: UIApplicationShortcutItem) -> Bool {
        guard let shortcut = HomeScreenShortcut(type: item.type) else { return false }
        Log.app.info("桌面快捷操作 \(shortcut.rawValue, privacy: .public)")
        DeepLinkInbox.shared.open(shortcut.link)
        return true
    }
}

// MARK: App 和场景的代理（SwiftUI 生命周期里接快捷操作）

/// 只为了给场景指定 SceneDelegate。UIKit 在主线程调这两个代理，默认的主线程隔离就是对的。
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: connectingSceneSession.configuration.name,
                                                 sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// SwiftUI 的窗口、onOpenURL 照旧由 SwiftUI 管；这里只接桌面快捷操作。
/// 不实现 scene(_:openURLContexts:)：实现了会把链接从 SwiftUI 的 onOpenURL 那里截走。
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    /// 冷启动：快捷操作在连接选项里，不会再走 performActionFor。
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem ?? Self.testingShortcutItem {
            HomeScreenShortcuts.perform(item)
        }
    }

    /// 已在后台：系统把 App 拉回前台时调这里。
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(HomeScreenShortcuts.perform(shortcutItem))
    }

    /// 界面测试用 -homeScreenShortcut search 启动，当作从桌面长按图标点了这一项（SpringBoard 上找不到图标时的退路）。
    private static var testingShortcutItem: UIApplicationShortcutItem? {
        guard PhotoDiaryApp.isUITesting,
              let name = UserDefaults.standard.string(forKey: "homeScreenShortcut"),
              let shortcut = HomeScreenShortcut(rawValue: name) else { return nil }
        return UIApplicationShortcutItem(type: shortcut.type, localizedTitle: shortcut.rawValue)
    }
}
