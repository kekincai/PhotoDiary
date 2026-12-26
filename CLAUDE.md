# PhotoDiary

照片日记：日记写在照片的“说明”里。工程用 XcodeGen（`project.yml`），改了文件结构后运行 `xcodegen generate`，并确认 pbxproj 的签名设置没变。

## 界面约束

- **能用画面说明的，就不写文字说明。** 空状态只有一句标题，分组标题下不加副标题，设置 footer 只留画面表达不了的事实。新增一行说明前先问：去掉它用户会不会做错？详见 `docs/ui-redesign.md` 的“原则”。
- 主题色只用在标签、“+”按钮、追加感想和“完成”这类主动作、选中态、开关、日期范围、正在填的输入框、今天的日期圆上，颜色交给照片。
- 印章和 App 其余部分是同一种画法：平涂的朱红、白字、干净的几何边，不做旧、不加纹理。原印是图标邮票上那轮太阳——圆印、联珠边、篆书“本”（`DiarySeal`）。印（`SealMark`）只放在落定和署名的地方，一屏最多一枚，不当装饰；一两位数字的日期落定了，数字本身做成日期印（`DateSeal`，一轮红色的圆）；一行字的日期，印跟在行末，不压字。印面只有这一枚，没有换印的设置。朱红不是主题色，不用在按钮、选中态这些控件上。邮戳（`Postmark`）是另一样东西：只有墨，墨只取 `Postmark.Ink` 那一份（照片上、邮票上、纸上）。钢印（`SteelSeal`，`.steelSeal(at:side:)`）又是一样：不沾墨的原印，压在明信片的邮票上（印心落在邮票下沿，上半压票、下半压进照片或卡纸），把底下的东西按印面的起伏错开、打上明暗，不加颜色不加纹理；它不算那“一屏最多一枚”的印，每张明信片一枚。只加在它碰到的那几层上，别把整张卡包进去；系统画的东西（实况照片、视频、文本框）和一色的纸过不了着色器，用 `SteelSealLight` 叠明暗。改图标和印章先看 `docs/seal-design.md` 和 `Tools/AppIcon/generate.sh --preview` 的样张；标识里的字自己画，不取字体的轮廓。
- 图标是自己画的一套（`Tools/Glyphs/make-glyphs.swift`，资源名 `glyph.<名字>`；App 带全套，Watch 和小组件只带自己用到的，清单在这个文件里，它们要用新的图标就加一行，漏了 `Tools/lint.sh` 会报；三份资源都由 `Tools/Glyphs/generate.sh` 写，别手改），日式物件做母题：线条藏青，一块平涂的水色，红点只给“日”。不用 SF Symbols（Watch、小组件、快捷指令这些系统画的地方除外；主屏快捷操作用同一个脚本导出的模板图 `shortcut.<名字>`）。改图标先看 `Tools/Glyphs/generate.sh --preview <目录>` 的样张。SwiftUI 自己画的地方写 `Image("glyph.xxx")`（自绘的菜单 `PaperMenuItem` 的 `glyph:` 只写名字）；导航栏里的东西（工具栏按钮、标题旁的图标）、iPad 的系统标签栏、分享面板的预览、长按看大字由 UIKit 画，只认 `Image.bridged("xxx")`（工具栏按钮写 `Button("…", glyph:)`），写错了不报错，界面上是一块空白。
- 配色跟图标那枚邮票走：白底、藏青字（`Color.canvas`、`Color.ink`；页面的底是白，不用纸色——纸色铺满一屏显黄，用户 2026-12-26 否掉的，不要改回去；纸色只留给票、荷札、纸钮这些纸做的东西），数字用圆体（`.fontDesign(.rounded)`）。邮票的齿孔边（`StampEdge`）只用在真是“一枚票”的地方：日历的整版、分享图和一年回顾的封面、空状态和权限页的小票、明信片角上和编辑器右上角的邮票、地图上的标注、设置里主题色那版小邮票、提醒通知的配图、小组件和 Watch 上的票。别的卡片不加齿孔。
- 等待一律用 `InkSpinner`（转着的巴，三档 16 / 22 / 34），不用系统的转圈 `ProgressView()`；知道进度的才用进度条。按钮里转的时候别给按钮加 `.disabled`（会变灰，白色的转圈看不见），在动作里挡住重复点。
- 空状态一律用 `EmptyStamp`：一枚小票，票面一个三色图标，票下一句标题，最多一个文字按钮。
- 标签一律用 `TagLabel`（荷札，`TagLabel.swift`）显示，界面上不出现“#”；存进说明的格式、正文原文（编辑器里、说明格式页的原文）和教人怎么输入的提示（搜索框的占位字）除外。
- 弹窗一律用 `.noteDialog`（便笺，`NoteDialog.swift`），菜单用 `PaperMenuButton` / `.paperContextMenu`（连票，`PaperMenu.swift`；长按一篇日记是 `.entryContextMenu`），不用系统的 `alert`、`confirmationDialog`、`Menu`、`contextMenu`。
- 顶栏的按钮是纸钮（`PaperButton.swift`）：`PaperToolbarItem` 里放 `Button("…", glyph:)` 或 `PaperMenuButton`，推入的页面加 `paperBackButton()`（`routes()` 里的已经加了）。三个标签页和推入的页面顶上没有条：`openTop()`，标题是内容里的 `PageTitle`，跟着滚走，别加回导航栏标题和底色；只有设置、编辑器这些表单的顶栏垫纸（`paperBar()`）。输入框垫 `.paperField(cornerRadius:)`，清除键用 `PaperClearButton`（`PaperField.swift`）。
- iPhone 底部的标签栏保留现在的样子（玻璃胶囊加主题色“+”，`RootView` 的 `FloatingTabBar`），只换图标：用户 2026-12-25 定的，不要再提议重做。
- 票据的细节共用一套，不另画：撕线、缺口、印框在 `TicketPiece.swift`（`TicketTear`、`TicketPiece`），纸的颜色和侧面那一线厚度在 `Paper.swift`（`PaperInks`、`PaperCanvas`）；菜单的连票是 `TicketShape`，荷札是 `TagShape`。
- 回顾页顶上那幅画（`SceneCard`）和图标是同一份画法（SealKit 的 `StampScene`）：改它之前先存一份图标的校验值，改完跑 `Tools/AppIcon/generate.sh`，三张图标必须一个字节都不变。
- 画印的代码在单独的目标 SealKit（`SealKit/`）里，图标脚本和各个目标共用，别搬回 App 目标；跟 SwiftUI、UserDefaults 沾边的不放进去。

## 文字和多语言

- 所有界面文字都要进 `PhotoDiary/Resources/Localizable.xcstrings`，并补齐 `en`、`ja` 翻译（源语言是简体中文）。命令行构建不会自动把新文字写进 catalog，要手动加；去掉的文字也从 catalog 删掉。这三件事（进表、删掉、补齐翻译）`Tools/lint.sh` 会查；不是界面文字的中文字面量在行尾写 `// lint:allow <理由>`。
- 代码里取文字写 `String(localized: …, bundle: .app, locale: .app)`：系统的 `String(localized:)` 按启动时的语言查表，不传 bundle 的话 App 内切换语言后不会变（见 `Shared/Model/AppLocalization.swift`）。SwiftUI 的 `Text("…")` 不受影响。
- 不用系统自带文字的控件（`ContentUnavailableView.search`、`onDelete` 的“删除”、系统的 `alert` / `confirmationDialog`、`Tab(role: .search)` 和 `.searchable` 的搜索框）：它们跟系统语言走。弹窗走 `.noteDialog`，每个按钮的字自己写；搜索框是搜索页顶上的查询单（`SearchView`）。
- 数量用复数变体（英文 one / other）。
- Info.plist 里的文字（App 名、权限说明）在 `InfoPlist.xcstrings`，iPhone 和 Watch 共用。App 内界面在系统语言不受支持时用英语（`AppLanguage.resolved`）；系统显示的文字（App 名、权限说明、Watch、小组件）回退到开发语言简体中文。`DEVELOPMENT_LANGUAGE` 必须是 zh-Hans：源语言的文字编译后不单独成表，改成 en 的话中文界面里 SwiftUI 的文字会变成英文。
- 日记正文的字体走 `Font.diary` / `DiaryFonts`（系统字体，没有可选项），不写死字体名。
- 日期一律用 `DiaryDates` 按界面语言格式化，不写死中文格式。

## 测试

- 改了逻辑（写入、同步、解析、日期这些）就在 `PhotoDiaryTests` 里补单元测试，改了界面流程就在 `PhotoDiaryUITests` 里补一条，补完只跑相关的：`Tools/test.sh --keep only <目标/类[/用例]>…`（界面测试一条一两分钟）。全量 `Tools/test.sh`（全量和 `unit` 的末尾会借一台已有的手表模拟器跑 `PhotoDiaryWatchTests`，没有手表模拟器就跳过）一次约 80 分钟、占满整台机器：只在一轮改动收尾、推送前跑**一次**，不要为中间版本跑。用户说又进了设计阶段（画面还在来回改）的那一段例外：只做设计、实现、编译装到模拟器看效果，不写也不跑测试，等他看过说这一轮定了再补。
- `Tools/test.sh unit` 只跑单元测试（连手表的），约 5 分钟，改了逻辑随时可以跑；约 80 分钟的是带界面测试的全量。
- `Tools/lint.sh` 是约定检查（几秒，只用 grep）：上面这些能机械检查的界面约束，加上 `docs/architecture/README.md` 里“每个概念的唯一出处”。`Tools/test.sh` 开头先跑它。新定下一条“只在一处”的规矩，就在里面加一条检查，并在旧写法上确认它会报；确实要破例的那一行行尾写 `// lint:allow <理由>`。
- 系统在后台队列上调用的代码（PhotoKit 的观察者和回调、`performChanges` 的闭包、WCSession 代理、`requestPlayerItem` 等）必须是 `nonisolated` 或 `@Sendable` 闭包：工程默认主线程隔离，写错了不会编译报错，运行时直接闪退。新加这类回调要在 `PhotoKitIntegrationTests` 里真的触发一次。
