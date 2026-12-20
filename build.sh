set -e
A=work/微信消息提醒.app
mkdir -p "$A/Contents/MacOS"
cp Info.plist "$A/Contents/Info.plist"
mkdir -p work/AppIcon.iconset "$A/Contents/Resources"
swiftc -module-cache-path work/cache -parse-as-library -D ICON_BUILD Icon.swift -o work/iconbuild
work/iconbuild
iconutil -c icns work/AppIcon.iconset -o "$A/Contents/Resources/AppIcon.icns"
swiftc -module-cache-path work/cache main.swift Icon.swift -o "$A/Contents/MacOS/微信消息提醒"
plutil -replace CFBundleVersion -string 13 "$A/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string 2.2 "$A/Contents/Info.plist"
codesign --force --sign "${SIGN_ID:--}" "$A"
codesign --verify "$A"
"$A/Contents/MacOS/微信消息提醒" --test
