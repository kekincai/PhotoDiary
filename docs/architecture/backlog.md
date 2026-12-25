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
| 修 | 过零点后手表快照日期和那年今日不同天；换语言后没查到的地名变回旧语言（D11） | 见文末 |
| 5 | 启动参数收到 `LaunchOptions`（D8）；列表的顺序 `DiaryEntry.newestFirst`，顺带修了搜索结果按月分组可能断开（D9）；一排孔的匀法、相机、语言文字包、最近的照片、两个字面量键、`entries` 私有（D10） | 见文末 |
| 6 | 某一天的照片查询搬回照片库层（`DayPhotos.photos(on:)`），照片库层不再认识提醒（D12）；各页共用的卡片件搬到 `Design/Components/CardPieces.swift`，票纸的颜色收到 `PaperInks.ticket(dark:)` | 见文末 |
| 测 | 界面测试跟上改版：设置和标签页的入口、地图的图名票和点票、搜索的定期券；新补标签改名出错两条（D13） | 见文末 |
| 守 | 文字表的约定检查 `Tools/lint-strings.py`：代码里的字都进了表、表里的都有人用、英文日文都翻了；图标名都画过、三份图标资源一致、开发语言是 zh-Hans（D14） | 每条都故意改坏过一次，确认会报；现状通过 |

## 待做

没有了。任务池里价值高、能安全做的都做完；别的要么要用户定，要么核对后不值得做（各在下面两节）。

## 要用户定

- ❓ **`DiaryStore`（约 1030 行）里的地名和邮编要不要分成一个 `PlaceResolver`**：约 200 行、10 个状态变量。核对过：它直接读写 `entries`、`diaries`，和写库（`dirtyPlaces`、换语言时清库的标记）、“代”的计数缠在一起，分出去要在两个类型之间来回传回调，是一次有风险的结构改动，换来的只是文件变短。倾向不做；要做就单独一轮，先把这一段的测试补密。
- ❓ **搜索按日期筛是按时刻还是按照片日期**：现在按系统时区的时刻筛，而照片日期按拍摄地算；在东京凌晨拍的照片按“那一天”筛可能漏掉。改了以后跨时区照片的结果会变。
- ❓ **手记建议整组留不留**：`JOURNALING_SUGGESTIONS` 没打开，`SuggestionsSection` 的 body 是空的，连带 `SuggestionSlip`、`glyph.suggestion`、两条文案、`AssetImages.asset(takenAt:)`。等付费账号再开，还是整组删。
- ❓ **只被测试引用的五个成员**：`WatchBridge.resetForTesting`、`WidgetBridge.updateNow`、`ReminderPicture.window`、`MediaMonth.visible`、`HomeScreenShortcut.init?(link:)`。删要连测试一起删。
- ❓ **晚间提醒不走 `Router.open`**：编辑器里有没保存的字时，别的链接会等编辑器关掉再打开，提醒被直接丢掉。统一要改界面流程。
- ❓ **邮戳的墨三份，不透明度不同**（`Postcard` 0.72/0.9/0.68，`MemoryCard` 0.78/0.94/0.62，`PlaceStamp` 第三种）：是有意的还是漂移。
- ❓ **地图的空状态是自画的**，没用 `EmptyStamp`（`JournalMap.swift`）：换了会改画面。
- ❓ **历史文档**：`docs/audit-2026-11-10.md`、`cache-and-testing-plan.md`、`ui-redesign-todo.md`（文首自述已作废）、两份 study 样张、`docs/design/` 下零引用的 7 个文件（548K）。删不删。
- ❓ **README**：工程结构缺 `PhotoDiaryWatchTests/`、`docs/`、`Tools/Glyphs`、`Tools/MapData`；“每次打开都一样”和开场片矛盾；四张截图是 10 月的。
- ❓ **三个目标各带全套 55 个图标**，Watch 只用 13 个、小组件只用 4 个：要改就改 `Tools/Glyphs/generate.sh`。改了的话 `Tools/lint.sh` 里“三份图标资源逐字节相同”那条要跟着改成“各自是 App 那份的子集”。
- ❓ **`ShortcutSeal` 图片集没人用**，但 `Tools/AppIcon/make-icon.swift` 还在生成它。

## 小问题（核对过，没改）

- 列表里横的明信片：注释说高矮都一样，写满三行的实际高 0.88 点（`ReplyCardLayout.wide`，`top + pitch × 4 + 11` 比 `照片高 + 20` 多出一点）。看不出来，要改就是把行距或下限调一点。

## 不做

- ✋ `DiaryStore` 的搜索和 Markdown 导出移出去：加起来 35 行，都是对 `diaries` 的查询，移了只是多一个文件。
- ✋ `TagPaper` 和 `TicketPaper` 并成一个：两个都是 8 行的壳，各包一种分层画法（裁剪、镂空、压在孔上的），画法的形状和颜色类型不同；并起来要多一个协议，不比现在简单。
- ✋ 主动作纸钮的白色图标写进环境：核对属实，三处工具栏按钮各写了 `color: .white`（`RootView`、`SettingsView`、`EditorView`）。但工具栏的图是 UIKit 画的，颜色要先烤进图里，`Button(_:glyph:color:)` 是个初始化器、读不到环境；要改得把它包成一个视图。三处各写一个参数比这便宜。
- ✋ `PhotoDiaryApp.body` 的副作用收成几个函数：现在是“一个触发原因一个 `onChange`，旁边注释写明为什么”，每个原因要做的事不一样，收起来反而要跳着读。
- ✋ `SharePaper` 搬出 `Views/Detail`：引用它的 `ReminderPicture` 在 App 层，App 层本来就在最上面、可以认识页面，方向没有反。
- ✋ 把 `Log` 挪到 `Shared`：Watch 只有一处日志，自己建一个 `Logger` 比让三个目标都带上导出日志那一套省事。subsystem 写的是 `…photodiary.watch`、bundle id 是 `…watchkitapp`，只影响在控制台里按哪个词过滤，不改。
- ✋ 主题色和外观的默认值在三个 `@AppStorage` 声明里各写一遍：价值低，留着。

- ✋ 合并 `WatchEntry` 和 `WidgetMemory`：一个传原文、受大小上限约束，一个传成品，语义不同。
- ✋ 合并下拉写日记（阈值 80）和搜索的下拉清除（阈值 96）：语义不同。
- ✋ 合并 `LaunchSplash` 和 `OpeningFilm` 的同名成员：后者要等片子。
- ✋ 建一张中央的 UserDefaults 键表：键已经各自挨着用它的类型，只补字面量。
- ✋ 通用的 `TagDrawing.Mark` 改名搬到 `Paper.swift`：35 处引用、16 个文件，各处已经有自己的 `typealias Mark`，改了只是换个名字。
- ✋ “从照片添加”自己那份查照片库（`AddFromPhotosView.fetchPhotos`）并进 `AssetImages.recentAssets`：它要长宽比、能限定某一天，不是同一个查询。
- ✋ `title.isEmpty ? preview : title` 收成 `headline`：五处分属三种类型，收了不比现在好（D5）。
- ✋ 合并 `WholeHeight`（`TicketPiece`）和 `WholePoints.Rounded`（`PaperMenu`）：核对过，并不同义——一个只取整高度并垫到最小高度，一个宽高都取整、提案方式也不同。
- 便笺、荷札、开关手传 `brand / dark / high / scale`（约 8 处：`NoteDialog` 3、`TagLabel` 2、`SettingsParts` 的开关 2、`TagRail` 1），想过让画法函数改收一个 `Paper.Stock`。不做：这些函数现在显式收四个值，单元测试直接构造就能测每一笔；改成收环境里来的对象，换来的只是调用处少读几个环境值，测试反而要先造一个 `Stock`。

## 验证记录

| 提交 | 编译 | 截图比对（基线和新构建，浅色深色各 9 屏） | 测试 |
|---|---|---|---|
| `66169f8` 颜色、`f90b2e1` 删死代码、`69ee000` lint | 三个目标通过 | 18 张里 14 张逐像素相同；首页两张差 2 和 8 个像素（噪声）；写作页不比（D6） | 当时没跑；后来全量单元测试通过 |
| `6b38e6d` 测试跟上改版 | 测试目标通过 | 不涉及 | 555 个用例全过；同一套在 `4bfabbc` 上跑过作对照 |
| `b4873dd` 日期和标签的口径 | 通过 | 14 张相同；首页两张差 79 和 16 个像素，落在已知的噪声区 | 同上 |
| `3531e0a` 便笺、按压样式、写作模式、日志 | 通过 | 没拍（前后代码逐行等价，不改静态画面） | 同上 |
| `27c7356` 第五批 | 这个提交单独检出，App 和两个测试目标都编过 | 和下面几行一起，在 `492a74d` 上拍：18 张里 15 张逐像素相同；首页浅色差 16 个像素，在已知的噪声区；写作页两张不比（D6） | 和下面三行一起跑：570 个单元测试全过 |
| `eee2546` 第六批 | 同上，单独检出编过，约定检查通过 | 同上 | 同上 |
| `c91369c` 两处 bug、写库一次一批 | 通过 | 不涉及 | 同上；`savesThatOverlapAfterLanguageChangeKeepTheNewNames` 在去掉保护的代码上确认会不过 |
| `fb00696` 四条守卫 | 通过 | 同上（只加了注释） | 约定检查通过；每条都故意改坏过一次 |
| `577ea15` 界面测试 | 测试目标通过 | 不涉及 | 上一轮不过的 26 条加新补的 2 条，分五组在专用模拟器上单独跑过，都过 |
| 全量 `Tools/test.sh`（在 `c30960f` 上，2026-12-26 04:13–05:31，约 80 分钟） | 通过 | 不涉及 | 约定检查通过；单元测试 570 个全过；手表测试 10 个全过；界面测试 88 条里 87 条过。不过的一条是 `MoreFlowsTests.testMenusCloseWithoutTouchingWhatIsBelow`：用例为了滑回顶上连着两次 `app.swipeDown()`，第一下已经到顶时第二下就成了“下拉写今天”（`PullToWrite`），弹出的从照片添加把后面的点击接走了，时过时不过（单跑 7 次不过 2 次，截图确认过）。是用例的毛病，不是 App 的：改成滑到卡片回到屏幕里就停，连跑 6 遍都过。改完没有再跑全量 |
