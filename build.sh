set -e
A=work/微信消息提醒.app
mkdir -p "$A/Contents/MacOS"
cp Info.plist "$A/Contents/Info.plist"
swiftc -module-cache-path work/cache main.swift -o "$A/Contents/MacOS/微信消息提醒"
plutil -replace CFBundleVersion -string 10 "$A/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string 1.9 "$A/Contents/Info.plist"
codesign --force --sign - "$A"
codesign --verify "$A"
"$A/Contents/MacOS/微信消息提醒" --test
