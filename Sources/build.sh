#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$PWD/build/staging"
APP="$ROOT/var/jb/Applications/EncreVinyl.app"
mkdir -p "$APP" "$ROOT/DEBIAN" build/out
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos clang -arch arm64 -isysroot "$SDK" -miphoneos-version-min=15.0 -fobjc-arc -fblocks -O2 -framework UIKit -framework Foundation -framework QuartzCore -framework CoreFoundation -framework CoreGraphics Sources/main.m -o "$APP/EncreVinyl"
cp Sources/Info.plist "$APP/Info.plist"
cp Sources/AppIcon.png "$APP/AppIcon.png"
chmod 755 "$APP/EncreVinyl"
bash Sources/build-widget.sh "$APP"
ldid -SSources/entitlements.plist "$APP/EncreVinyl"
cat > "$ROOT/DEBIAN/control" <<'CONTROL'
Package: com.encreroyale.vinyl
Name: Encre Vinyl
Version: 0.1.0
Architecture: iphoneos-arm64
Description: Local now-playing prototype with WidgetKit extension for rootless iPadOS.
Maintainer: Encre Royale
Section: Applications
CONTROL
cat > "$ROOT/DEBIAN/postinst" <<'POST'
#!/bin/sh
if command -v uicache >/dev/null 2>&1; then
  uicache -p /var/jb/Applications/EncreVinyl.app || true
elif [ -x /var/jb/usr/bin/uicache ]; then
  /var/jb/usr/bin/uicache -p /var/jb/Applications/EncreVinyl.app || true
fi
exit 0
POST
cat > "$ROOT/DEBIAN/prerm" <<'PRE'
#!/bin/sh
if command -v uicache >/dev/null 2>&1; then
  uicache -u /var/jb/Applications/EncreVinyl.app || true
elif [ -x /var/jb/usr/bin/uicache ]; then
  /var/jb/usr/bin/uicache -u /var/jb/Applications/EncreVinyl.app || true
fi
exit 0
PRE
chmod 755 "$ROOT/DEBIAN/postinst" "$ROOT/DEBIAN/prerm"
dpkg-deb --root-owner-group -Zgzip --build "$ROOT" build/out/EncreVinyl_0.1.0_iphoneos-arm64.deb
dpkg-deb -c build/out/*.deb
