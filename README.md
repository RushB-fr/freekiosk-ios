<div align="center">
  <h1>FreeKiosk for iOS</h1>
  <p><strong>Free open-source iPad and iPhone kiosk app: kiosk mode for web pages, dashboards and digital signage</strong></p>

  <p>
    <a href="https://freekiosk.app">Website</a> •
    <a href="#-install">Installation</a> •
    <a href="https://freekiosk.app/support/">Support</a> •
    <a href="#-key-capabilities">Features</a>
  </p>

  <p>
    <img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT">
    <img src="https://img.shields.io/badge/iOS%20%2F%20iPadOS-16%2B-black.svg" alt="iOS and iPadOS 16+">
    <img src="https://img.shields.io/badge/Swift-SwiftUI-F05138.svg" alt="Swift and SwiftUI">
    <img src="https://img.shields.io/badge/Dependencies-none-brightgreen.svg" alt="No third-party dependency">
  </p>

  <p><strong>A <a href="https://rushb.fr">Rushb</a> Project</strong></p>
</div>

FreeKiosk for iOS turns an iPad or an iPhone into a web kiosk: one page full screen, visitors kept
on it, settings behind a PIN. Lobby check-in, menus, information points, Home Assistant or Grafana
dashboards, digital signage: anything that is a web page.

It is the iOS app of [FreeKiosk](https://github.com/RushB-fr/freekiosk), the open-source kiosk app
for Android tablets, with the same settings, the same backup file format and the same optional
[FreeKiosk Cloud](https://freekiosk.app/cloud/) dashboard to manage a mixed fleet of Android and
iOS devices. Setup guide: [iPad kiosk mode](https://freekiosk.app/ipad-kiosk-mode/).

<p align="center">
  <a href="https://apps.apple.com/app/id6839524365"><img src="https://img.shields.io/badge/App%20Store-Download-0D96F6?logo=appstore&logoColor=white" alt="Download on the App Store"></a>
</p>

<p align="center">
  <img src="docs/screenshots/any-web-page-full-screen.jpg" alt="FreeKiosk showing a web page full screen on an iPad (demo page)" width="49%">
  <img src="docs/screenshots/settings-behind-a-pin.jpg" alt="FreeKiosk Security settings on an iPad (demo)" width="49%">
</p>

### Why teams choose it

- ✅ Free and MIT licensed
- ✅ Native Swift and SwiftUI, no third-party dependency
- ✅ Settings behind a PIN, opened with a secret tap gesture
- ✅ Guided Access status and step-by-step setup to lock the device on the app
- ✅ Same settings and backup file format as FreeKiosk for Android
- ✅ Privacy-first: no account, no analytics, nothing sent anywhere unless you enroll the device in FreeKiosk Cloud
- ✅ Optional remote management from FreeKiosk Cloud, alongside Android devices
- ✅ 9 languages, the same as FreeKiosk for Android

## ✨ Key capabilities

| Area | What you get |
|---|---|
| Web kiosk | Full-screen `WKWebView`, no browser bar, screen kept on, zoom, custom user agent |
| Admin access | PIN (PBKDF2, stored in the Keychain), secret tap gesture, lockout after failed attempts |
| Lockdown | Guided Access detection and setup guide; iOS does not let an app lock an unsupervised device by itself |
| Reliability | Automatic reload on error, return to the start page after inactivity |
| Dashboard | A grid of tiles, each opening a page, with a navigation bar and two-finger gestures |
| Scheduling | URL rotation, and scheduled pages by day, time or dates |
| Control | URL filter (allow list or block list), session reset for shared devices, orientation lock |
| Screensaver | Dimmed screen or a clock page |
| Device access | Camera, microphone and location for the page (video calls, code scanning, maps) |
| Local servers | HTTP authentication, trusted self-signed certificates |
| Backup | Export and import the settings, in the FreeKiosk for Android file format; reset all settings |
| Setup QR code | At the first launch, scan a QR code made on [freekiosk.app/setup-qr](https://freekiosk.app/setup-qr/) to set the page, orientation, brightness and PIN in one scan ([format](docs/setup-qr.md)) |
| FreeKiosk Cloud | Optional: enroll with a code or a QR code, then see the device in your fleet, change its settings and send commands (reload, message, screenshot, speech) |

## 📦 Install

1. Install FreeKiosk from the [App Store](https://apps.apple.com/app/id6839524365) on an iPad or an
   iPhone (iOS 16 or later).
2. Enter the page to show, then choose a PIN.
3. To reopen the settings: tap 5 times quickly at the same spot, then enter the PIN.
4. To keep visitors in the app, turn on Guided Access: the Security tab shows each step.

Help and common questions: [freekiosk.app/support](https://freekiosk.app/support/).

## 🛠️ Build from source

Requirements: a Mac with Xcode 27 and [Homebrew](https://brew.sh). The app runs on iOS 16 and later.

```bash
git clone https://github.com/RushB-fr/freekiosk-ios.git
cd freekiosk-ios
make setup      # installs XcodeGen
make open       # generates FreeKiosk.xcodeproj from project.yml and opens Xcode
make test       # unit and UI tests on a simulator
```

The Xcode project is generated from `project.yml` and not committed. To run on your own device, set
`DEVELOPMENT_TEAM` in `project.yml` to your Apple Developer Team ID and change the bundle ID.
Full guide: [docs/development.md](docs/development.md).

## 🗺️ Status and roadmap

- `v1.0.0`: standalone kiosk, everything configured on the device
- `v1.0.1`: proceed-or-cancel dialog for untrusted certificates, and an opt-in accept-all option
- `v1.1.0`: [FreeKiosk Cloud](https://freekiosk.app/cloud/) link (enrollment, remote configuration
  and commands); German, Spanish, Italian, Dutch, Polish, Brazilian Portuguese and Simplified
  Chinese; location for the page; dashboard mode; reset all settings
- `v1.2.0`: setup QR code at the first launch ([format](docs/setup-qr.md)), Cloud enrollment from the
  first-launch screen, a Cloud tab in the settings and a Cloud card on the welcome screen
- `v1.3.0`: FreeKiosk Cloud offered on the first screen, QR scanner as a corner icon (setup code or Cloud
  code), setup QR code format version 2 ([format](docs/setup-qr.md))
- Next: supervised iPads that lock themselves (Autonomous Single App Mode)

This is the app we ship. It solves our use case, not every kiosk use case: read the code before
relying on it, and adapt it to your context. Planned work is tracked in
[GitHub Issues](https://github.com/RushB-fr/freekiosk-ios/issues).

## 🔗 Related

- [FreeKiosk for Android](https://github.com/RushB-fr/freekiosk): the Android app (React Native),
  with Device Owner lockdown, external apps, REST API and MQTT
- [FreeKiosk Cloud](https://freekiosk.app/cloud/): the optional dashboard for Android and iOS fleets
- [freekiosk.app](https://freekiosk.app): website, guides and support

## 🤝 Contributing

Contributions are welcome: open an [issue](https://github.com/RushB-fr/freekiosk-ios/issues) or a
pull request. Run the unit and UI tests on an iPhone and an iPad simulator before opening a pull
request. We make no promise about response time.

This project is developed with AI assistance (Claude Code). All changes are reviewed by a human
before release.

---

## 📄 License

MIT License. See [LICENSE](LICENSE).

<div align="center">
  <p><strong>Made with ❤️ in France by Rushb</strong></p>
  <p>
    <a href="https://freekiosk.app">Website</a> •
    <a href="https://github.com/RushB-fr/freekiosk">FreeKiosk for Android</a> •
    <a href="mailto:support@freekiosk.app">Contact</a>
  </p>
</div>
