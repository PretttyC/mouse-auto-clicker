#!/bin/bash
# 将构建产物打包为可运行的 .app 并打成 zip 安装包
# 组装、签名和校验都在临时目录内完成，结束后自动清理，不在 dist/ 留下解压出的 .app 副本。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="鼠标连点器"
DIST="$ROOT/dist"
ZIP="$DIST/$APP_NAME-macOS.zip"
BIN=""
BUILD_TMP=""
STAGE_DIR=""

cleanup() {
  if [ -n "$BUILD_TMP" ]; then rm -rf "$BUILD_TMP"; fi
  if [ -n "$STAGE_DIR" ]; then rm -rf "$STAGE_DIR"; fi
}
trap cleanup EXIT

if [ "${UNIVERSAL:-0}" = "1" ]; then
  echo "执行 Universal 构建（arm64 + x86_64）..."
  BUILD_TMP="$(mktemp -d "$ROOT/.tmp-build.XXXXXX")"
  swift build -c release --arch arm64 --arch x86_64 --package-path "$ROOT" --scratch-path "$BUILD_TMP"
  BIN="$(find "$BUILD_TMP" -path '*/Products/Release/MouseAutoClicker' -type f | head -1)"
else
  for candidate in \
    "$ROOT/.xcode-build/Build/Products/Release/MouseAutoClicker" \
    "$ROOT/.build/release/MouseAutoClicker" \
    "$ROOT/.build/arm64-apple-macosx/release/MouseAutoClicker"; do
    if [ -f "$candidate" ]; then BIN="$candidate"; break; fi
  done
fi

if [ -z "$BIN" ]; then
  echo "未找到构建产物，执行 swift build -c release ..."
  BUILD_TMP="$(mktemp -d "$ROOT/.tmp-build.XXXXXX")"
  swift build -c release --package-path "$ROOT" --scratch-path "$BUILD_TMP"
  BIN="$(swift build -c release --package-path "$ROOT" --scratch-path "$BUILD_TMP" --show-bin-path)/MouseAutoClicker"
fi

echo "使用可执行文件: $BIN"

STAGE_DIR="$(mktemp -d "$ROOT/.tmp-stage.XXXXXX")"
APP="$STAGE_DIR/$APP_NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MouseAutoClicker"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"
chmod +x "$APP/Contents/MacOS/MouseAutoClicker"

# 可选：通过 SIGN_IDENTITY=... 指定签名证书；未指定时使用 ad-hoc 签名。
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [ -n "$SIGN_IDENTITY" ]; then
  echo "签名身份: $SIGN_IDENTITY"
  codesign --force --deep --sign "$SIGN_IDENTITY" --timestamp=none "$APP"
else
  echo "未指定 SIGN_IDENTITY，使用 ad-hoc 签名"
  codesign --force --deep --sign - --timestamp=none "$APP"
fi
codesign --verify --deep --strict --verbose=2 "$APP"

mkdir -p "$DIST"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

# 解压校验安装包内容无误
CHECK_DIR="$STAGE_DIR/check"
mkdir -p "$CHECK_DIR"
ditto -x -k "$ZIP" "$CHECK_DIR"
codesign --verify --deep --strict --verbose=2 "$CHECK_DIR/$APP_NAME.app"

echo "已生成签名安装包: $ZIP"
echo "临时组装目录已清理"
