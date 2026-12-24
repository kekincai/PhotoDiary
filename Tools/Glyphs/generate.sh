#!/bin/sh
# 生成 App 里自己画的那套图标：App、Watch、小组件各一份（各自 Assets.xcassets/Glyphs 下的自定义符号），
# 和桌面快捷操作的模板图（PhotoDiary/Assets.xcassets/Shortcuts）。
#   Tools/Glyphs/generate.sh                 只生成
#   Tools/Glyphs/generate.sh --preview <目录>  另外输出样张（浅色、深色、大图、小尺寸）
#   Tools/Glyphs/generate.sh --no-assets --preview <目录>  只出样张，不写资源
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -O Tools/Glyphs/make-glyphs.swift -o "$tmp/make-glyphs"
"$tmp/make-glyphs" "$@"
