# Development on a Mac

## Prerequisites

- Xcode 26 (Mac App Store), opened once to accept the license and install the iOS platform
- [Homebrew](https://brew.sh)
- An iPhone or iPad on iOS 16 or later, and the RushB Apple Developer account added in
  Xcode > Settings > Accounts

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

1. Set `DEVELOPMENT_TEAM` in `project.yml` to the Team ID (developer.apple.com > Account >
   Membership details). It is not a secret: commit it.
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

Or Cmd+U in Xcode. CI runs the same tests on every PR (`.github/workflows/ci.yml`).

Guided Access and Autonomous Single App Mode cannot be tested in the Simulator: use a device.

## Current state

What works and what comes next is tracked in GitHub issues, one milestone per phase. The app
today: first-launch URL screen, mandatory PIN, then the page full screen. Tap 5 times at the same
spot (or 5 times on the gear of the loading/error screen) to open the PIN screen and the settings.

Tests are signed ad hoc (`CODE_SIGN_IDENTITY=-`): an unsigned build cannot use the Keychain, so
the PIN would not be stored and the UI tests would fail.
