#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
APP_BUNDLE="${PROJECT_ROOT}/build/SideClick.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

BUNDLE_ID="${SIDECLICK_BUNDLE_ID:-com.local.SideClick}"
SIGN_IDENTITY="${SIDECLICK_SIGN_IDENTITY:-SideClick Local Dev}"
ENTITLEMENTS_PATH="${PROJECT_ROOT}/Resources/SideClick.entitlements"
OPENSSL_BIN="/usr/bin/openssl"

ensure_signing_identity() {
    local login_keychain
    login_keychain="$(security default-keychain -d user | sed -E 's/^[[:space:]]*"([^"]*)".*/\1/')"

    if security find-identity -v -p codesigning "${login_keychain}" | grep -Fq "\"${SIGN_IDENTITY}\""; then
        echo "Reusing valid signing identity '${SIGN_IDENTITY}'."
        return 0
    fi

    local tmp_dir
    tmp_dir="$(mktemp -d)"
    trap "rm -rf '${tmp_dir}'" RETURN

    if security find-identity -p codesigning "${login_keychain}" | grep -Fq "\"${SIGN_IDENTITY}\""; then
        echo "Certificate '${SIGN_IDENTITY}' exists in keychain but is not yet trusted for code signing."
        echo "Requesting Code Signing trust (you may be prompted for Touch ID or your login password)..."
        security find-certificate -c "${SIGN_IDENTITY}" -p "${login_keychain}" > "${tmp_dir}/cert.pem"
        security add-trusted-cert -r trustRoot -p codeSign -k "${login_keychain}" "${tmp_dir}/cert.pem"
    else
        echo "Creating local self-signed code signing certificate '${SIGN_IDENTITY}'..."
        cat > "${tmp_dir}/openssl.cnf" <<EOF
[req]
distinguished_name = req_dn
x509_extensions = v3_codesign
prompt = no

[req_dn]
CN = ${SIGN_IDENTITY}

[v3_codesign]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF

        "${OPENSSL_BIN}" req -x509 -newkey rsa:2048 -nodes \
            -keyout "${tmp_dir}/cert.key" \
            -out "${tmp_dir}/cert.pem" \
            -days 3650 \
            -config "${tmp_dir}/openssl.cnf" \
            -extensions v3_codesign

        local p12_pass
        p12_pass="$("${OPENSSL_BIN}" rand -hex 16)"

        "${OPENSSL_BIN}" pkcs12 -export \
            -inkey "${tmp_dir}/cert.key" \
            -in "${tmp_dir}/cert.pem" \
            -passout "pass:${p12_pass}" \
            -out "${tmp_dir}/cert.p12"

        security import "${tmp_dir}/cert.p12" \
            -k "${login_keychain}" \
            -f pkcs12 \
            -P "${p12_pass}" \
            -T /usr/bin/codesign \
            -T /usr/bin/security

        echo "Trusting '${SIGN_IDENTITY}' for Code Signing (you may be prompted for Touch ID or your login password)..."
        security add-trusted-cert -r trustRoot -p codeSign -k "${login_keychain}" "${tmp_dir}/cert.pem"
    fi

    if ! security find-identity -v -p codesigning "${login_keychain}" | grep -Fq "\"${SIGN_IDENTITY}\""; then
        echo "Error: Signing identity '${SIGN_IDENTITY}' is not trusted for Code Signing." >&2
        echo "Open Keychain Access, inspect '${SIGN_IDENTITY}', expand Trust, and set Code Signing to Always Trust." >&2
        exit 1
    fi
}

cd "${PROJECT_ROOT}"

echo "Building SideClickApp (release)..."
swift build -c release

echo "Assembling ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp ".build/release/SideClickApp" "${MACOS_DIR}/SideClickApp"
chmod +x "${MACOS_DIR}/SideClickApp"
cp "Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ${BUNDLE_ID}" "${CONTENTS_DIR}/Info.plist"
if [[ -f "Resources/AppIcon.icns" ]]; then
    cp "Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
else
    echo "Error: Resources/AppIcon.icns not found. Run scripts/generate_icon.swift and rebuild the iconset." >&2
    exit 1
fi

CODESIGN_ARGS=(
    --force
    --deep
    --options runtime
    --entitlements "${ENTITLEMENTS_PATH}"
    --sign "${SIGN_IDENTITY}"
    --identifier "${BUNDLE_ID}"
)

if [[ "${SIGN_IDENTITY}" == "Developer ID Application"* ]]; then
    CODESIGN_ARGS+=(--timestamp)
else
    ensure_signing_identity
    CODESIGN_ARGS+=(--timestamp=none)
fi

echo "Signing SideClick.app with '${SIGN_IDENTITY}' (bundle ID: ${BUNDLE_ID})..."
codesign "${CODESIGN_ARGS[@]}" "${APP_BUNDLE}"

echo "Verifying signature..."
codesign --verify --verbose=2 "${APP_BUNDLE}"
echo "Designated requirement:"
codesign -d -r - "${APP_BUNDLE}"

echo ""
echo "Done! App bundle created at:"
echo "  ${APP_BUNDLE}"
echo ""
echo "To launch:"
echo "  open \"${APP_BUNDLE}\""
echo "To install into Applications:"
echo "  cp -R \"${APP_BUNDLE}\" /Applications/"
