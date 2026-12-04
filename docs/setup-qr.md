# Setup QR code

At the first launch, FreeKiosk can read a QR code instead of asking its setup questions: handy for
a fleet, one code for many devices. The Android app reads the same code.

1. Make the code on [freekiosk.app/setup-qr](https://freekiosk.app/setup-qr/). It is generated in
   your browser: nothing you type is sent to a server.
2. Open FreeKiosk for the first time and tap **Scan QR Code** (devices with a camera).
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
| `freekiosk` | `1` | Format version (required) |
| `url` | `https://example.com` | Page to show (required, http or https) |
| `orientation` | `auto`, `portrait`, `landscape`, `reverse_portrait`, `reverse_landscape` | Applied |
| `brightness` | `0` to `100` | Applied, and the brightness setting is turned on |
| `pin` | 4 to 6 digits | Applied; asked on the device when absent |
| `expires` | ISO 8601 instant, e.g. `2026-12-31T22:59:59Z` | The code is refused after this instant |
| `kiosk`, `autoLaunch`, `statusBar`, `apiKey` | | Read and checked, then ignored: iOS has no app-level lock, no start at boot, no status bar and no REST API. The summary says so |

Unknown fields are ignored. A code made for a newer format version is refused with a message asking
to update the app.

## Things to know

- A code with a `pin` is a password on paper: anyone who photographs it has the PIN. Hand it only to
  the person who sets up the devices, and if it leaks, change the PIN and make a new code.
- `expires` keeps an old printed code from setting up a device months later, using the clock of the
  device. The code is not signed, so it is not a lock.
- iPadOS ignores an app's orientation lock: on an iPad, turn on Rotation Lock in Control Center.
