# FreeKiosk for iOS / iPadOS: feasibility study

Status: draft, 2026-10-17. Scope of the first version: **web URL mode + FreeKiosk Cloud link**
(enrollment, heartbeat, config sync, commands). Media player, dashboard mode, external apps and
everything else stay out of scope until this works on real iPads.

Sources: Apple developer documentation (linked inline), the cloud contract
[`freekiosk-cloud/ANDROID_INTEGRATION.md`](https://github.com/RushB-fr/freekiosk-cloud/blob/main/ANDROID_INTEGRATION.md),
and a read of the cloud and Android app code on 2026-10-17. Items marked **[unverified]** were
not confirmed in an Apple source and must be checked on a physical device.

## TL;DR

| Question | Answer |
|---|---|
| Can we show a configurable web page full screen? | **Yes.** `WKWebView`, status bar hidden, home indicator auto-hidden. |
| Can the app lock the iPad to itself? | **Not on its own** on an unsupervised iPad. The customer starts **Guided Access** by hand (triple-click). The app can **detect** it and report it to the cloud. |
| Can the app lock itself on a managed iPad? | **Yes**, with supervision + MDM: Single App Mode (MDM-driven) or Autonomous Single App Mode (the app calls `requestGuidedAccessSession`). |
| Heartbeat every 30 s? | **Yes while the app is in the foreground** (which Guided Access guarantees). **No** once the app is backgrounded or the screen locks: iOS suspends it, the cloud sees it offline after 2 min. |
| Can we reuse the cloud as-is? | **Mostly.** Enrollment, heartbeat, config sync, commands and screenshots work unchanged. The cloud needs a `platform` notion to hide Android-only actions and settings (see [Cloud-side changes](#5-cloud-side-changes)). |
| Remote reboot, volume, screen off, OTA self-update? | **No** (no public API; App Store guideline 2.5.2 forbids self-update). |
| Distribution | App Store (precedents exist), or Custom App via Apple Business Manager; TestFlight for the beta. |
| Can we build from Windows? | Build/sign **yes** via a macOS CI runner; **a physical iPad is mandatory** for testing (Guided Access is not available in the Simulator). A Mac makes day-to-day development much easier. |

## 1. Locking the device ("kiosk mode")

iOS gives a third-party app no way to pin itself on an ordinary iPad. Three levels exist:

| Level | Who starts it | Requirements | Survives reboot | App can start/stop it |
|---|---|---|---|---|
| **Guided Access** | The person on site: Settings > Accessibility > Guided Access, then triple-click the side/home button in the app | None | No **[unverified]**, must be restarted by hand | **No** (detect only) |
| **Autonomous Single App Mode (ASAM)** | The app, via [`UIAccessibility.requestGuidedAccessSession(enabled:)`](https://developer.apple.com/documentation/uikit/uiaccessibility/requestguidedaccesssession(enabled:completionhandler:)) | Supervised iPad + MDM profile listing the bundle ID in `autonomousSingleAppModePermittedAppIDs` ([Restrictions payload](https://github.com/apple/device-management/blob/release/mdm/profiles/com.apple.applicationaccess.yaml)) | App must re-request it on launch **[unverified]** | Yes |
| **Single App Mode** | The MDM (`com.apple.app.lock` [payload](https://support.apple.com/guide/deployment/app-lock-payload-settings-dep80a981/web)) | Supervised iPad + MDM | Yes ("the app reopens immediately after restarting") | No |

**Decision for v1: Guided Access, set up by hand, with the app doing everything it can around it:**

- Read [`UIAccessibility.isGuidedAccessEnabled`](https://developer.apple.com/documentation/uikit/uiaccessibility/isguidedaccessenabled)
  and observe `guidedAccessStatusDidChangeNotification`; report it as `app.kiosk_mode` in the
  heartbeat so the dashboard shows whether the screen is actually locked.
- Show a short in-app guide (enable Guided Access, set a passcode, disable the side button and
  set Display Auto-Lock) when Guided Access is off.
- Implement [`UIGuidedAccessRestrictionDelegate`](https://developer.apple.com/documentation/uikit/uiguidedaccessrestrictiondelegate)
  so the Guided Access options sheet exposes our own toggles (e.g. "Allow FreeKiosk settings").
- Support ASAM as soon as the app runs on a supervised iPad (phase 5): same code path, one API call.

Consequence: without Guided Access, a visitor can swipe home and leave the app. The app reduces
this (`preferredScreenEdgesDeferringSystemGestures` asks for a second swipe **[unverified]**) but
cannot prevent it. The documentation and the dashboard must say so plainly.

## 2. Keeping the app alive and the heartbeat flowing

- [`isIdleTimerDisabled = true`](https://developer.apple.com/documentation/uikit/uiapplication/isidletimerdisabled)
  keeps the screen on while the app is in the foreground.
- In Guided Access with the side button disabled, the app stays in the foreground indefinitely, so
  the 30 s heartbeat timer keeps running like on Android.
- Once backgrounded, the app gets about 5 s then is suspended
  ([Apple](https://developer.apple.com/documentation/uikit/extending-your-app-s-background-execution-time)).
  `BGAppRefreshTask` has no guaranteed schedule, and silent pushes are throttled ("don't try to
  send more than two or three per hour",
  [Apple](https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app)).
  **No background heartbeat.** An iPad outside Guided Access shows as offline: that is expected,
  and the last heartbeat before suspension should say why (`app.kiosk_mode: false`).
- Power loss / reboot: the app does not relaunch by itself (outside Single App Mode). Someone has
  to reopen it and restart Guided Access.

## 3. What the app can and cannot do

| Feature | iOS | Notes |
|---|---|---|
| Full-screen web page | Yes | `WKWebView`; hide status bar; `prefersHomeIndicatorAutoHidden` (a preference, not a guarantee) |
| Custom user agent, JS injection, cache clearing | Yes | `customUserAgent`, `WKUserScript`, `WKWebsiteDataStore.removeData` |
| Autoplay media | Yes | `mediaTypesRequiringUserActionForPlayback = []` |
| Camera/mic in the page (`getUserMedia`) | Yes | iOS 14.3+, usage descriptions required; auto-grant via `requestMediaCapturePermissionFor` (iOS 15+) |
| Brightness | Yes | `UIScreen.brightness`, foreground only, reset by the system on next unlock |
| Keep screen on | Yes | `isIdleTimerDisabled` |
| Screensaver (dim / URL overlay) | Yes | Pure in-app overlay + brightness |
| Screenshot | Yes | Own window only (`WKWebView.takeSnapshot`), which is what the kiosk shows anyway |
| Text-to-speech, play a sound | Yes | `AVSpeechSynthesizer`, `AVPlayer` |
| Battery level / charging | Yes | `UIDevice.batteryLevel` / `batteryState` (no temperature) |
| Model, OS version, free storage, uptime | Yes | Free storage needs a `PrivacyInfo.xcprivacy` reason |
| Local IP | Yes | `getifaddrs` |
| Wi-Fi SSID | Conditional | Needs the `wifi-info` entitlement **and** precise location permission; skip in v1 |
| Location | Conditional | Needs the location permission prompt; optional, later |
| Stable device identity | Conditional | `identifierForVendor` can change on reinstall; the cloud's `device_id` from enrollment is the identity, stored in the Keychain |
| System volume | No | No public API |
| Screen off | No | Only brightness 0 + black overlay (best effort) |
| Reboot | No | MDM `RestartDevice` only (supervised) |
| Serial number | No | No public API |
| Install/update apps (OTA) | No | App Store / TestFlight / MDM only (guideline 2.5.2) |
| Launch another app | No | Not meaningful under Guided Access |
| Add a Wi-Fi network | No (v1) | `NEHotspotConfiguration` exists but joins the network and prompts the user |

## 4. Mapping onto the cloud contract

### Enrollment: reusable as-is
`POST /api/v1/devices/enroll/` only requires `token`. The dashboard's enrollment QR encodes the
bare token (`_build_enrollment_qr_data_uri` in the cloud), so the iOS app can scan it with the
camera or accept it typed. The cloud base URL defaults to production and stays editable (contract
requirement). Credentials go to the Keychain.

### Heartbeat: reusable as-is
All fields are optional. The iOS app sends: `battery{level,charging}`, `network{ip_address}`,
`display{screen_on: true, brightness}`, `app{current_url, kiosk_mode, device_owner: false, capabilities}`,
`system{app_version, model, manufacturer: "Apple", free_storage_mb, uptime_seconds, timezone, utc_offset_minutes}`,
plus `config` / `config_version` / `config_updated_at`.

`capabilities` **must always be sent and non-empty**: an empty list means "legacy device, show
every action". iOS baseline: `brightness`, `reload`, `screenshot`, `audio`, `tts`, `toast`, `url`.
Never `volume`, `screen`, `reboot`, `device_owner`, `silent_install`.

### Config sync: reusable, with one rule
URL and settings travel through config sync (`sync_action: "apply"`), not commands. The iOS app
applies the keys it supports and **round-trips every other key verbatim** (as the Android app does
with `@cloud_raw_config`). Otherwise the cloud's `_config_applied` check sees an Android-only key
(e.g. `blockFactoryReset: true` from a profile) as "not applied" and re-pushes the config at every
heartbeat.

Keys supported by the iOS v1 (names from the Android `exportConfig`): `general.url`,
`general.autoReload`, `display.brightness`, `display.zoom`, `display.disableOverscroll`,
`display.screensaver` (dim/url), `security.urlFilter`, `security` return/PIN settings,
inactivity return, URL rotation and URL planner (phase 4), custom user agent.
`sensitive_config`: PIN and HTTP basic-auth password.

### Commands

| Command | iOS |
|---|---|
| `reload`, `clear_cache`, `execute_js`, `screenshot`, `toast`, `speak`, `play_sound`, `audio_stop`, `screensaver_on`, `screensaver_off`, `wake` | Implement |
| `screen_on` / `screen_off` | Best effort (black overlay + brightness 0), or reject: decide in phase 3 |
| `reboot`, `launch_app`, `install_apk`, `add_wifi_network` | Report `status: "error"` with `"Not supported on iOS"` |

The app never calls `/updates/` (APK channel).

### Screenshots: reusable as-is
Multipart `image` (JPEG), same endpoint, same 429 handling.

## 5. Cloud-side changes

Additive and backward compatible; they must land together with the iOS enrollment work and be
documented in `ANDROID_INTEGRATION.md` (cross-repo lockstep rule).

1. **Platform field.** `device_info.platform` / `system.platform` (`"android"` default, `"ios"`)
   plus `system.os_version`, stored on `Device`. Follows the existing `form_factor` pattern.
2. **Dashboard labels.** "Android {{ android_version }}" on the device page, "connect an Android
   device" on the home page, Android icons.
3. **Config editor.** Hide Android-only sections for iOS devices (external app, ESC/POS, lockscreen,
   factory reset, launcher, REST API, MQTT, camera stream...), as is already done with `is_tv`.
4. **Command catalog.** Gate `volume`, `screen_on/off` and the APK push on capabilities/platform so
   an iPad never receives them (today only `reboot` and `install_apk` are gated).
5. **Enrollment page.** iOS instructions (store link, Guided Access setup).
6. **Offline semantics.** Optionally, a distinct hint for an iPad whose last heartbeat said
   `kiosk_mode: false` ("app left / Guided Access off").

## 6. Distribution

- **App Store**: allowed in principle, configurable kiosk browsers are listed
  ([Kiosk Pro Plus](https://apps.apple.com/app/id445701154),
  [Kiosker Pro](https://apps.apple.com/app/id1446738885),
  [SureFox](https://apps.apple.com/app/id672615828)). Risk: guideline 4.2 ("repackaged website").
  Mitigation: present it as a fleet-managed kiosk browser, provide a demo enrollment in the review
  notes.
- **TestFlight** for the beta (builds expire after 90 days,
  [Apple](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview)).
- **Custom App** via Apple Business Manager for customers who want a private distribution.
- Enterprise program: **not applicable** (internal employees only).
- Cost: Apple Developer Program, 99 USD/year ([Apple](https://developer.apple.com/programs/enroll/)).

## 7. Tooling

Recommended stack: **Swift + SwiftUI, `WKWebView` via UIKit**, no third-party dependency in v1.
The scope (one web view, a settings screen, an HTTP client) does not justify a cross-platform
layer, and every kiosk feature (Guided Access, ASAM, managed app config) is native anyway.

Alternative considered: reusing the React Native code of `freekiosk` (its `ios/` folder is the
default RN template). The cloud client, PIN, URL filter and config import/export are pure
TypeScript and would port, but the app is tied to Kotlin modules throughout, and an iOS target
inside the Android repo would couple both release cycles. Rejected for v1; revisit if the iOS app
grows towards feature parity.

Building from Windows:
- CI: GitHub Actions macOS runners build and sign; TestFlight upload from CI.
- Testing: **a physical iPad is required** (Guided Access does not exist in the Simulator,
  [Apple forum](https://developer.apple.com/forums/thread/695208)). Supervision for ASAM tests
  needs Apple Configurator, which runs on macOS.
- Day-to-day: a Mac (even a small one) is strongly recommended; without one every UI iteration
  goes through CI.

## 8. Phases

| Phase | Goal | Exit criterion |
|---|---|---|
| **0. Foundations** | Accounts, hardware, project skeleton, CI | Empty app builds in CI and runs on a physical iPad |
| **1. Standalone web kiosk** | Full-screen web page, local settings behind a PIN, Guided Access detection | A customer can lock an iPad on a URL without the cloud |
| **2. Cloud link** | Enrollment, heartbeat, config sync, managed mode, unenroll | Device appears online in the dashboard; URL changed from the dashboard is applied |
| **3. Remote commands** | Command polling, results, screenshot upload, supported commands | Every command in the cloud catalog either works or returns a clear error |
| **4. Settings parity** | URL filter, inactivity return, rotation, planner, screensaver, basic auth | Same web-mode behaviour as Android for the supported keys |
| **5. Managed iPads** | ASAM, managed app configuration (zero-touch enrollment) | Supervised iPad locks itself and enrolls with no typing |
| **6. Release** | Privacy manifest, App Review, TestFlight beta, website | Public beta available |

Cloud-side changes (section 5) are needed from phase 2.

## 9. Open questions

- Does Guided Access survive a reboot? Does its "Display Auto-Lock" offer "Never"? (device test)
- Does `preferredScreenEdgesDeferringSystemGestures` hold outside Guided Access on iPadOS 26?
- iPadOS 26 deprecates `UIRequiresFullScreen`: behaviour of the kiosk in Stage Manager / windowed
  mode to check.
- App Store vs Custom App as the main channel (business decision).
- Minimum iOS version: proposal iPadOS 16 (to be checked against the iPads customers actually own).
