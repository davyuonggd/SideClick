#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROJECT_PATH="${PROJECT_ROOT}/SideClick.xcodeproj"
SCHEME="SideClick"
ENTITLEMENTS_PATH="${PROJECT_ROOT}/Resources/SideClick.entitlements"
LOCAL_XCCONFIG="${PROJECT_ROOT}/Config/LocalSigning.xcconfig"
RELEASE_DIR="${PROJECT_ROOT}/build/release"
ARCHIVE_PATH="${RELEASE_DIR}/SideClick.xcarchive"
APP_PATH="${RELEASE_DIR}/SideClick.app"
DMG_STAGING_DIR="${RELEASE_DIR}/dmg-staging"

SKIP_NOTARIZE=0
ALLOW_LOCAL_ID=0

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Builds a Universal (arm64 + x86_64) Release archive of SideClick with Hardened
Runtime, creates a signed .dmg, and (unless skipped) submits it to Apple
Notarization, staples the ticket, and verifies Gatekeeper assessment.

Options:
  --skip-notarize    Skip xcrun notarytool submit, stapler, and spctl checks
  --allow-local-id   Allow placeholder bundle ID (com.local.SideClick)
  -h, --help         Show this help message

Environment variables (override Config/LocalSigning.xcconfig):
  SIDECLICK_BUNDLE_ID          Reverse-DNS bundle ID (e.g. com.example.SideClick)
  SIDECLICK_DEVELOPMENT_TEAM   10-character Apple Developer Team ID
  SIDECLICK_SIGN_IDENTITY      Signing identity (default: auto-detect Developer ID Application)
  SIDECLICK_NOTARY_PROFILE     Keychain profile name for xcrun notarytool
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --skip-notarize)
            SKIP_NOTARIZE=1
            shift
            ;;
        --allow-local-id)
            ALLOW_LOCAL_ID=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
    esac
done

read_xcconfig_value() {
    local key="$1"
    local file="$2"
    [[ -f "${file}" ]] || return 0
    local raw
    raw="$(grep -E "^[[:space:]]*${key}[[:space:]]*=" "${file}" | tail -n 1 || true)"
    [[ -n "${raw}" ]] || return 0
    raw="${raw#*=}"
    # Trim leading/trailing whitespace
    raw="$(printf '%s' "${raw}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    printf '%s' "${raw}"
}

CFG_BUNDLE_ID="$(read_xcconfig_value "SIDECLICK_BUNDLE_IDENTIFIER" "${LOCAL_XCCONFIG}")"
CFG_TEAM_ID="$(read_xcconfig_value "SIDECLICK_DEVELOPMENT_TEAM" "${LOCAL_XCCONFIG}")"
CFG_SIGN_IDENTITY="$(read_xcconfig_value "SIDECLICK_SIGN_IDENTITY" "${LOCAL_XCCONFIG}")"

BUNDLE_ID="${SIDECLICK_BUNDLE_ID:-${CFG_BUNDLE_ID:-com.local.SideClick}}"
TEAM_ID="${SIDECLICK_DEVELOPMENT_TEAM:-${CFG_TEAM_ID:-}}"
SIGN_IDENTITY="${SIDECLICK_SIGN_IDENTITY:-${CFG_SIGN_IDENTITY:-}}"
NOTARY_PROFILE="${SIDECLICK_NOTARY_PROFILE:-}"

if [[ "${BUNDLE_ID}" == "com.local.SideClick" && "${ALLOW_LOCAL_ID}" -ne 1 ]]; then
    echo "Error: Bundle ID is still placeholder 'com.local.SideClick'." >&2
    echo "Set SIDECLICK_BUNDLE_IDENTIFIER in Config/LocalSigning.xcconfig or SIDECLICK_BUNDLE_ID env var," >&2
    echo "or pass --allow-local-id for a local dry run." >&2
    exit 1
fi

if [[ -z "${SIGN_IDENTITY}" || "${SIGN_IDENTITY}" == "Developer ID Application" ]]; then
    DETECTED_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
        | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' \
        | head -n 1 || true)"
    if [[ -n "${DETECTED_IDENTITY}" ]]; then
        SIGN_IDENTITY="${DETECTED_IDENTITY}"
    elif [[ -z "${SIGN_IDENTITY}" ]]; then
        echo "Error: No 'Developer ID Application' certificate found in keychain." >&2
        echo "Install your Developer ID Application certificate or specify SIDECLICK_SIGN_IDENTITY." >&2
        exit 1
    fi
fi

IS_DEVELOPER_ID=0
if [[ "${SIGN_IDENTITY}" == "Developer ID Application"* ]]; then
    IS_DEVELOPER_ID=1
fi

if [[ "${IS_DEVELOPER_ID}" -eq 1 ]]; then
    RELEASE_SIGN_FLAGS="--timestamp"
else
    RELEASE_SIGN_FLAGS="--timestamp=none"
fi

if [[ "${SKIP_NOTARIZE}" -eq 0 && -z "${NOTARY_PROFILE}" ]]; then
    echo "Error: SIDECLICK_NOTARY_PROFILE is required unless --skip-notarize is passed." >&2
    echo "Create one with: xcrun notarytool store-credentials <profile> --apple-id <id> --team-id <team> --password <app-specific-password>" >&2
    exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${PROJECT_ROOT}/Resources/Info.plist")"
DMG_PATH="${RELEASE_DIR}/SideClick-${VERSION}.dmg"

echo "Preparing Universal Release build for SideClick ${VERSION}"
echo "  Bundle ID:       ${BUNDLE_ID}"
echo "  Team ID:         ${TEAM_ID:-<none>}"
echo "  Sign Identity:   ${SIGN_IDENTITY}"
echo "  Hardened Runtime: enabled"
echo "  Notarization:    $( [[ "${SKIP_NOTARIZE}" -eq 1 ]] && echo "skipped" || echo "profile '${NOTARY_PROFILE}'" )"
echo ""

rm -rf "${RELEASE_DIR}"
mkdir -p "${RELEASE_DIR}"

echo "Archiving ${SCHEME} (arm64 + x86_64)..."
xcodebuild archive \
    -project "${PROJECT_PATH}" \
    -scheme "${SCHEME}" \
    -configuration Release \
    -archivePath "${ARCHIVE_PATH}" \
    ARCHS="arm64 x86_64" \
    ONLY_ACTIVE_ARCH=NO \
    ENABLE_HARDENED_RUNTIME=YES \
    CODE_SIGN_ENTITLEMENTS="${ENTITLEMENTS_PATH}" \
    SIDECLICK_BUNDLE_IDENTIFIER="${BUNDLE_ID}" \
    SIDECLICK_DEVELOPMENT_TEAM="${TEAM_ID}" \
    SIDECLICK_SIGN_IDENTITY="${SIGN_IDENTITY}" \
    SIDECLICK_RELEASE_CODE_SIGN_FLAGS="${RELEASE_SIGN_FLAGS}"

ARCHIVED_APP="${ARCHIVE_PATH}/Products/Applications/SideClick.app"
if [[ ! -d "${ARCHIVED_APP}" ]]; then
    echo "Error: Expected archived app not found at ${ARCHIVED_APP}" >&2
    exit 1
fi

ditto "${ARCHIVED_APP}" "${APP_PATH}"

BINARY_PATH="${APP_PATH}/Contents/MacOS/SideClickApp"
echo ""
echo "Verifying architectures..."
ARCH_INFO="$(lipo -info "${BINARY_PATH}")"
echo "  ${ARCH_INFO}"
if [[ "${ARCH_INFO}" != *"arm64"* || "${ARCH_INFO}" != *"x86_64"* ]]; then
    echo "Error: Built binary is not Universal (arm64 + x86_64)." >&2
    exit 1
fi

echo ""
echo "Verifying app signature and Hardened Runtime..."
codesign --verify --deep --strict --verbose=2 "${APP_PATH}"
CODESIGN_DETAILS="$(codesign -dvv "${APP_PATH}" 2>&1)"
echo "${CODESIGN_DETAILS}"
if [[ "${CODESIGN_DETAILS}" != *"flags="* || "${CODESIGN_DETAILS}" != *"runtime"* ]]; then
    echo "Error: SideClick.app is missing the Hardened Runtime flag." >&2
    exit 1
fi

echo ""
echo "Creating signed disk image at ${DMG_PATH}..."
mkdir -p "${DMG_STAGING_DIR}"
ditto "${APP_PATH}" "${DMG_STAGING_DIR}/SideClick.app"
ln -s /Applications "${DMG_STAGING_DIR}/Applications"

hdiutil create \
    -volname "SideClick" \
    -srcfolder "${DMG_STAGING_DIR}" \
    -ov \
    -format UDZO \
    "${DMG_PATH}"

rm -rf "${DMG_STAGING_DIR}"

DMG_SIGN_ARGS=(--force --sign "${SIGN_IDENTITY}")
if [[ "${IS_DEVELOPER_ID}" -eq 1 ]]; then
    DMG_SIGN_ARGS+=(--timestamp)
else
    DMG_SIGN_ARGS+=(--timestamp=none)
fi
codesign "${DMG_SIGN_ARGS[@]}" "${DMG_PATH}"
codesign --verify --verbose=2 "${DMG_PATH}"

if [[ "${SKIP_NOTARIZE}" -eq 1 ]]; then
    echo ""
    echo "Done (notarization skipped)!"
    echo "  App: ${APP_PATH}"
    echo "  DMG: ${DMG_PATH}"
    exit 0
fi

echo ""
echo "Submitting ${DMG_PATH} to Apple Notarization..."
xcrun notarytool submit "${DMG_PATH}" \
    --keychain-profile "${NOTARY_PROFILE}" \
    --wait

echo ""
echo "Stapling notarization ticket..."
xcrun stapler staple "${DMG_PATH}"
xcrun stapler validate "${DMG_PATH}"

echo ""
echo "Checking Gatekeeper assessment..."
spctl --assess --type open --context context:primary-signature --verbose=2 "${DMG_PATH}"

echo ""
echo "Done! Notarized release ready:"
echo "  App: ${APP_PATH}"
echo "  DMG: ${DMG_PATH}"
