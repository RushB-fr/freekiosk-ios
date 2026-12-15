# Setup QR code

At the first launch, FreeKiosk can read a QR code instead of asking its setup questions: handy for
a fleet, one code for many devices. The Android app reads the same code.

1. Make the code on [freekiosk.app/setup-qr](https://freekiosk.app/setup-qr/). It is generated in
   your browser: nothing you type is sent to a server.
2. Open FreeKiosk for the first time and tap the **QR code icon** in the top-right corner (devices with a camera). It reads a setup code or a FreeKiosk Cloud enrollment code.
3. Read the summary of what the code sets, then tap **Use this setup**. Nothing is saved before.
4. If the code has no PIN, choose one on the device.

The scan is offered at the first launch only (and again after a reset of all settings).

The same button also reads a [FreeKiosk Cloud](https://freekiosk.app/cloud/) enrollment code (the QR
code of the dashboard, or `url|token`): the app asks to confirm, enrolls the device, and the Cloud
then configures it. Enrolling erases the local settings, as it does from the settings screen.

## Format

A code holds a small JSON object. Only `freekiosk` and `url` are required.

```json
{"freekiosk":1,"url":"https://example.com","orientation":"auto","brightness":60,"pin":"1234","expires":"2026-12-31T22:59:59Z"}
```

| Field | Value | On iOS |
|---|---|---|
| `freekiosk` | `1` or `2` | Format version (required). `2` adds `settings`, see below |
| `url` | `https://example.com` | Page to show (required, http or https) |
| `orientation` | `auto`, `portrait`, `landscape`, `reverse_portrait`, `reverse_landscape` | Applied |
| `brightness` | `0` to `100` | Applied, and the brightness setting is turned on |
| `pin` | 4 to 6 digits | Applied; asked on the device when absent |
| `expires` | ISO 8601 instant, e.g. `2026-12-31T22:59:59Z` | The code is refused after this instant |
| `kiosk`, `autoLaunch`, `statusBar`, `apiKey` | | Read and checked, then ignored: iOS has no app-level lock, no start at boot, no status bar and no REST API. The summary says so |

Unknown fields are ignored. A code made for a newer format version is refused with a message asking
to update the app.

## Format version 2: `settings`

A version 2 code may carry a `settings` object with more settings. The fields above stay at the top
level and are not repeated inside `settings`. A version 1 code ignores `settings` like any unknown
field, so the page makes a version 1 code unless a setting from this section is used.

```json
{"freekiosk":2,"url":"https://example.com","pin":"1234",
 "settings":{"general":{"autoReload":true,"inactivityReturn":{"enabled":true,"delay":120}},
             "display":{"pullToRefresh":true,"zoom":{"level":100,"mode":"fit"}},
             "security":{"pinMaxAttempts":5}}}
```

The names are those of the Android structured config (the one the Cloud also uses), in the groups
`general`, `display` and `security`. Every field is optional. The code is refused, naming the dotted
path (`security.pinMaxAttempts`), when a value has the wrong type or is out of range: a boolean must be
`true` or `false`, a number must be a whole number inside its range.

| Name in the code | Value | iOS setting (stored under) |
|---|---|---|
| `general.autoReload` | boolean | Auto Reload (`general.autoReload`) |
| `general.hideErrorUrl` | boolean | Hide the URL on the error screen (`general.hideErrorUrl`) |
| `general.alwaysLoadFromNetwork` | boolean | Always Load from the Network (`general.alwaysLoadFromNetwork`) |
| `general.inactivityReturn.enabled` | boolean | Return to Start Page on Inactivity (`general.inactivityReturn.enabled`) |
| `general.inactivityReturn.delay` | seconds, `5` to `3600` | Inactivity Delay (`general.inactivityReturn.delay`) |
| `display.pullToRefresh` | boolean | Pull Down to Refresh (`general.pullToRefresh`) |
| `display.disableOverscroll` | boolean | Disable Overscroll Effect (`general.disableOverscroll`) |
| `display.zoom.level` | `50` to `200` | Zoom Level (`general.zoom.level`) |
| `display.zoom.mode` | `standard` or `fit` | Zoom Mode (`general.zoom.mode`) |
| `display.zoom.disableUserZoom` | boolean | Disable User Zoom (`general.zoom.disableUserZoom`) |
| `security.returnTapCount` | `3` to `10` | Taps to Open Settings (`security.returnTapCount`) |
| `security.returnTapTimeout` | milliseconds, `1000` to `5000` | Time for the taps (`security.returnTapTimeout`) |
| `security.pinMaxAttempts` | `3` to `10` | Attempts Before Lockout (`security.pinMaxAttempts`) |
| `security.acceptAllCertificates` | boolean | Accept All Certificates (`ios.acceptAllCertificates`), **iOS only** |

Five names are filed under `general` on iOS and under `display` in the Android structured config:
`display.pullToRefresh`, `display.disableOverscroll` and `display.zoom.*` (three names). The app maps them, nothing
changes for the person making the code.

A key `settings` holds that the app does not know is ignored and listed in the summary with the other
fields iOS does not use.

**Accept All Certificates.** `security.acceptAllCertificates: true` makes the device accept any
certificate the system refuses, without asking (off by default). The summary shows a warning before
**Use this setup**. Use it only on a network you control: a fake site would be accepted too. The code
is not signed, so anyone who can edit a QR code can set or remove it.

## Things to know

- A code with a `pin` is a password on paper: anyone who photographs it has the PIN. Hand it only to
  the person who sets up the devices, and if it leaks, change the PIN and make a new code.
- `expires` keeps an old printed code from setting up a device months later, using the clock of the
  device. The code is not signed, so it is not a lock.
- iPadOS ignores an app's orientation lock: on an iPad, turn on Rotation Lock in Control Center.
