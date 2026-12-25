# 架构地图

2026-12-26 按 `4bfabbc` 摸的底。这里只写“什么归谁管”，画法和界面约束在 `CLAUDE.md`，决策的来由在 [decisions.md](decisions.md)，还没做的在 [backlog.md](backlog.md)。

## 目标和目录

| 目录 | 编进哪些目标 | 管什么 |
|---|---|---|
| `SealKit/` | 静态库（iOS、watchOS），图标脚本也用 | 印和图标那幅画，只用 CoreGraphics |
| `Shared/Model` | App、Watch、小组件 | 说明格式、日子、条目、日期文字、界面语言 |
| `Shared/Design` | App、Watch、小组件 | 语义色、齿孔边、邮票、印、等待 |
| `Shared/Sync` | App、Watch、小组件 | iPhone ↔ Watch 的快照和消息 |
| `WidgetShared/` | App、小组件 | 小组件快照、`photodiary://` 链接、小组件上的票 |
| `PhotoDiary/App` | App | 入口、路由、日志、提醒、快捷指令、Watch 和小组件的桥 |
| `PhotoDiary/Library` | App | 照片库读写、索引库、取图、地名 |
| `PhotoDiary/Intelligence` | App | 一句话搜索、标签建议、本周回顾 |
| `PhotoDiary/Design` | App | 主题、纸系组件、地图 |
| `PhotoDiary/Views` | App | 按页面分组 |
| `PhotoDiaryWatch/`、`PhotoDiaryWidgets/` | 各自的目标 | 表和小组件的界面 |

依赖方向：`SealKit` ← `Shared` ← `WidgetShared` ← `App / Library / Intelligence` ← `Design` ← `Views`。`Shared` 不认识 App 里的类型。已知的逆向依赖记在 backlog 的“依赖方向”一节。

## 数据流

```
PHPhotoLibrary（照片说明是唯一正本）
  └ LibraryScanner（全量 / 增量 / 写入）
      └ PhotoLibraryClient（可换成假照片库）
          └ DiaryStore（@Observable：entries → rebuildDerived → diaries / months / onThisDay / week…）
              ├ IndexDatabase（可重建的索引，只写脏行）
              ├ PlaceResolver（地名、时区、邮编：缓存、排队补查、换语言重查、等写库的变化；条目经 PlaceHost 写回 DiaryStore）
              │   └ PlaceNaming（PlaceNamer 真去查，可换成假的）
              ├ 界面：@Environment(DiaryStore.self)；取图走 AssetImages.shared
              ├ WatchBridge → WatchSnapshot → WatchStore（表上用同一套 CaptionFormat 重新解析）
              └ WidgetBridge → WidgetSnapshot → App Group 里的 json 和 jpg → 小组件
```

## 每个概念的唯一出处

| 概念 | 出处 |
|---|---|
| 说明的解析和改写（日期行、标签、相机说明）；用户输入的标签名怎么清洗（`tagName(typed:)`） | `Shared/Model/CaptionFormat.swift` |
| 一个日历日、“那年今日”的口径（`isOnThisDay(of:)`）、加几天、一天的起止、一周七天 | `Shared/Model/DayStamp.swift` |
| 不分大小写、全半角、重音的比较 | `String.matchesLoosely` / `containsLoosely`（`Intelligence/SearchIntent.swift`） |
| 从照片进编辑器是新写还是追加 | `DiaryStore.writeMode(for:)` |
| 日期怎么写成字 | `Shared/Model/DiaryDates.swift` |
| 语义色（纸、墨、藏青定值、水色、红日、深色纸） | `Shared/Design/StampColors.swift` |
| 三色图标的着色 | `View.glyphTones()`（同上） |
| 一张纸上的颜色、某种深浅下的定色 | `PaperInks`、`ResolvedColors`（`Design/Components/Paper.swift`）；荷札的 `TagInks` 从 `PaperInks` 取共有的六种 |
| 撕线、缺口、印框，按住一张票时的下沉（`PiecePressStyle`） | `Design/Components/TicketPiece.swift` |
| “没有完成”的出错便笺 | `View.errorNote(_:)`（`Design/Components/NoteDialog.swift`） |
| 齿孔边；一排孔怎么匀开（`Perforation.centres`，票边、票间、附票、票根的孔都按它算） | `Shared/Design/StampEdge.swift` |
| 外面进来的入口 | `DeepLink` → `DeepLinkInbox` → `Router.open`；能进日志的只有 `DeepLink.kind` |
| 持久化的键 | 各自的类型旁边一个常量（`storageKey` 之类），`@AppStorage` / `@SceneStorage` 里不写字面量 |
| 启动参数（界面测试和截图脚本用） | `LaunchOptions`（`PhotoDiary/App/LaunchOptions.swift`） |
| 列表的顺序（新的在前，按月分组靠它） | `DiaryEntry.newestFirst` |
| 设备有没有相机 | `Router.hasCamera`（问系统只在 `HomeScreenShortcuts.deviceHasCamera`） |
| 最近的照片（不读说明） | `AssetImages.recentAssets(limit:editableOnly:)` |
| 按语言找文字包、界面的 locale | `Bundle.language(_:)`、`Locale.interface(_:)`（`Shared/Model/AppLocalization.swift`） |
| 某一天拍的照片（不读说明）、照片还在不在 | `DayPhotos.photos(on:)`、`DayPhotos.exists(_:)`（`Library/DayPhotos.swift`） |
| 卡片的投影、按下、跟着字号放大多少、按名字的小歪斜 | `Design/Components/CardPieces.swift` |
| 票面的纸（浅色白、深色用纸件那张纸） | `PaperInks.ticket(dark:)` |
| 日志 | `PhotoDiary/App/Log.swift` |

## 状态归谁

- `DiaryStore`、`Router`、`Intelligence`：`PhotoDiaryApp` 的 `@State`，经环境下发。
- 设置项（主题色、外观、语言、印面、提醒）：`UserDefaults`，界面用 `@AppStorage` 读写，后台代码直接读。
- 一次性信号（滚回顶部、地图居中、落印、追加后落到详情）：都在 `Router`，发起方写、接收方清。
- 单例：`AssetImages`、`WatchBridge`、`WidgetBridge`、`ReminderScheduler`、`ShareProgress`、`DeepLinkInbox`、`PaperMenus`。

## 怎么验证一次重构

1. 约定检查：`Tools/lint.sh`（几秒；文字表那一段是 `Tools/lint-strings.py`）。每确立一条“唯一出处”，就在这里加一条检查，并在旧写法上确认它会报。
2. 三个目标全量编译：`xcodebuild -scheme PhotoDiary -destination 'generic/platform=iOS Simulator' build`。
3. 单元测试：`Tools/test.sh unit`，约 5 分钟，每批都跑。改了哪条规则，就在 `PhotoDiaryTests` 里把它钉住。
4. 会动画面的改动：改动前后的 App 各装到同一台模拟器，经 `photodiary://` 链接逐屏打开，浅色深色各拍一遍，逐像素比（写作页不比，见 decisions 的 D6）。
5. 界面测试和全量 `Tools/test.sh`：一个多小时，收尾时跑一次。
