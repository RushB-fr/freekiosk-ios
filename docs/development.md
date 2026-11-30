# Development on a Mac

## Prerequisites

- Xcode 27 (Mac App Store; the app uses iOS 27 APIs behind availability checks), opened once to accept the license and install the iOS platform
- [Homebrew](https://brew.sh)
- An iPhone or iPad on iOS 16 or later, and an Apple Developer account added in
  Xcode > Settings > Accounts (a free account is enough to run on your own device)

## First run

```bash
git clone https://github.com/RushB-fr/freekiosk-ios.git
cd freekiosk-ios
make setup      # installs XcodeGen
make open       # generates FreeKiosk.xcodeproj and opens it
```

The `.xcodeproj` is generated from `project.yml` and ignored by Git. Never edit project settings
in Xcode: change `project.yml` and run `make generate`, or the change is lost at the next
generation.

### Signing

1. Set `DEVELOPMENT_TEAM` in `project.yml` to your Team ID (developer.apple.com > Account >
   Membership details). It is not a secret. Outside the RushB team, also change the bundle ID
   `com.freekiosk.ios`, which is registered to RushB.
2. `make generate`. Automatic signing registers the bundle ID `com.freekiosk.ios` and the
   device on first run.

### Running on an iPhone or iPad

1. Plug the device in (or pair it over Wi-Fi in Window > Devices and Simulators) and trust the Mac.
2. On the device: Settings > Privacy & Security > **Developer Mode** > on, then restart.
3. In Xcode, pick the device as destination, Cmd+R.
4. First launch: if iOS refuses the app, Settings > General > VPN & Device Management > trust
   the developer certificate.

Development builds installed this way expire after a while (7 days with a free account, longer
with the paid program); reinstall from Xcode when that happens.

## Tests

```bash
make test                               # unit tests on the default simulator
make test SIMULATOR="iPad (A16)"        # another simulator (xcrun simctl list devices)
```

Or Cmd+U in Xcode. There is no CI: run the tests locally, on an iPhone and an iPad simulator,
before opening a pull request.

Guided Access and Autonomous Single App Mode cannot be tested in the Simulator: use a device.

## Current state

Version 1.0: a standalone web kiosk, in the 9 languages of the Android app. First launch asks for the URL and a PIN,
then explains how to get back to the settings (tap 5 times at the same spot, or 5 times on the gear
of the loading/error screen, then the PIN).

Settings, with the Android app's keys, defaults and backup format: zoom, brightness, user agent,
auto reload, inactivity return, back button, session reset, pull to refresh, orientation (iPhone),
website authentication, self-signed certificates, URL filter, URL rotation and planner, dashboard
mode (tile grid), screensaver,
tap gesture, PIN lockout, backup and restore, reset all settings.

Not in 1.0: the FreeKiosk Cloud link, supervised iPads (Autonomous Single App Mode).

Tests are signed ad hoc (`CODE_SIGN_IDENTITY=-`): an unsigned build cannot use the Keychain, so
the PIN would not be stored and the UI tests would fail. UI tests serve their own pages
(`FreeKioskUITests/TestServer.swift`). Launch arguments are parsed as property lists: pass JSON text
as a quoted plist string.
