# FreeKiosk for iOS

iPad / iPhone version of [FreeKiosk](https://github.com/RushB-fr/freekiosk): a full-screen web
kiosk managed from [FreeKiosk Cloud](https://cloud.freekiosk.app). A [RushB](https://rushb.fr) project.

> **Status: planning.** No code yet. Start with the
> [feasibility study](docs/feasibility.md); the work is tracked in GitHub issues, grouped by
> milestone (one per phase).

## Scope of the first version

- One configurable web page, full screen (`WKWebView`)
- Settings protected by a PIN
- Lock to the app with iOS **Guided Access** (manual) or **Autonomous Single App Mode** (supervised
  iPads with an MDM)
- FreeKiosk Cloud link: enrollment, heartbeat, config sync, remote commands, screenshots

## Related repositories

| Repo | Role |
|---|---|
| [`freekiosk`](https://github.com/RushB-fr/freekiosk) | Android app (React Native) |
| [`freekiosk-cloud`](https://github.com/RushB-fr/freekiosk-cloud) | Fleet-management SaaS; owns the device REST contract (`ANDROID_INTEGRATION.md`) |
