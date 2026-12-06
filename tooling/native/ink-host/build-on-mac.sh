#!/bin/sh
# Build InkHost on the build Mac and hand back a tarball of the bundle: the board runs the same
# arm64 binaries, and a .app has to be assembled somewhere with codesign and a real plist.
set -e
D=${1:-/tmp/inkhost}
mkdir -p "$D"
cd "$D"
cc -framework Cocoa -o InkHost main.m 2>&1 | grep -E "error:" | head -5
B=InkHost.app/Contents/MacOS
mkdir -p "$B"
cp InkHost "$B/InkHost"
cat > InkHost.app/Contents/Info.plist <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>InkHost</string>
  <key>CFBundleIdentifier</key><string>com.unixnu.inkhost</string>
  <key>CFBundleName</key><string>InkHost</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PL
codesign --force --sign - "$B/InkHost" >/dev/null 2>&1 || echo "codesign refused (the board may still run it)"
tar czf inkhost.tgz InkHost.app
ls -l inkhost.tgz | awk '{print "tarball", $5, $9}'