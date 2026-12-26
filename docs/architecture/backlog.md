# 降熵任务池和进度

分支 `tidy/entropy`，从 `4bfabbc` 起；2026-12-26 合进 `master`，之后直接在 `master` 上做。状态：✅ 做完并验证过 · ⏳ 待做 · ❓ 要用户定 · ✋ 不做。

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

- ✅ **全量 `Tools/test.sh`**：用户 2026-12-26 说可以以后在 `9f7dd5a` 上跑了一次（约 95 分钟）。单元 599 条里 1 条没过（`notePresentsOverEverythingAndCleansUp`：当时别的模拟器也开着，负荷到了 800，便笺上的按钮 0.9 秒没出来；单独重跑通过，已改成没读到就再等、最多三秒）；界面 89 条里 2 条没过，都是测试的问题，App 没改——`testRebuildIndex`（重建以后设置自己收起，测试正好在它收着的时候去点“完成”，改成等它走完）、`testEveningReminderToggle`（少了“印章”那一行以后，测试机上滚轮只露出上面一截，被当成点得到，就在屏幕外面拖；改成先把整个滚轮滑进屏幕，拖完滑回顶上再关设置）；手表 10 条全过。改完这三条单独跑过，设置那一组（10 条）和编辑器那一组单元测试（9 条）又整组跑过一遍，都过。没有为这三条再跑一次全量。
- ✅ **推送**：iPad 这一轮用户 2026-12-26 说定了，全量跑过以后随这次提交推到 `origin/master`。
- 测试机（iPhone Duo 那种机型）上，设置这种带顶栏的表单一离开顶，系统把顶栏连标题和“完成”一起收走，滑回顶上才回来；普通 iPhone 上顶栏一直钉着（两边都看过）。界面测试里凡是在设置里往下滑过的，点“完成”之前要先滑回去。

这一轮收尾里做了的（2026-12-26）：

- ✅ 删换下来的旧部件：`EntryCard.swift`（`EntryCard`、`EntryRow`）、`ParagraphBadge`、`Chip`，连带只有它们在用的纸片的“墨”那一种（`PaperChip.ink`）、两个尺寸（`Metrics.mat`、`rowThumb`）和“N 段”那条文字；测试里画它们的样张和用例一起删。
- ✅ 补测试：列表卡的断行（不拆词、段末不剩孤字、开引号不留行尾；三条规则各关掉一次，确认用例会不过）；钢印的位置（详情页、列表卡、那年今日三处的版式）和画法（只有明暗、不加颜色、印外面不动、印面跟设置走）；详情页背面的横格（每行一格，齿孔那一格不画线）。
- ✅ 跟不上现状的两条断言：搜索页地点票上邮戳在纸上的墨色（`8dfee5b` 统一成 `Postmark.Ink` 后深了一档）、手表角标的图标名（`3c88142` 起带 `glyph.` 前缀）。
- ✅ 文档跟上画面：`docs/redesign-spec.md` 的 S05、S08、S09、S10、S16、S19，`docs/ui-redesign.md` 的 01、02 各加一句现状。
- ✅ `Tools/lint.sh` 加两条：App 里画邮戳，紧跟着上色的那一行只能是 `Postmark.Ink`；墨的定值只写在 `Postmark.Ink` 里。在旧写法上确认过会报。
- ✅ Xcode 27.3 的“更新到推荐设置”写进 `project.yml`（`xcodeVersion`、`DEAD_CODE_STRIPPING`、`CLANG_ANALYZER_LOCALIZABILITY_NONLOCALIZED`），重新生成工程不会丢。
- ✅ 开场片子改成版本号一变就放一次（用户定的，`cea5db4`）。
- ✅ README 的四张截图（`docs/screenshots` 里的 journal、calendar、detail、review）重拍成现在的画面：iPhone 17e 模拟器，`Tools/TestPhotos/fetch.sh` 的演示照片，整屏 676×1463 不裁；日记和日历滚到 10 月，详情是 10 月 18 日那篇。用户看过定的。

小组件里还有一份写死的邮戳墨色（`WidgetShared/WidgetStamps.swift`），这一轮只做 iPhone，没动，约定检查也只查 App。

## 用户定了的（2026-12-26，都做了）

| 事 | 定的 | 提交 |
|---|---|---|
| `DiaryStore` 里的地名和邮编 | 拆成 `PlaceResolver`，先补测试再拆 | `3edab00`、`0cdb0c6` |
| 搜索按日期筛 | 按显示的那一天 | `aa078d8` |
| 手记建议整组 | 留着：等付费开发者账号的预留代码 | 不改 |
| 只被测试引用的五个成员 | 逐个核对：删 `MediaMonth.visible`、`HomeScreenShortcut.init?(link:)`；`WatchBridge.resetForTesting`、`WidgetBridge.updateNow`、`ReminderPicture.window` 留着，标明只给测试用 | `84ae926` |
| 晚间提醒 | 和别的入口走同一个 `Router.open` | `ba129c1` |
| 邮戳的墨 | 统一成明信片那一组（`Postmark.Ink`）。改画面 | `8dfee5b` |
| 地图的空状态 | 换成统一的小票（`EmptyStamp`）。改画面 | `8dfee5b` |
| 历史文档 | 全部删掉 | `f8eedb7` |
| README | 文字和截图都更新 | 文字 `6101c50`；截图见“待做” |
| 三个目标各带全套图标 | 手表和小组件只带自己用到的 | `3c88142` |
| `ShortcutSeal` 图片集 | 删掉，脚本不再生成 | `98fdc1c` |
| CLAUDE.md 的测试约定 | 改成现在的做法 | `ede772c` |

之后用户另外提的：

| 事 | 做法 | 提交 |
|---|---|---|
| Xcode 里的编译警告 | 清掉 | `8167eec` |
| 找出来的日记（搜索、某一天、标签、地图）和日记列表风格不统一 | 都用列表那种明信片。改画面 | `aaf0c92` |
| 详情页下半 | 改成明信片的背面（横格卡）。改画面 | `92d00af` |
| 邮戳“不光是油墨，还有钢印” | 不沾墨的钢印，压在邮票上（`SteelSeal`，见 `docs/seal-design.md`）；先做的墨线压痕（`7aeb00e`）撤了。改画面，位置用户看过说可以 | `8568d1d`、`45ab9cb` |
| 字体排版那篇文章 | 列表卡的断行按它改了（随 `7aeb00e`）；详情页和编辑器的行距、字号档位表没动 | `7aeb00e` |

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
