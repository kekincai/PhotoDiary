#!/bin/zsh
# 约定检查：CLAUDE.md 里能机械检查的界面约束，加上 docs/architecture 里定下的“唯一出处”和依赖方向。
# 只用 grep（文字表那一段是 Tools/lint-strings.py），一两秒跑完；不编译、不碰模拟器。有违反就列出来，退出码 1。
#
#   Tools/lint.sh
#
# 确实要破例的那一行，行尾写 `// lint:allow <理由>`。
set -u
cd "${0:A:h}/.."

failed=0

# check <说明> <正则> <目录…> [-- <不查的文件正则>]
check() {
    local title=$1 pattern=$2; shift 2
    local -a dirs; local skip='^$'
    while (( $# )); do
        if [[ $1 == -- ]]; then skip=$2; break; fi
        dirs+=$1; shift
    done
    local hits
    hits=$(grep -rnE --include='*.swift' -- "$pattern" $dirs 2>/dev/null \
        | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//' \
        | grep -v 'lint:allow' \
        | grep -vE "$skip" || true)
    if [[ -n $hits ]]; then
        print -r -- "✘ $title"
        print -r -- "$hits" | cut -c1-200 | sed 's/^/    /'
        failed=1
    fi
}

app=(PhotoDiary)
ui=(PhotoDiary Shared WidgetShared)
all=(PhotoDiary Shared WidgetShared SealKit PhotoDiaryWatch PhotoDiaryWidgets)

# —— 界面约束（CLAUDE.md）——
check "等待用 InkSpinner，不用系统的转圈" 'ProgressView\(\)' $all
check "弹窗用 .noteDialog，菜单用 PaperMenuButton / .paperContextMenu" \
    '\.alert\(|\.confirmationDialog\(|(^|[^A-Za-z])Menu[[:space:]]*[({]|\.contextMenu([[:space:]]*[({]|$)' $app
check "图标用自己画的 glyph，不用 SF Symbols（Watch、小组件、快捷指令除外）" 'systemName:|systemImage:' $app Shared \
    -- '^PhotoDiary/App/(AppIntents|HomeScreenShortcuts)\.swift:'
check "不用带系统文字的控件" 'ContentUnavailableView|\.searchable\(|\.onDelete\(|Tab\(role:' $ui
check "字体不写死名字，走 Font.diary" 'Font\.custom\(|UIFont\(name:' $all

# —— 文字和多语言 ——
check "String(localized:) 要带 bundle: .app, locale: .app" 'String\(localized:[^)]*\)' $ui \
    -- 'bundle: '
check "日期用 DiaryDates 格式化，不另建 DateFormatter" 'DateFormatter\(\)' $ui \
    -- '^Shared/Model/DiaryDates\.swift:'

# —— 唯一出处（docs/architecture/README.md）——
check "藏青的定值用 Color.navy，不写字面量" 'red: 0\.0(8|78),[[:space:]]*green: 0\.14' $all \
    -- '^Shared/Design/StampColors\.swift:'
check "深色纸用 Color.nightSheet，不写字面量" 'red: 0\.118,[[:space:]]*green: 0\.165' $all \
    -- '^Shared/Design/StampColors\.swift:'
check "三色图标用 .glyphTones()" 'foregroundStyle\(Color\.ink, Color\.glyphTone, Color\.sun\)' $all \
    -- '^Shared/Design/StampColors\.swift:'
check "按深浅定色用 ResolvedColors，不另建 UITraitCollection" 'UITraitCollection[[:space:]]*\{' $ui \
    -- '^PhotoDiary/Design/Components/Paper\.swift:'
check "那年今日的口径是 DayStamp.isOnThisDay(of:)" 'month == [A-Za-z.$0-9]+\.month && .*year < ' $all \
    -- '^Shared/Model/DayStamp\.swift:'
check "加几天用 DayStamp.adding(days:)，一天的起止用 start / end" 'DayStamp\(.*date\(byAdding: \.day|byAdding: \.day, value: 1, to: .*addingTimeInterval\(-1\)' $all \
    -- '^Shared/Model/DayStamp\.swift:|JournalContents\.swift:|DateRangeCalendar\.swift:'
check "标签名的清洗是 CaptionFormat.tagName(typed:)" 'charactersIn: "#＃' $all -- '^Shared/Model/CaptionFormat\.swift:'
check "宽松比较用 matchesLoosely / containsLoosely" 'diacriticInsensitive' $all -- '^PhotoDiary/Intelligence/SearchIntent\.swift:'
check "出错的便笺用 .errorNote(\$message)，不另拼“没有完成”" 'noteDialog\("没有完成"' $ui \
    -- '^PhotoDiary/Design/Components/NoteDialog\.swift:'
check "新写还是追加由 DiaryStore.writeMode(for:) 定" 'entry\([^)]*\) == nil \? \.new : \.append' $ui \
    -- '^PhotoDiary/Library/DiaryStore\.swift:'
check "日志里公开的只能是种类、数量、错误：地址、说明、标签、搜索词不标 .public" \
    'Log\.[a-z]+\.[a-z]+\(.*\\\(([^)]*(absoluteString|\.url|caption|query|keyword)[^)]*|tag|name|text), privacy: \.public' $all
check "持久化的键写成挨着类型的常量，不写字面量" '@(AppStorage|SceneStorage)\("' $all
check "按语言找文字包走 Bundle.language(_:)" 'ofType: "lproj"' $all \
    -- '^Shared/Model/AppLocalization\.swift:'
check "一排孔的匀法走 Perforation.centres" 'length / \(radius \*' $all \
    -- '^Shared/Design/StampEdge\.swift:'
check "要按月分组的列表用 DiaryEntry.newestFirst 排" 'sorted \{ \$0\.sortDate > \$1\.sortDate \}' PhotoDiary/Views/Search PhotoDiary/Library/DiaryStore.swift
check "照片库这一层不认识上面的 App 层（提醒、路由、手表和小组件的桥）" '(^|[^A-Za-z.])(Reminder|ReminderScheduler|Router|WatchBridge|WidgetBridge|HomeScreenShortcuts|PhotoDiaryApp)\.' PhotoDiary/Library
check "票面的纸走 PaperInks.ticket(dark:)" '\? *[A-Za-z]+\.paper *: *(Color)?\.paperCard' $all \
    -- '/Design/Components/Paper\.swift:'
check "有没有相机问 Router.hasCamera" 'isSourceTypeAvailable' $all \
    -- '^PhotoDiary/App/HomeScreenShortcuts\.swift:'
check "启动参数只在 LaunchOptions 里读" 'ProcessInfo\.processInfo\.(arguments|environment)' $all \
    -- '^PhotoDiary/App/LaunchOptions\.swift:'
check "日志走 Log，不用 print / NSLog" '(^|[^A-Za-z.])print\(|NSLog\(' $all
check "Logger 只在 Log.swift 里建（手表自己一个）" '(^|[^A-Za-z])Logger\(' $all \
    -- '^(PhotoDiary/App/Log|PhotoDiaryWatch/WatchStore)\.swift:'

# —— 依赖方向 ——
check "Shared、WidgetShared 不认识 App 里的类型" \
    '(^|[^A-Za-z.])(AppLanguage|BrandColor|DiaryStore|Router|WatchBridge|WidgetBridge|AssetImages|PhotoDiaryApp)([^A-Za-z]|$)' Shared WidgetShared
check "SealKit 只用 CoreGraphics / CoreText / Foundation" '^import (SwiftUI|UIKit|WatchKit|Photos)' SealKit
check "Library、Intelligence 不碰 SwiftUI" '^import SwiftUI' PhotoDiary/Library PhotoDiary/Intelligence

# —— 和界面测试的约定 ——
# 界面测试传的每个启动参数，App 里都得有人认：改了名字、删了读它的代码，测试会悄悄变成没在测那个情形。
for name in $(grep -rhoE '"-[A-Za-z]+"' PhotoDiaryUITests | tr -d '"' | sort -u); do
    [[ $name == -Apple* ]] && continue
    if ! grep -rqE "\"-?${name#-}\"" PhotoDiary --include='*.swift'; then
        print -r -- "✘ 界面测试传了 $name，App 里没有人读它"
        failed=1
    fi
done

# —— 邮戳的墨 ——
# 邮戳只有墨，墨只取 Postmark.Ink（照片上、邮票上、纸上）：App 里画一枚邮戳，紧跟着上色的那一行不能是别的颜色。
# 用别的层盖出两种墨的（.mask、.hidden 加 overlay），颜色在那几层上，同样走 Postmark.Ink。手表是黑底白字，不在这里查。
hits=$(grep -rnE -A2 --include='*.swift' '(^|[^A-Za-z.])Postmark\(' $app \
    | grep -E '\.(foregroundStyle|foregroundColor|tint)\(' | grep -v 'Postmark\.Ink' | grep -v 'lint:allow' || true)
if [[ -n $hits ]]; then
    print -r -- "✘ 邮戳的墨只取 Postmark.Ink"
    print -r -- "$hits" | cut -c1-200 | sed 's/^/    /'
    failed=1
fi
# 墨的定值（透明度 0.68 / 0.72 的藏青、月白）只写在 Postmark.Ink 里。只查 App：手表和小组件的票另有一套底色。
check "邮戳的墨只取 Postmark.Ink，不另写一份定值" 'navy\.opacity\(0\.(68|72)\)|red: 0\.86, green: 0\.91, blue: 0\.95' $app Shared \
    -- '^Shared/Design/Postage\.swift:'

# —— 工程设置 ——
# 开发语言必须是 zh-Hans：源语言的文字编译后不单独成表，改成 en 的话中文界面里 SwiftUI 的文字会变成英文。
if grep -hE 'DEVELOPMENT_LANGUAGE' project.yml PhotoDiary.xcodeproj/project.pbxproj | grep -qv 'zh-Hans' \
        || ! grep -q 'DEVELOPMENT_LANGUAGE' project.yml; then
    print -r -- "✘ DEVELOPMENT_LANGUAGE 必须是 zh-Hans（project.yml 和 pbxproj）"
    failed=1
fi

# —— 图标 ——
# 图标名字写错了不报错，界面上是一块空白：提到 glyph / bridged 的那些行里，名字都得是画出来的图标。
# （名字经别的函数转一手的，比如键盘上方那一排的 key("hashtag", …)，这里查不到。）
glyph_names() {
    grep -rnE '[Gg]lyph|bridged\(' --include='*.swift' "$@" \
        | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//' | grep -v 'lint:allow' \
        | grep -oE '"(glyph\.)?[a-z][a-z0-9]*(\.[a-z0-9]+)*"' | tr -d '"' | sed 's/^glyph\.//' | sort -u
}
for name in $(glyph_names $all); do
    if [[ ! -d PhotoDiary/Assets.xcassets/Glyphs/glyph.$name.symbolset ]]; then
        print -r -- "✘ 没有 glyph.$name 这个图标（Tools/Glyphs/make-glyphs.swift 里画了才有）"
        grep -rnE "\"(glyph\.)?${name//./\\.}\"" --include='*.swift' $all | grep -E '[Gg]lyph|bridged\(' | cut -c1-160 | sed 's/^/    /'
        failed=1
    fi
done
# 手表和小组件只带自己用到的图标（清单在 Tools/Glyphs/make-glyphs.swift）。带的每一个都是同一个脚本写出来的，
# 得和 App 那份逐字节相同；它们的代码（连同编进去的 Shared、WidgetShared）用到的每一个都得带着。
for pair in "PhotoDiaryWatch:PhotoDiaryWatch Shared" "PhotoDiaryWidgets:PhotoDiaryWidgets Shared WidgetShared"; do
    copy=${pair%%:*}
    for set in $copy/Assets.xcassets/Glyphs/*.symbolset(N); do
        if ! diff -rq $set PhotoDiary/Assets.xcassets/Glyphs/${set:t} >/dev/null 2>&1; then
            print -r -- "✘ $copy 的 ${set:t:r} 和 App 的不一样：跑 Tools/Glyphs/generate.sh 重新写，别手改"
            failed=1
        fi
    done
    for name in $(glyph_names ${=pair#*:}); do
        if [[ ! -d $copy/Assets.xcassets/Glyphs/glyph.$name.symbolset ]]; then
            print -r -- "✘ $copy 用了 glyph.$name 但没带它：加进 Tools/Glyphs/make-glyphs.swift 里它的清单，再跑 Tools/Glyphs/generate.sh"
            failed=1
        fi
    done
done

# —— 文字表 ——
# 代码里的字都进了表、表里的词条都还有人用、英文日文都翻了：单独一个脚本（要解析 JSON）。
python3 Tools/lint-strings.py || failed=1

if (( failed )); then
    print "有违反约定的地方。确实要破例的，在那一行行尾写 // lint:allow <理由>。"
    exit 1
fi
print "约定检查通过"
