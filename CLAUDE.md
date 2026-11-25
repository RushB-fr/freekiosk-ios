# CLAUDE.md - freekiosk-ios

iOS / iPadOS version of FreeKiosk: a full-screen web kiosk managed from FreeKiosk Cloud.
Scope, iOS limits and phase plan: [`docs/feasibility.md`](docs/feasibility.md). Work is tracked
in GitHub issues, one milestone per phase.

## Stack

- Swift + SwiftUI, `WKWebView` wrapped with `UIViewRepresentable`. No third-party dependency.
- Deployment target iOS 16, universal (iPhone + iPad).
- The Xcode project is **generated** by [XcodeGen](https://github.com/yonaskolb/XcodeGen) from
  `project.yml` and is not committed. Edit `project.yml`, never the `.xcodeproj`.

## Commands

```bash
make setup      # once per Mac: installs XcodeGen
make open       # regenerate the project from project.yml and open Xcode
make test       # unit and UI tests on a simulator, like CI
```

Full Mac setup (signing, running on a device): [`docs/development.md`](docs/development.md).

Most of the team works on Windows: CI (`.github/workflows/ci.yml`, macOS runner) is the
compiler. Every change goes through a PR and must pass CI before review.

## Layout

| Path | Content |
|---|---|
| `FreeKiosk/App/` | App entry point, root view, settings storage |
| `FreeKiosk/Kiosk/` | The kiosk web view, its loading and error screens, injected scripts |
| `FreeKiosk/Security/` | Admin PIN (PBKDF2, Keychain), secret tap gesture, PIN screen |
| `FreeKiosk/Settings/` | Settings screen (tabs and cards, as on Android) |
| `FreeKiosk/Setup/` | First-launch setup |
| `FreeKiosk/Theme/` | Design tokens (colours, type, spacing) and shared components |
| `FreeKioskTests/` | Unit tests (XCTest) |
| `FreeKioskUITests/` | End-to-end UI tests (XCUITest): setup, PIN, secret gesture, settings |

## Rules

- **Cloud contract.** The app speaks to the cloud only through the REST API specified in
  `freekiosk-cloud/ANDROID_INTEGRATION.md`. Any contract change is made on both sides in
  lockstep, with that file updated. Additive fields only.
- **Config keys mirror the Android `exportConfig` names** (`general.url`, `display.zoom`...), so
  config sync maps them without translation. Keys the iOS app does not support are round-tripped
  verbatim, never dropped.
- **Same design as the Android app.** `FreeKiosk/Theme/` mirrors `freekiosk/src/theme/`
  (`colors.ts`, `typography.ts`, `spacing.ts`) with the same names and values. Build screens from
  these tokens, never with hard-coded colours or sizes, and copy the Android layout of the
  equivalent screen.
- **Be honest about iOS limits.** A command iOS cannot execute (reboot, volume, APK install)
  returns `status: "error"`, never a fake success. Capabilities sent to the cloud list only what
  works.
- **Secrets** (App Store Connect API key, certificates) live in Vaultwarden and GitHub secrets,
  never in the repo.
- Code, comments, commits, issues and PRs in English.
