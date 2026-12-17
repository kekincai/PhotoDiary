#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -parse-as-library Shared/Design/Mark.swift Tools/AppIcon/make-icon.swift -o "$tmp/make-icon"
"$tmp/make-icon"
