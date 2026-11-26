# FreeKiosk for iOS

iPhone and iPad version of [FreeKiosk](https://github.com/RushB-fr/freekiosk): it shows one web
page full screen and keeps visitors on it. Dashboards, digital signage, check-in forms, menus,
information points. Native Swift and SwiftUI, no third-party dependency.

## Status

Version 1.0 is a standalone kiosk: everything is configured on the device. The link to
[FreeKiosk Cloud](https://cloud.freekiosk.app) (remote management) is not built yet.
This is the app we ship, published as-is because it may be useful to others. It solves our use
case, not every kiosk use case: read the code before relying on it, and adapt it to your context.
Issues and pull requests are welcome; we make no promise about response time.

## Features

- Full-screen `WKWebView`, no browser bar, screen kept on
- Settings behind a PIN (PBKDF2, stored in the Keychain), opened with a secret 5-tap gesture
- Guided Access status and setup guide (iOS does not let an app lock an unsupervised device by itself)
- Automatic reload on error, return to the start page after inactivity
- URL rotation and scheduled pages, URL filter (allow list or block list)
- Screensaver (dimmed screen or clock page), orientation lock
- HTTP authentication and trusted self-signed certificates for local servers
- Session reset for shared tablets
- Backup and restore, in the same file format as FreeKiosk for Android
- English and French

## Build

Requirements: a Mac with Xcode 26 and [Homebrew](https://brew.sh).

```bash
git clone https://github.com/RushB-fr/freekiosk-ios.git
cd freekiosk-ios
make setup      # installs XcodeGen
make open       # generates FreeKiosk.xcodeproj from project.yml and opens Xcode
```

The Xcode project is generated from `project.yml` and not committed. To run on your own device,
set `DEVELOPMENT_TEAM` in `project.yml` to your Apple Developer Team ID and change the bundle ID.
Details: [docs/development.md](docs/development.md).

## Tests

```bash
make test                               # unit and UI tests on the default simulator
make test SIMULATOR="iPad Pro 11-inch (M5)"
```

The UI tests serve their own pages (`FreeKioskUITests/TestServer.swift`), no network needed.

## Related repositories

| Repo | Role |
|---|---|
| [`freekiosk`](https://github.com/RushB-fr/freekiosk) | Android app |
| [freekiosk.app](https://freekiosk.app) | Website, [support](https://freekiosk.app/support/) and [privacy policy](https://freekiosk.app/privacy/) |

## License

[MIT](LICENSE), © RushB.

## Development

This project is developed with AI assistance (Claude Code).
All changes are reviewed by a human before release.
