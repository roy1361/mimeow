#!/bin/zsh
# Builds MiMeow.app from cat.html and main.swift
set -e
cd "${0:A:h}"
APP=build/MiMeow.app
rm -rf build; mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp Info.plist $APP/Contents/; cp ../cat.html $APP/Contents/Resources/
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 main.swift settings.swift -o $APP/Contents/MacOS/MiMeow
$APP/Contents/MacOS/MiMeow --icon "$PWD/build/icon.png"
SET=build/MiMeow.iconset; mkdir $SET
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon.png --out $SET/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) build/icon.png --out $SET/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns $SET -o $APP/Contents/Resources/MiMeow.icns
codesign --force --sign - $APP
echo "Built $PWD/$APP"
