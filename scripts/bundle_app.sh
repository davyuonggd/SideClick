#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
APP_BUNDLE="${PROJECT_ROOT}/build/SideClick.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

cd "${PROJECT_ROOT}"

echo "Building SideClickApp (release)..."
swift build -c release

echo "Assembling ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp ".build/release/SideClickApp" "${MACOS_DIR}/SideClickApp"
chmod +x "${MACOS_DIR}/SideClickApp"
cp "Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
if [[ -f "Resources/AppIcon.icns" ]]; then
    cp "Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
else
    echo "Error: Resources/AppIcon.icns not found. Run scripts/generate_icon.swift and rebuild the iconset." >&2
    exit 1
fi

echo "Signing SideClick.app..."
codesign --force --deep --sign - --identifier com.local.SideClick "${APP_BUNDLE}"

echo "Verifying signature..."
codesign --verify --verbose=2 "${APP_BUNDLE}"

echo ""
echo "Done! App bundle created at:"
echo "  ${APP_BUNDLE}"
echo ""
echo "To launch:"
echo "  open \"${APP_BUNDLE}\""
echo "To install into Applications:"
echo "  cp -R \"${APP_BUNDLE}\" /Applications/"
