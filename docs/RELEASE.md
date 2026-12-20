# Releasing SideClick (Direct Distribution)

SideClick uses global event interception (`CGEventTap`), input synthesis, macOS symbolic hotkey inspection (`com.apple.symbolichotkeys`), and Dock notifications (`CoreDockSendNotification`). Because these require running outside the Mac App Store App Sandbox, SideClick ships via **Direct Distribution** signed with a **Developer ID Application** certificate and **notarized by Apple**.

---

## 1. Prerequisites

1. **Apple Developer Program** membership.
2. **Developer ID Application** certificate installed in your login keychain:
   - In Xcode: **Settings → Accounts → Manage Certificates… → `+` → Developer ID Application**.
3. Your 10-character **Team ID** (visible in [developer.apple.com/account](https://developer.apple.com/account)).
4. A registered reverse-DNS **Bundle Identifier** (e.g. `com.yourdomain.SideClick`).

---

## 2. Configure Local Signing Overrides

Copy the example config to an untracked local file:

```bash
cp Config/LocalSigning.xcconfig.example Config/LocalSigning.xcconfig
```

Edit `Config/LocalSigning.xcconfig` with your values:

```xcconfig
SIDECLICK_BUNDLE_IDENTIFIER = com.yourdomain.SideClick
SIDECLICK_DEVELOPMENT_TEAM = YOURTEAMID
SIDECLICK_SIGN_IDENTITY = Developer ID Application
SIDECLICK_RELEASE_CODE_SIGN_FLAGS = --timestamp
```

`Config/LocalSigning.xcconfig` is listed in `.gitignore`, so your Team ID and bundle ID will not be committed. Without this file, Xcode and `./scripts/bundle_app.sh` continue using the local defaults (`com.local.SideClick` + `"SideClick Local Dev"`).

---

## 3. Store Notarization Credentials (One-Time Setup)

Create an app-specific password at [account.apple.com](https://account.apple.com) (**Sign-In and Security → App-Specific Passwords**), then store it in your keychain:

```bash
xcrun notarytool store-credentials "sideclick-notary" \
    --apple-id "you@example.com" \
    --team-id "YOURTEAMID" \
    --password "xxxx-xxxx-xxxx-xxxx"
```

---

## 4. Build, Sign, Notarize & Package a `.dmg`

Run the automated release script:

```bash
SIDECLICK_NOTARY_PROFILE="sideclick-notary" ./scripts/release_notarize.sh
```

This script:
1. Archives `SideClick` (`Release`, Universal `arm64 + x86_64`) with Hardened Runtime, `Resources/SideClick.entitlements`, and a secure timestamp.
2. Verifies both architectures (`lipo -info`) and strict signature (`codesign --verify --deep --strict`).
3. Packages `build/release/SideClick-<version>.dmg` with an `/Applications` symlink and signs the `.dmg`.
4. Submits the `.dmg` to `xcrun notarytool`, waits for approval, staples the ticket, validates it, and checks Gatekeeper with `spctl`.

### Local Dry Run (No Apple Developer Account Needed)

```bash
SIDECLICK_SIGN_IDENTITY="SideClick Local Dev" ./scripts/release_notarize.sh --skip-notarize --allow-local-id
```

### Optional Environment Overrides

- `SIDECLICK_BUNDLE_ID` — overrides `SIDECLICK_BUNDLE_IDENTIFIER`
- `SIDECLICK_DEVELOPMENT_TEAM` — overrides Team ID
- `SIDECLICK_SIGN_IDENTITY` — overrides certificate name
- `SIDECLICK_NOTARY_PROFILE` — keychain profile for `notarytool`

---

## 5. Alternative: Export via Xcode Organizer

You can also archive and notarize visually in Xcode:
1. Open [SideClick.xcodeproj](../SideClick.xcodeproj).
2. Select the **SideClick** scheme and **Any Mac (Apple Silicon, Intel)** destination.
3. Choose **Product → Archive**.
4. In the Organizer, click **Distribute App → Direct Distribution → Upload**.
5. Wait for notarization to finish in Xcode, then click **Export App** to save the notarized `SideClick.app`.

> **Note on Permissions:** When users install a Developer ID–signed and notarized `SideClick.app` in `/Applications`, they still grant **Accessibility** (required) and **Input Monitoring** (optional) on first run. Because the signature and bundle ID remain stable across updates, macOS preserves those permissions on future upgrades.
