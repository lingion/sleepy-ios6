#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

rm -rf build/Payload
mkdir -p build/Payload/Sleepy.app

ICON_SRC="/Users/lingion_k/sleepy-ios-repos/sleepy-ios/Sleepy/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
if [[ -f "$ICON_SRC" ]]; then
    for pair in "Icon-60.png:60" "Icon-60@2x.png:120" "Icon-76.png:76" "Icon-76@2x.png:152"; do
        name="${pair%%:*}"
        sz="${pair##*:}"
        sips -z "$sz" "$sz" "$ICON_SRC" --out "resources/$name" >/dev/null
    done
fi

SRCS=(src/*.m src/*/*.m)
INCS=(-Isrc -Isrc/model -Isrc/db -Isrc/util -Isrc/parser -Isrc/service -Isrc/ui)
FLAGS=(-fno-objc-arc -mios-version-min=6.0 -Wall -Wno-deprecated-declarations -O2)
FRAMEWORKS=(-framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore -framework EventKit -lsqlite3)

# 新版 Xcode 自带的 SDK 已去掉 armv7, 可用 IOS_SDK_PATH 指定仍含 armv7 的旧版 SDK;
# EXTRA_LDFLAGS 传额外的链接参数 (空格分隔)。两者都不设时沿用当前 Xcode 的默认值。
SDK="${IOS_SDK_PATH:-$(xcrun -sdk iphoneos --show-sdk-path)}"
xcrun -sdk iphoneos clang -isysroot "$SDK" "${FLAGS[@]}" "${INCS[@]}" -arch armv7 ${=EXTRA_LDFLAGS:-} "${FRAMEWORKS[@]}" "${SRCS[@]}" -o build/Payload/Sleepy.app/Sleepy

cp resources/Info.plist build/Payload/Sleepy.app/Info.plist
cp resources/*.png build/Payload/Sleepy.app/ 2>/dev/null || true
for lp in resources/*.lproj; do
    [[ -d "$lp" ]] || continue
    rm -rf "build/Payload/Sleepy.app/$(basename "$lp")"
    cp -R "$lp" "build/Payload/Sleepy.app/"
done
plutil -convert binary1 build/Payload/Sleepy.app/Info.plist

if command -v ldid >/dev/null 2>&1; then
    ldid -S build/Payload/Sleepy.app/Sleepy
fi

(cd build && zip -qry Sleepy-iOS6-unsigned.ipa Payload)
echo "Built: $ROOT/build/Sleepy-iOS6-unsigned.ipa"
