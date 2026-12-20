#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
failed=0
assets="$root/Resources/Assets.xcassets"
check_icon() {
    icon=$1
    expected_alpha=$2
    path="$assets/$icon"
    alpha=$(sips -g hasAlpha "$path" 2>/dev/null | awk '/hasAlpha/ { print $2 }')
    width=$(sips -g pixelWidth "$path" 2>/dev/null | awk '/pixelWidth/ { print $2 }')
    height=$(sips -g pixelHeight "$path" 2>/dev/null | awk '/pixelHeight/ { print $2 }')
    if [ "$alpha" != "$expected_alpha" ] || [ "$width" != "1024" ] || [ "$height" != "1024" ]; then
        echo "ERROR: $icon needs 1024x1024, alpha=$expected_alpha (size=${width}x${height}, hasAlpha=$alpha)" >&2
        failed=1
    else
        echo "OK: $icon is 1024x1024 with alpha=$alpha"
    fi
}
for appearance in light dark; do
    check_icon "AppIcon.appiconset/$appearance.png" no
    check_icon "AppIcon-Tide.appiconset/$appearance.png" no
done
for name in AppIcon-Dolphin AppIcon-Green; do
    check_icon "$name.appiconset/icon.png" no
done
for name in AppIcon-Purple AppIcon-Mono; do
    check_icon "$name.appiconset/icon.png" yes
done
if ! cmp -s "$root/icon.png" "$assets/AppIcon.appiconset/light.png"; then
    echo "ERROR: Feather icon.png must match the public light app icon." >&2
    failed=1
fi
exit "$failed"
