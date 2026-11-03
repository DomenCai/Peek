#!/bin/zsh
# 编译 Release 版 Peek 并安装到 /Applications。
set -euo pipefail

cd "$(dirname "$0")/.."
app=/Applications/Peek.app

xcodegen generate --quiet
xcodebuild -project Peek.xcodeproj -scheme Peek -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build -quiet build

# 运行中的旧版本会占用 bundle，先退出（自动保存会在退出时写盘）。
osascript -e 'quit app id "dev.domencai.Peek"' 2>/dev/null || true
while pgrep -xq Peek; do sleep 0.2; done

rm -rf "$app"
ditto build/Build/Products/Release/Peek.app "$app"
# 刷新 LaunchServices 登记，让 Finder 的「打开方式」和图标立即更新。
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app"

echo "已安装到 $app"
