#!/usr/bin/env python3
"""文字表的约定检查（CLAUDE.md“文字和多语言”第一条），由 Tools/lint.sh 调用，不到一秒。

命令行构建不会把新文字写进 catalog，也不会把去掉的删掉，所以三件事在这里查：
  1. 代码里带中文的字面量，文字表里都有（插值按占位符对）。
  2. 文字表里的每个词条，代码里还有人用。
  3. 每个词条都有 en、ja，状态是 translated，没有空的。

不是界面文字的那一行（历注这类各语言都用原字的表、测试用的假数据、给系统看的名字），行尾写 // lint:allow <理由>。
日志（Log.xxx.info(…) 这类）和无障碍标识符不算界面文字。
"""
import glob
import json
import re
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
CATALOGS = ["Localizable", "AppShortcuts", "InfoPlist"]
SOURCES = ["PhotoDiary", "Shared", "WidgetShared", "PhotoDiaryWatch", "PhotoDiaryWidgets"]

# 一段插值：\( … )，里面可以再有两层括号和字符串。
INTERPOLATION = r'\\\((?:[^()"]|\((?:[^()"]|\([^()]*\))*\)|"(?:[^"\\]|\\.)*")*\)'
LITERAL = re.compile(r'"((?:[^"\\\n]|' + INTERPOLATION + r'|\\.)*)"')
# 文字表里的占位符：%@、%lld、%1$@ …，快捷指令短语里是 ${名字}。
PLACEHOLDER = r'(?:%(?:\d+\$)?(?:@|lld|ld|d|\.\d+f|f)|\$\{[A-Za-z]+\})'
CJK = re.compile(r'[\u3040-\u30ff\u4e00-\u9fff]')
WORDS = re.compile(r'[A-Za-z\u3040-\u30ff\u4e00-\u9fff]')
NOT_INTERFACE = re.compile(r'\b[Ll]og\.(?:[a-z]+\.)?(?:debug|info|notice|warning|error|fault)\(|\bsignposter\.|accessibilityIdentifier|lint:allow')
# Info.plist 里不显示给人看的键：只有开发语言的值。
NOT_SHOWN = {"CFBundleName"}

problems = []


def load(name):
    with open(f"{ROOT}/PhotoDiary/Resources/{name}.xcstrings", encoding="utf-8") as f:
        return json.load(f)["strings"]


def units(node):
    """一种语言下所有要翻译的值：(状态, 值)。复数变体、设备变体、替换都展开。"""
    found = []
    if "stringUnit" in node:
        found.append((node["stringUnit"].get("state"), node["stringUnit"].get("value")))
    if "stringSet" in node:
        found += [(node["stringSet"].get("state"), value) for value in node["stringSet"].get("values", [])]
    for kinds in node.get("variations", {}).values():
        for variant in kinds.values():
            found += units(variant)
    for substitution in node.get("substitutions", {}).values():
        found += units(substitution)
    return found


catalogs = {name: load(name) for name in CATALOGS}
keys = set().union(*catalogs.values())
# 快捷指令的一个词条下有好几句说法，代码里每句都写着：源语言的每个值也算数。
for entry in catalogs["AppShortcuts"].values():
    keys |= {value for _, value in units(entry.get("localizations", {}).get("zh-Hans", {})) if value}

sources = {}
for folder in SOURCES:
    for path in glob.glob(f"{ROOT}/{folder}/**/*.swift", recursive=True):
        with open(path, encoding="utf-8") as f:
            sources[path[len(ROOT) + 1:]] = f.read()


def as_key_pattern(literal):
    """代码里的字面量 → 能对上词条的正则：插值对一个占位符，% 在词条里可能写成 %%。"""
    pieces = re.split(f"({INTERPOLATION})", literal)
    pattern = ""
    for piece in pieces:
        if re.fullmatch(INTERPOLATION, piece):
            pattern += PLACEHOLDER
        else:
            text = piece.replace("\\n", "\n").replace('\\"', '"')
            pattern += re.escape(text).replace("%", "%%?")
    return pattern


def as_source_pattern(key):
    """文字表里的词条 → 能在代码里找到它的正则。"""
    pattern = ""
    for piece in re.split(f"({PLACEHOLDER})", key):
        if re.fullmatch(PLACEHOLDER, piece):
            pattern += f"(?:{INTERPOLATION}|{PLACEHOLDER})"
        else:
            text = piece.replace("%%", "%")
            pattern += re.escape(text).replace("\\\n", r"\\n").replace('"', r'\\?"').replace("%", "%%?")
    return pattern


# 1. 代码里的字，文字表里都有。
for path, text in sorted(sources.items()):
    for number, line in enumerate(text.split("\n"), 1):
        stripped = line.strip()
        if stripped.startswith("//") or NOT_INTERFACE.search(line):
            continue
        code = re.sub(r'\s//[^"]*$', "", line)
        for match in LITERAL.finditer(code):
            literal = match.group(1)
            if not CJK.search(re.sub(INTERPOLATION, "", literal)):
                continue
            pattern = re.compile(as_key_pattern(literal))
            if not any(pattern.fullmatch(key) for key in keys):
                problems.append(f"文字表里没有：{path}:{number}: \"{literal}\"")

# 2. 文字表里的词条，代码里还有人用。Info.plist 的键是系统读的，不查。
everything = "\n".join(sources.values())
for name in ("Localizable", "AppShortcuts"):
    for key in sorted(catalogs[name]):
        if WORDS.search(key) and not re.search(as_source_pattern(key), everything):
            problems.append(f"没有人用了，从 {name}.xcstrings 删掉：\"{key}\"")

# 3. 英文、日文都翻了。
for name, strings in catalogs.items():
    for key, entry in sorted(strings.items()):
        if not WORDS.search(key) or key in NOT_SHOWN:
            continue
        for language in ("en", "ja"):
            found = units(entry.get("localizations", {}).get(language, {}))
            if not found or any(not value for _, value in found):
                problems.append(f"{name}.xcstrings 缺 {language}：\"{key}\"")
            elif any(state != "translated" for state, _ in found):
                problems.append(f"{name}.xcstrings 的 {language} 还没标成 translated：\"{key}\"")

if problems:
    print("✘ 界面文字和文字表对不上（CLAUDE.md“文字和多语言”）")
    for problem in problems:
        print("    " + problem[:220])
    sys.exit(1)
