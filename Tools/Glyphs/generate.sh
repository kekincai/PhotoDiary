#!/bin/sh
# 生成 App 里自己画的那套图标（Assets.xcassets/Glyphs 下的自定义符号）。
#   Tools/Glyphs/generate.sh                 只生成
#   Tools/Glyphs/generate.sh --preview <目录>  另外输出样张（浅色、深色）
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -O Tools/Glyphs/make-glyphs.swift -o "$tmp/make-glyphs"
"$tmp/make-glyphs" "$@"
