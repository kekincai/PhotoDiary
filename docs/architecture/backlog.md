# 降熵任务池和进度

分支 `tidy/entropy`，从 `4bfabbc` 起。状态：✅ 做完并验证过 · ⏳ 待做 · ❓ 要用户定 · ✋ 不做。

“核对过”指我自己在代码里看过；标“审计所报”的是只读审计说的、还没逐条核对，动手前要先核对。

## 做完的

| 批 | 内容 | 验证 |
|---|---|---|
| 1 | 删零引用的声明、死分支、过期文案（清单见 decisions 的 D3） | 见文末“验证记录” |
| 2 | 藏青定值、深色纸、三色图标着色、定色函数各收成一处；`TagInks` 从 `PaperInks` 取共有的颜色 | 同上 |
| — | 约定检查 `Tools/lint.sh`，接在 `Tools/test.sh` 开头 | 在旧写法上确认每条都会报 |
| — | 单元测试跟上改版（decisions 的 D4） | 555 个用例全过 |
| 3 | 那年今日、加几天、一天的起止、一周七天收到 `DayStamp`；标签名清洗、宽松比较各一处（D5） | 同上，加截图比对 |
| 4 | `.errorNote`、`PiecePressStyle`、`DiaryStore.writeMode(for:)`；日志不带搜索词和标签名（D7） | 同上 |

## 待做（按价值高、风险低排）

### 领域规则

- ⏳ 排序和按月分组在 `SearchView` 里有第二份，只按时刻排，月份可能被拆断 → 共用 `DiaryStore` 的比较器和分组。审计所报。
- ⏳ “最近的照片”查询三份（`AssetImages.recentAssets`、`QuickMenu.fetchRecent`、`AddFromPhotosView.fetchPhotos`）。审计所报。

### 纸系组件

- ⏳ “一排等距圆孔”的公式四份（`StampEdge` 两处、`TicketShape`、`TabbedStamp`）。审计所报。
- ⏳ `TagDrawing` 和 `TicketDrawing` 的画法同构，`TagPaper` 和 `TicketPaper` 函数体相同，通用的 `Mark` 住在荷札里。审计所报。
- ⏳ 主动作纸钮的白色图标要调用方自己传（三处）→ `PaperDisc` 写进环境。审计所报。
- ⏳ 便笺和荷札手传 `brand / dark / high / scale` → 收一个 `Paper.Stock`。审计所报。
- ⏳ 共用的基础件住在页面目录里（`SearchCards.swift` 的 `cardShadow`、`CardPressStyle`；`PlaceStamp.paper`；`SharePaper` 被 App 层反过来引用）→ 搬到 `Design/Components`。纯移动，要跑 `xcodegen generate`。审计所报。

### App 层

- ⏳ 启动参数散在 10 个文件（`-uiTesting`、`-holdSplash`、`-fakeIntelligence` 等 11 个）→ `enum LaunchOptions`。参数名是和界面测试的约定，不能改。审计所报。
- ⏳ 相机可用性四处各判各的，测试改 `router.hasCamera` 管不到其中三处。审计所报。
- ⏳ 按语言取 `.lproj` 和拼 locale 写了三遍（`Language.swift`、`HomeScreenShortcuts.swift`、`PhotoDiaryWidgetsBundle.swift`）。审计所报。
- ⏳ `PhotoDiaryApp.body` 里的副作用扇出（`WidgetBridge.scheduleUpdate` 六处、`WatchBridge.scheduleSync` 四处）→ 按触发原因收成两三个函数。审计所报。
- ⏳ 字面量的键：`"mapHome"`、`"journalMode"`；主题色和外观的默认值各写了三处。审计所报。

### DiaryStore（1015 行）

- ⏳ 搜索、Markdown 导出是纯函数，可以移出去。审计所报。
- ⏳ 地名和邮编（约 200 行、10 个状态变量）→ 一个 `PlaceResolver`。中等规模。审计所报。
- ⏳ `entries` 字典没有外部调用方，可以改成 `private`。审计所报。

### 依赖方向

- ⏳ `Library/DayPhotos.swift` 调 `App/EveningReminder.swift` 的 `Reminder.photos`。
- ⏳ `Intelligence.swift` 读 `PhotoDiaryApp` 的静态量（随 `LaunchOptions` 一起解决）。
- ⏳ `Log` 定义在 `PhotoDiary/App`，`Shared` 和 Watch 用不了，Watch 另建了一个 Logger，subsystem 和 bundle id 对不上。

## 要用户定

- ❓ **搜索按日期筛是按时刻还是按照片日期**：现在按系统时区的时刻筛，而照片日期按拍摄地算；在东京凌晨拍的照片按“那一天”筛可能漏掉。改了以后跨时区照片的结果会变。
- ❓ **手记建议整组留不留**：`JOURNALING_SUGGESTIONS` 没打开，`SuggestionsSection` 的 body 是空的，连带 `SuggestionSlip`、`glyph.suggestion`、两条文案、`AssetImages.asset(takenAt:)`。等付费账号再开，还是整组删。
- ❓ **只被测试引用的五个成员**：`WatchBridge.resetForTesting`、`WidgetBridge.updateNow`、`ReminderPicture.window`、`MediaMonth.visible`、`HomeScreenShortcut.init?(link:)`。删要连测试一起删。
- ❓ **晚间提醒不走 `Router.open`**：编辑器里有没保存的字时，别的链接会等编辑器关掉再打开，提醒被直接丢掉。统一要改界面流程。
- ❓ **邮戳的墨三份，不透明度不同**（`Postcard` 0.72/0.9/0.68，`MemoryCard` 0.78/0.94/0.62，`PlaceStamp` 第三种）：是有意的还是漂移。
- ❓ **地图的空状态是自画的**，没用 `EmptyStamp`（`JournalMap.swift`）：换了会改画面。
- ❓ **历史文档**：`docs/audit-2026-11-10.md`、`cache-and-testing-plan.md`、`ui-redesign-todo.md`（文首自述已作废）、两份 study 样张、`docs/design/` 下零引用的 7 个文件（548K）。删不删。
- ❓ **README**：工程结构缺 `PhotoDiaryWatchTests/`、`docs/`、`Tools/Glyphs`、`Tools/MapData`；“每次打开都一样”和开场片矛盾；四张截图是 10 月的。
- ❓ **三个目标各带全套 55 个图标**，Watch 只用 13 个、小组件只用 4 个：要改就改 `Tools/Glyphs/generate.sh`。
- ❓ **`ShortcutSeal` 图片集没人用**，但 `Tools/AppIcon/make-icon.swift` 还在生成它。

## 小问题（核对过，没改）

- 列表里横的明信片：注释说高矮都一样，写满三行的实际高 0.88 点（`ReplyCardLayout.wide`，`top + pitch × 4 + 11` 比 `照片高 + 20` 多出一点）。看不出来，要改就是把行距或下限调一点。

## 两处没复现的 bug 嫌疑（审计所报）

- `WatchBridge.buildSnapshot` 的“今天”取 `DayStamp.today`，那年今日和本周却取 Store 里按上次回前台那天算的派生数据：App 过零点后被表在后台唤醒，快照会是新日期配昨天的数据。
- 换界面语言时只清了内存里的地名缓存，索引库里旧语言的行还在；重查到一半被结束，下次启动会拿旧语言的地名补回去。

## 不做

- ✋ 合并 `WatchEntry` 和 `WidgetMemory`：一个传原文、受大小上限约束，一个传成品，语义不同。
- ✋ 合并下拉写日记（阈值 80）和搜索的下拉清除（阈值 96）：语义不同。
- ✋ 合并 `LaunchSplash` 和 `OpeningFilm` 的同名成员：后者要等片子。
- ✋ 建一张中央的 UserDefaults 键表：键已经各自挨着用它的类型，只补字面量。
- ✋ `title.isEmpty ? preview : title` 收成 `headline`：五处分属三种类型，收了不比现在好（D5）。
- ✋ 合并 `WholeHeight`（`TicketPiece`）和 `WholePoints.Rounded`（`PaperMenu`）：核对过，并不同义——一个只取整高度并垫到最小高度，一个宽高都取整、提案方式也不同。

## 验证记录

| 提交 | 编译 | 截图比对（基线和新构建，浅色深色各 9 屏） | 测试 |
|---|---|---|---|
| `66169f8` 颜色、`f90b2e1` 删死代码、`69ee000` lint | 三个目标通过 | 18 张里 14 张逐像素相同；首页两张差 2 和 8 个像素（噪声）；写作页不比（D6） | 当时没跑；后来全量单元测试通过 |
| `6b38e6d` 测试跟上改版 | 测试目标通过 | 不涉及 | 555 个用例全过；同一套在 `4bfabbc` 上跑过作对照 |
| `b4873dd` 日期和标签的口径 | 通过 | 14 张相同；首页两张差 79 和 16 个像素，落在已知的噪声区 | 同上 |
| `3531e0a` 便笺、按压样式、写作模式、日志 | 通过 | 没拍（前后代码逐行等价，不改静态画面） | 同上 |
