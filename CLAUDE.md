# CLAUDE.md - freekiosk-ios

iOS / iPadOS version of FreeKiosk: a full-screen web kiosk managed from FreeKiosk Cloud.
Version 1.0 is standalone; version 1.1 adds the FreeKiosk Cloud link. Work is tracked in GitHub
issues, one milestone per phase. The repository is public: nothing internal goes in it.

## Stack

- Swift + SwiftUI, `WKWebView` wrapped with `UIViewRepresentable`. No third-party dependency.
- Deployment target iOS 16, universal (iPhone + iPad).
- The Xcode project is **generated** by [XcodeGen](https://github.com/yonaskolb/XcodeGen) from
  `project.yml` and is not committed. Edit `project.yml`, never the `.xcodeproj`.

## Commands

```bash
make setup      # once per Mac: installs XcodeGen
make open       # regenerate the project from project.yml and open Xcode
make test       # unit and UI tests on a simulator
```

Full Mac setup (signing, running on a device): [`docs/development.md`](docs/development.md).

There is no CI (no GitHub Actions): build and test on a Mac, locally. Every change goes through a PR; run the unit and UI tests on an iPhone **and** an iPad
simulator first, one run at a time (concurrent runs overload the Mac and make UI tests flaky).
UI strings are localized (`Localizable.xcstrings`) in the 9 Android languages: reuse the
Android `locales/*.json` translation when the English text is the same.

## Layout

| Path | Content |
|---|---|
| `FreeKiosk/App/` | App entry point, root view, settings storage |
| `FreeKiosk/Kiosk/` | The kiosk web view, loading/error screens, injected scripts, URL filter, planner and rotation, inactivity, screensaver |
| `FreeKiosk/Security/` | Admin PIN (PBKDF2, Keychain), secret tap gesture, PIN screen, Guided Access, trusted certificates |
| `FreeKiosk/Settings/` | Settings screen (tabs and cards, as on Android), backup and restore in the Android file format |
| `FreeKiosk/Setup/` | First-launch setup |
| `FreeKiosk/Theme/` | Design tokens (colours, type, spacing) and shared components |
| `FreeKioskTests/` | Unit tests (XCTest) |
| `FreeKioskUITests/` | End-to-end UI tests (XCUITest) against their own HTTP server (`TestServer`) |
| `tools/draw_logo.swift` | Redraws the logo as vector shapes for the app icon |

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
- **Secrets** (App Store Connect API key, certificates) live in the team password manager,
  never in the repo.
- Code, comments, commits, issues and PRs in English.
