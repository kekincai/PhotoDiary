#!/bin/sh
# 生成 App 图标、Watch 图标、docs/screenshots/icon.png、启动屏的印和快捷操作的印。
#   Tools/AppIcon/generate.sh                 只生成
#   Tools/AppIcon/generate.sh --preview <目录>  另外输出样张（图标、印）
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# SealKit 和 App 里一样单独成模块（静态库），脚本 import 它。
swiftc -O -wmo -parse-as-library -module-name SealKit -emit-module -emit-module-path "$tmp/SealKit.swiftmodule" \
    -emit-library -static -o "$tmp/libSealKit.a" SealKit/*.swift
swiftc -O -parse-as-library -I "$tmp" -L "$tmp" -lSealKit Tools/AppIcon/make-icon.swift -o "$tmp/make-icon"
"$tmp/make-icon" "$@"
