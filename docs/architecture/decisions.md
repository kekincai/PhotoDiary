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
