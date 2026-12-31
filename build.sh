#!/bin/bash
# Build GoViet: bộ gõ (universal arm64 + x86_64) + trình cài đặt + file DMG.
# Chạy: ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

VERSION="1.1.0"
BUILD_NUM="2"
MINOS="12.0"
OUT="build"
SDK="$(xcrun --show-sdk-path)"
ARCHS=(arm64)   # Apple Silicon M1 → M5 (thêm x86_64 nếu có Xcode đầy đủ)

echo "==> Dọn thư mục build"
rm -rf "$OUT/ime" "$OUT/installer" "$OUT/icons" "$OUT/dmg" "$OUT"/*.app "$OUT"/*.dmg
mkdir -p "$OUT"

echo "==> Kiểm thử bộ xử lý tiếng Việt"
swiftc -O -swift-version 5 Sources/Engine/VietEngine.swift Sources/IME/MacroTable.swift Tests/run/main.swift -o "$OUT/tests"
"$OUT/tests"

echo "==> Tạo biểu tượng"
swift Tools/make_icons.swift Resources/Art/icon_source.jpg "$OUT/icons" >/dev/null
# Dùng bản AppIcon.icns đã nén sẵn (0,37 MB). Nếu đổi icon_source.jpg thì phải tạo lại tệp này,
# hoặc quay về bản chưa nén: iconutil -c icns "$OUT/icons/AppIcon.iconset" -o "$OUT/icons/AppIcon.icns"
cp Resources/Art/AppIcon.icns "$OUT/icons/AppIcon.icns"
tiffutil -cathidpicheck "$OUT/icons/menu16.png" "$OUT/icons/menu32.png" -out "$OUT/icons/MenuIcon.tiff" >/dev/null

compile() { # $1=tên  $2=thư mục ra  $3...=cờ + file
  local name="$1" dir="$2"; shift 2
  mkdir -p "$dir"
  local bins=()
  for arch in "${ARCHS[@]}"; do
    swiftc -O -swift-version 5 -target "$arch-apple-macos$MINOS" -sdk "$SDK" "$@" -o "$dir/$name-$arch"
    bins+=("$dir/$name-$arch")
  done
  lipo -create "${bins[@]}" -output "$dir/$name"
}

echo "==> Biên dịch bộ gõ (arm64)"
compile GoViet "$OUT/ime" -framework Cocoa -framework InputMethodKit -framework SwiftUI \
  -framework Carbon -framework ServiceManagement \
  Sources/Engine/VietEngine.swift Sources/IME/*.swift

IME_APP="$OUT/GoViet.app"
mkdir -p "$IME_APP/Contents/MacOS" "$IME_APP/Contents/Resources"
cp "$OUT/ime/GoViet" "$IME_APP/Contents/MacOS/GoViet"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUM/" Resources/IME/Info.plist > "$IME_APP/Contents/Info.plist"
printf 'APPL????' > "$IME_APP/Contents/PkgInfo"
cp -R Resources/IME/vi.lproj Resources/IME/en.lproj "$IME_APP/Contents/Resources/"
cp "$OUT/icons/MenuIcon.tiff" "$OUT/icons/AppIcon.icns" "$IME_APP/Contents/Resources/"
codesign --force --options runtime --sign - --timestamp=none "$IME_APP"

echo "==> Biên dịch trình cài đặt (arm64)"
compile GoVietInstaller "$OUT/installer" -parse-as-library -framework SwiftUI -framework Carbon \
  Sources/Installer/InstallerApp.swift

INST_APP="$OUT/Cài đặt GoViet.app"
mkdir -p "$INST_APP/Contents/MacOS" "$INST_APP/Contents/Resources"
cp "$OUT/installer/GoVietInstaller" "$INST_APP/Contents/MacOS/GoVietInstaller"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUM/" Resources/Installer/Info.plist > "$INST_APP/Contents/Info.plist"
printf 'APPL????' > "$INST_APP/Contents/PkgInfo"
cp "$OUT/icons/AppIcon.icns" "$INST_APP/Contents/Resources/"
cp -R "$IME_APP" "$INST_APP/Contents/Resources/GoViet.app"
codesign --force --options runtime --sign - --timestamp=none "$INST_APP"

echo "==> Tạo DMG"
STAGE="$OUT/dmg"
mkdir -p "$STAGE"
cp -R "$INST_APP" "$STAGE/"
cp "HƯỚNG DẪN.txt" "$STAGE/"
DMG="$OUT/GoViet-$VERSION.dmg"
hdiutil create -volname "GoViet $VERSION" -srcfolder "$STAGE" -ov -fs HFS+ -format UDZO "$DMG" >/dev/null

echo "==> Kiến trúc:"
lipo -info "$IME_APP/Contents/MacOS/GoViet"
lipo -info "$INST_APP/Contents/MacOS/GoVietInstaller"
echo "==> Xong: $DMG"
