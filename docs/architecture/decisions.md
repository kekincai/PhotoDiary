# 架构决策记录

每条写：定了什么、为什么、放弃了什么。新的加在后面。

## D1 每批改动连同测试一起验证（2026-12-26，改写过）

- **起先**：设计还在改，`CLAUDE.md` 规定那个阶段不编不跑测试，机器上另有一个脚本看着，这个项目里一起 `xcodebuild test` 就被停掉。前两批（颜色、删死代码）只用三个目标全量编译加改动前后逐屏截图逐像素比来验证。
- **后来**：用户当天说设计阶段结束了，接下来是修正、补测试、保证正确性，并同意停掉那个看门脚本。从第三批起，每批改动连同单元测试一起编、一起跑，通过了才提交；约定检查 `Tools/lint.sh` 接在 `Tools/test.sh` 开头。
- **发现**：测试目标从改版开始就没编过。改动前的代码（`4bfabbc`）上，测试目标有 14 处编译错误，修到能编以后 537 个用例里 11 个不过，全是界面改了、测试没跟上（见 D4）。这轮重构没有新弄坏任何一个：同一套测试在改动前后的代码上各跑了一遍，不过的是同一批。
- **单元测试一次约 5 分钟**（`Tools/test.sh unit`，含真实照片库测试和手表测试），可以每批都跑；一个多小时的是带界面测试的全量。

## D2 颜色的定值只有一处（2026-12-26）

- **背景**：藏青的浅色值有三种写法（`0.08/0.14/0.23` 十处、`0.078/0.141/0.227` 两处、从 `Color.ink` 解析一处）；“按深浅把动态颜色定成固定值”的小函数抄了七遍；荷札的 `TagInks` 把 `PaperInks` 的六种颜色重算了一遍。
- **决定**：`Color.navy`、`Color.nightSheet` 放 `Shared/Design/StampColors.swift`；`ResolvedColors` 放 `Paper.swift`；`TagInks` 从 `PaperInks` 取共有的颜色。
- **像素**：原来写成 `0.08/0.14/0.23` 的十处，蓝色通道差 1/255，肉眼不可见。回顾页本周七联票在“增强对比度”下原来按普通对比度取主题色，现在跟着对比度走。
- **放弃的做法**：把 `TagInks.ground(for:)` 也搬到 `PaperInks`。测试里按 `TagInks.` 引用它，当时测试编不了，没动。

## D3 删掉的东西（2026-12-26）

逐条用 grep 在产品和测试代码里核对过零引用才删：`Color.soft()`、`Color.hex`、`Metrics.Radius.thumb`、`Metrics.bottomControlInset`、`.paperStamp`、`Color.sheetTone`、`ReplyCardLayout.Form`、`JournalView.buttonWidth`、`DiaryDates.dayOfMonth`、`Opening.Film.isDark`、三个读了不用的环境值、恒为 1 的 `ticketPace`、`MonthFrame` 和 `WeekdayHeader` 里挂历重做后没人走的分支、`EntryCardGrid.onAppear`、过期文案 `"Apple Intelligence"`、`Tools/test.sh` 的 `--fresh`。

只被测试引用的五个成员没删，列在 backlog。

## D4 改版后对不上的测试：删测旧部件的，按现在的样子重写（2026-12-26）

- **删掉的**（部件已经不存在）：头条卡 `LeadCard` / `LeadCardLayout`、垫在下面的纸 `UnderCardsDrawing`、小明信片 `MiniCard`、日付 `DayMark`、撕线 `MonthTear`、相纸 `AlbumPrint`、旧册页的滚动月份算法、搜索时间块的图标、月份版铭的双线。共 13 个用例。
- **补上的**：`JournalLayoutTests`（15 个用例）测现在的明信片版面（`ReplyCardLayout`、`PhotoShape`、`SpreadLayout`）、正文断行（`CardWriting`）、邮编格（`PostalBoxes`、`PostalCode`）、整版邮票（`AlbumLayout`）。
- **按现在的样子改断言的**：详情页的和纸卡（纸边 13、下边 25、两道藏青框线、嵌日期）、月份版铭（不画线、票根跟在年份后面）、年票（月份圆点也是蓝的，取照片范围时让开）、标签页标题（内容里的 `PageTitle`，哪种机型都有荷札）、行内标题和工具栏（日记页顶上没有条也没有按钮）、地名缓存带邮编。
- **顺带发现**：注释说“横的卡片高矮都一样”，实际写满三行的比短的高 0.88 点（`ReplyCardLayout.wide`）。没改版面，测试里放宽到 2 点，记在 backlog。
- **偶发**：`SettingsViewsTests.logCountGrows` 三次里有一次不过（系统日志库里本进程的条数变少了），和改动无关。

## D5 日期和标签的口径（2026-12-26）

- **那年今日**：`DayStamp.isOnThisDay(of:)`——同月同日、年份更早。原来 `DiaryStore`、`WatchBridge`、`WidgetSnapshot`（两处）各写一遍。2 月 29 日只在闰年的 2 月 29 日回来，这是原来四处共同的行为，没改，测试里钉住了。
- **加几天、一天的起止、一周七天**：`DayStamp.adding(days:)`、`.start`、`.end`、`Calendar.week(containing:)`。
- **标签名的清洗**：`CaptionFormat.tagName(typed:)` 一次去掉两头所有的 `#＃` 和空白。原来五处写法略有出入（有的只去半角，有的不去换行），统一以后比原来各处都宽一点：输入 `＃＃旅行#` 现在哪儿都得到“旅行”。
- **宽松比较**：`matchesLoosely` / `containsLoosely`，不分大小写、全半角、重音。搜索页去重关键词原来分重音，现在不分。
- **放弃的做法**：`title.isEmpty ? preview : title` 五处收成 `headline`。它们分属三种类型（`DiaryEntry`、手表的条目、小组件的回忆），收了要么放协议要么抄三遍，不比现在好。

## D6 截图逐像素比对不看写作页（2026-12-26）

写作页的工具栏在地名（邮戳）异步到达时会重排，同一个构建拍几次也会出现两种状态（“完成”钮边缘差 686 个像素或 0 个）；光标也在闪。比对只看其余八屏，写作页靠 `EditorPageTests` 和界面测试。

## D7 日志里公开的只能是种类、数量、错误（2026-12-26）

- **背景**：`Log.swift` 自己写着“说明、标签、搜索词不进日志”，但打开链接时把整个地址标成 `.public`（搜索词和照片标识都在里面），补标签时把标签名标成 `.public`，都会进导出的诊断日志。
- **决定**：`DeepLink.kind`（就是地址里的主机名）是链接唯一能进日志的部分；补标签只记照片标识（默认私有）。`Tools/lint.sh` 拦住把地址、说明、标签、搜索词标成 `.public` 的日志。

## D8 启动参数只在 `LaunchOptions` 里读（2026-12-26）

- **背景**：`-uiTesting`、`-holdSplash` 等 7 个开关散在 8 个文件里各自查 `ProcessInfo`，`PhotoDiaryApp` 上挂着三个静态量被 `Intelligence`、开屏、设置页反过来引用；带值的两个（`-openURL`、`-homeScreenShortcut`）各读各的 `UserDefaults`。
- **决定**：`LaunchOptions(arguments:)` 是个可以拿任意参数表构造的值，`LaunchOptions.current` 是这次启动的。参数名是和界面测试、截图脚本的约定，一个没改。`PhotoDiaryApp` 上的三个静态量删掉，调用方全部迁过去。
- **防回归**：`Tools/lint.sh` 拦住别处读 `ProcessInfo` 的参数和环境变量；另外反过来查一遍——界面测试传的每个参数，App 里都得有人认（改了名、删了读它的代码，测试会悄悄变成没在测那个情形）。
- **不动的**：`Opening.isDue(…isUITesting:forced:)` 的参数原样保留，它是纯函数，测试直接传值。

## D9 列表的顺序只有一条（2026-12-26）

- **背景**：`DiaryStore` 排日记是“先照片日期、再时刻、同刻按 id”，注释里写明了原因（只按时刻排，跨时区的照片会把一个月拆成两段）。搜索页把字面匹配和模型条件两路结果并起来以后，却只按时刻重排了一遍，再按“相邻同月”分组——正好是注释里说的那个坑：十二月被十一月隔开时会出现两个同 id 的月份。
- **决定**：比较器收成 `DiaryEntry.newestFirst`，Store 和搜索页都用它。这是一处行为修正：搜索结果里跨时区、挨着月界的日记，顺序会和日记列表一致。
- **没动的**：一年回顾（按时刻）、地图（按时刻、点过的在前）各有自己的顺序，不按月分组，语义不同。

## D10 这一批里别的“各收一处”（2026-12-26）

- **一排孔的匀法**：`Perforation.centres(along:radius:spacing:)`。票边（`StampEdge`）、整版票之间（`PerforationLines`）、菜单的连票（`TicketShape`）、小组件的附票（`TabbedStamp`）原来各写一遍同一个算式，附票的注释还写着“孔距和四边一样”——现在是同一个函数保证的。孔心的算法从 `pitch × (i + 0.5)` 统一成 `length × (i + 0.5) ÷ count`，差在浮点的最后一位。
- **相机**：界面上问“能不能拍照”都问 `Router.hasCamera`。原来长按“+”的菜单和“从照片添加”各自直接问系统，测试里改 `router.hasCamera` 管不到它们。
- **语言**：按语言找 `.lproj`、拼“语言_地区”的 locale 原来在 App、桌面快捷操作、小组件各写一遍，收到 `AppLocalization.swift`（三个目标都编它）。
- **最近的照片**：长按“+”的菜单自己查了一遍照片库，和 `AssetImages.recentAssets` 逐行相同，改成调它。“从照片添加”那份查的东西不一样（要长宽比、能限定某一天），留着。
- **键**：`"journalMode"`、`"mapHome"` 两个字面量改成 `JournalMode` 上的常量。
- **`DiaryStore.entries`** 改成 `private`：外面没有人读它，读日记都走 `entry(_:)` 和派生出来的那几份。

## D11 修掉两处核对属实的 bug（2026-12-26）

任务池里记着两处“没复现的嫌疑”。读代码确认都成立，各补了能在旧代码上失败的测试。

- **过了零点，手表快照的日期和那年今日不是同一天**。`WatchBridge.buildSnapshot` 的“今天”取系统时间，那年今日和本周却取 Store 上次回前台那天算好的。App 昨天进的后台、过了零点被表叫醒时，发出去的是新日期配昨天的那年今日。改法：出快照前先 `store.refreshDay()`，日期用 `store.today`。测试 `snapshotAfterMidnightUsesTheNewDay`。
- **换界面语言后，没重查到的地方下次启动变回旧语言**。换语言只清了内存里的地名；库里地名表的旧行还在，而“地名的语言”在重查开始时就记成了新的。于是：这次没查到的（断网），或查到一半被结束的，下次启动会从库里拿旧语言的名字当现成的补回去，并且不再重查。改法：清空地名表这件事跟着下一次保存写进库（`IndexDatabase.Changes.clearsPlaces`），写成功了才记下新语言；没写成就被结束的话，下次启动看到的还是旧语言，会整个重来一遍。测试 `placesNotFoundAfterLanguageChangeDoNotComeBackInTheOldLanguage`、`interruptedLanguageChangeNeverShowsOldNames`。
- **顺带的行为变化**：换语言后“地名的语言”这个键不再立刻变，而是清库成功后才变（毫秒级）；原有测试里读这个键的一处改成了等它变。
- **修法自己带出来的一处，同一个提交里补上了**：`persist` 原来可以两批交错（防抖的保存撞上进后台的立即保存，或上一批还在写库时又来一批）。平时两批写的是不同的行，没事；加了“清掉旧地名”以后，两批都会带上它，后一批手里没有新地名，把前一批刚写进去的清掉。全量单元测试里偶发地查出来的（单独跑那一条会过）。改法：写库一次只写一批，上一批写完再取这一批的变化（`DiaryStore.writing`）；已经开始写的一批不跟着调用方取消。测试 `savesThatOverlapAfterLanguageChangeKeepTheNewNames`，去掉等待那一行它必不过。
- **`Bundle.language("")` 返回 nil**：空名字会让系统随便给一个语言包（实测给的是简体中文）。调用方都传 `AppLanguage` 的代码，走不到；单元测试查出来的，顺手堵上。

## D12 照片库层不认识上面的 App 层（2026-12-26）

`Library/DayPhotos.swift` 原来回头去调 `App/EveningReminder.swift` 的 `Reminder.photos(on:)`：查“某一天拍的照片”是照片库的事，却住在提醒里。现在查询和它的结果类型（`DayPhotos.Photo`）、“这张还在不在”（`DayPhotos.exists`）都在 `DayPhotos`，提醒只留排期和挑哪一张这些纯函数，不再 `import Photos`。

`Tools/lint.sh` 拦着：`PhotoDiary/Library` 里不许出现 `Reminder.`、`Router.`、`WatchBridge.`、`WidgetBridge.`、`HomeScreenShortcuts.`、`PhotoDiaryApp.`。

同一批里两处纯整理：各页都在用的卡片件（投影、按下、字号上限、小歪斜）原来住在搜索页的 `SearchCards.swift`，搬到 `Design/Components/CardPieces.swift`，搜索页自己的取图留在原处；“票面的纸”原来是 `PlaceStamp.paper(inks, dark:)`，日记、回顾都回头去问搜索页的邮票，现在是 `PaperInks.ticket(dark:)`。编辑器邮票的纸（`EditorStamp.paper`）和详情页裱纸（`Mounting.paper`）颜色不同、是另外两种纸，没有并。

## D13 界面测试跟上改版（2026-12-26）

改版以后界面测试没跟着改（那时的约定是设计阶段不跑测试）。在 `4bfabbc` 之后第一次整轮跑，不过的都是入口变了，不是功能坏了：

- 日记右上角的“更多选项”没有了，设置在回顾页最底下的暖帘，标签页从回顾页“标签”的标题进 → `openSettings()`、`openTags()` 两个共用的走法。
- 地图上“显示全部地点”的按钮换成了左上角的图名票（一直在）→ 测试改成：把地图拖开，点图名票，今天那枚票回到屏幕上。
- 地图上的票：第一下抬起来，并在一起的再点是放大，分开以后才进那一篇；点得到的只有票面，下面的地名不算 → 点票面、最多点七下。
- 搜索的“选择日期”从一张卡片变成能填的定期券加挂历 → 点“开始日期”，挂历里今天点两下（开头填好自动接着填结尾），点挂历上的“检索”。

新补的端到端用例：标签改名时名字不合规（一张“没有完成”的便笺，标签不变）、改名时写不进照片（同上，`-failCaptionWrites`）。

整轮 86 条里当时不过 26 条。24 条是上面这些入口；另外两条（`testWriteNewDiaryFromPlusButton`、`testUnwrittenTodayOpensAddFromPhotos`）是被连累的：前面地图那条失败时把日记停在了地图视图上，后面从列表找日记的找不到，没清掉的那篇又让“今天还没写”不成立。入口改好以后这两条原样通过。日记的视图存在场景状态里（`@SceneStorage`），不是用户设置，App 启动时清不掉，所以没有加“每次测试从列表开始”的重置——一条失败还是可能连累后面的，看结果时先看最早不过的那条。

改的时候踩到的一处：挂历是一张盖在浏览页上的纸，浏览页上同名的“开始日期”“结束日期”“检索”还在界面树里，顺序也不在前。同名时取“点得到的那个”（`topmost(_:)`），不按顺序取。

26 条加新补的 2 条都在专用模拟器上单独跑过（分五组，没有整轮重跑）；整轮留到最后那一次全量。

## D14 文字表的出入交给机器查（2026-12-26）

“界面文字都进 `Localizable.xcstrings`、补齐英文日文、去掉的也删掉”原来全靠人记：命令行构建不写 catalog，漏一条不报错，界面上是一句没翻的中文。`Tools/lint-strings.py`（`Tools/lint.sh` 末尾调它）查三件事：

1. 代码里带中文的字面量，三张表里都有（`\(…)` 对一个占位符；快捷指令的短语对 `${applicationName}`）。
2. `Localizable`、`AppShortcuts` 里的每个词条，代码里还有人用。
3. 每个词条的 `en`、`ja` 都有值、状态是 translated，复数变体逐个算。

接进去的时候现状是干净的：没有漏进表的、没有没人用的、没有缺翻译的。不是界面文字的十六行（历注、语言自己的名字、测试用的假引擎、给系统看的任务名、切字用的字符集）行尾标了 `// lint:allow <理由>`。日志和无障碍标识符不算界面文字。

故意造了三种出入（加一句没进表的 `Text`、表里加一条没人用的、删一条的日文、把一个复数变体标成没翻完），每种都报。

**没查的**：只认带中文的字面量（源语言是中文），纯英文、纯符号的新文字查不到；“数量用复数变体”没有机械地查——`合并 %lld 个标签`（至少两个）、字数上限、百分比这几条不该有单数，例外比规则多。

同一批里另外三条守卫（`Tools/lint.sh`），都是 CLAUDE.md 里写着“写错了不报错”的事：

- **图标名**：提到 `glyph` / `bridged` 的行里，小写点分的名字都得在 `Assets.xcassets/Glyphs` 里有。接进去时 51 个引用全都存在。名字经别的函数转一手的（键盘上方那一排的 `key("hashtag", …)`）查不到。
- **三份图标资源**：Watch、小组件的 `Glyphs` 目录和 App 的逐字节相同（同一个脚本写的三份，手改其中一份就对不上）。
- **开发语言**：`project.yml` 和 pbxproj 里的 `DEVELOPMENT_LANGUAGE` 都是 zh-Hans。

