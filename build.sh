#!/bin/sh
# Builds TextCrop.app (ad-hoc signed) without Xcode.
set -e
cd "$(dirname "$0")"
# Universal: Apple silicon and Intel.
for arch in arm64 x86_64; do swift build -c release --triple "$arch-apple-macosx13.0"; done
rm -rf TextCrop.app
mkdir -p TextCrop.app/Contents/MacOS TextCrop.app/Contents/Resources
cp AppIcon.icns TextCrop.app/Contents/Resources/
lipo -create -output TextCrop.app/Contents/MacOS/TextCrop \
    .build/arm64-apple-macosx/release/TextCrop .build/x86_64-apple-macosx/release/TextCrop
cat > TextCrop.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.4nand1.textcrop</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleName</key><string>TextCrop</string>
<key>CFBundleExecutable</key><string>TextCrop</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.3.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>

</dict></plist>
PLIST
codesign --force -s - TextCrop.app
echo "Built TextCrop.app"
