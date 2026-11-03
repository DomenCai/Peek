#!/bin/zsh
# 从 design/icon/peek-icon.svg 生成 AppIcon 各尺寸 PNG。改了 SVG 后运行一次。
set -euo pipefail

cd "$(dirname "$0")/.."
out=Peek/Assets.xcassets/AppIcon.appiconset
mkdir -p "$out"

images=()
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    px=$((size * scale))
    name="icon_${size}x${size}@${scale}x.png"
    rsvg-convert -w $px -h $px design/icon/peek-icon.svg -o "$out/$name"
    images+=("{\"idiom\":\"mac\",\"size\":\"${size}x${size}\",\"scale\":\"${scale}x\",\"filename\":\"$name\"}")
  done
done

print -r -- "{\"images\":[${(j:,:)images}],\"info\":{\"author\":\"xcode\",\"version\":1}}" > "$out/Contents.json"
print -r -- '{"info":{"author":"xcode","version":1}}' > Peek/Assets.xcassets/Contents.json
