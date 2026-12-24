#!/bin/sh
# 生成 App 图标、Watch 图标、docs/screenshots/icon.png 和启动屏的印石。
#   Tools/AppIcon/generate.sh                 只生成
#   Tools/AppIcon/generate.sh --preview <目录>  另外输出样张（印蜕、日期印、印面、压力、印石、图标）
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# 逐像素算印蜕，不开优化要慢几十倍。SealKit 和 App 里一样单独成模块（静态库），别的文件 import 它。
swiftc -O -wmo -parse-as-library -module-name SealKit -emit-module -emit-module-path "$tmp/SealKit.swiftmodule" \
    -emit-library -static -o "$tmp/libSealKit.a" SealKit/*.swift
swiftc -O -parse-as-library -I "$tmp" -L "$tmp" -lSealKit \
    Shared/Design/SealStone.swift Shared/Design/Washi.swift Shared/Design/SealViews.swift \
    Tools/AppIcon/make-icon.swift -o "$tmp/make-icon"
"$tmp/make-icon" "$@"
