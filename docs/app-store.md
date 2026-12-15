# App Store submission, version 1.0

Everything needed to fill App Store Connect for the first release. Texts to paste are in English
and French below; the other seven languages are in `docs/store-listing/<locale>.json`. Check every field against the build before submitting.

## App information

| Field | Value |
|---|---|
| Name | FreeKiosk (if taken: "FreeKiosk – Web Kiosk") |
| Bundle ID | `com.freekiosk.ios` |
| SKU | `freekiosk-ios` |
| Primary category | Business |
| Secondary category | Utilities |
| Age rating | Unrestricted Web Access: **Yes** (the kiosk shows any page the operator sets) |
| Encryption | Standard HTTPS only, `ITSAppUsesNonExemptEncryption = NO` in Info.plist |
| Price | Free |
| Privacy policy URL | **To provide** (a page on the FreeKiosk website, text below) |
| Support URL | **To provide** |

## Listing

### Subtitle (30 characters max)

- EN: `Web kiosk for iPad and iPhone`
- FR: `Kiosque web pour iPad, iPhone`

### Promotional text

- EN: Turn an iPad into a locked web kiosk: one page full screen, settings behind a PIN.
- FR : Transformez un iPad en borne web : une page en plein écran, les réglages protégés par code PIN.

### Description (EN)

FreeKiosk shows one web page full screen and keeps visitors on it: dashboards (Home Assistant),
digital signage, check-in forms, menus, information points.

• Full-screen web page, no browser bar, screen kept on
• Settings protected by a PIN, opened with a secret 5-tap gesture
• Guided Access setup guide to lock the iPad or iPhone on FreeKiosk
• Automatic reload on error, return to the start page after inactivity
• URL rotation and scheduled pages (lunch menu at noon, promotion on given dates)
• Dashboard mode: a grid of tiles, each opening a page (several Home Assistant views, for example)
• URL filter (allow list or block list)
• Screensaver: dim the screen or show a clock page
• Website login (HTTP authentication) and self-signed certificates for local servers
• Session reset button for shared tablets
• Backup and restore of the settings
• Camera, microphone and location for the page (video calls, code scanning, maps)
• 9 languages: English, French, German, Spanish, Italian, Dutch, Polish, Brazilian Portuguese, Simplified Chinese

FreeKiosk for iPhone and iPad is part of the open-source FreeKiosk kiosk project.

### Description (FR)

FreeKiosk affiche une page web en plein écran et y garde les visiteurs : tableaux de bord
(Home Assistant), affichage dynamique, formulaires d'accueil, menus, points d'information.

• Page web en plein écran, sans barre de navigateur, écran toujours allumé
• Réglages protégés par un code PIN, ouverts par un geste secret de 5 appuis
• Guide de l'Accès guidé pour verrouiller l'iPad ou l'iPhone sur FreeKiosk
• Rechargement automatique en cas d'erreur, retour à la page de départ après inactivité
• Rotation d'URL et pages programmées (menu du jour à midi, promotion à des dates précises)
• Mode Tableau de bord : une grille de tuiles qui ouvrent chacune une page (plusieurs vues Home Assistant, par exemple)
• Filtre d'URL (liste blanche ou liste noire)
• Économiseur d'écran : écran assombri ou page horloge
• Connexion aux sites (authentification HTTP) et certificats auto-signés pour les serveurs locaux
• Bouton de réinitialisation de session pour les tablettes partagées
• Sauvegarde et restauration des réglages
• Caméra, micro et position pour la page (appels vidéo, scan de codes, cartes)
• 9 langues : français, anglais, allemand, espagnol, italien, néerlandais, polonais, portugais du Brésil, chinois simplifié

FreeKiosk pour iPhone et iPad fait partie du projet kiosque open source FreeKiosk.

### What's new in 1.3.0

- EN: New: FreeKiosk Cloud is now offered on the first screen, next to the page address, and the QR code scanner is an icon in the corner: it reads a setup QR code or a Cloud enrollment code. FreeKiosk also reads version 2 setup QR codes, which can set more options: page zoom, return to the start page after inactivity, the secret tap gesture, PIN attempts and certificate trust.
- FR : Nouveau : FreeKiosk Cloud est désormais proposé dès le premier écran, à côté de l'adresse de la page, et le scanner de QR code devient une icône dans le coin : il lit un QR code de configuration ou un code d'enrôlement Cloud. FreeKiosk lit aussi les QR codes de configuration version 2, qui règlent davantage d'options : zoom de la page, retour à la page de départ après inactivité, geste secret, tentatives de PIN et confiance des certificats.

### What's new in 1.2.0

- EN: New: set up a device by scanning a QR code at the first launch. Make the code on freekiosk.app/setup-qr with the page, orientation, brightness and PIN, then scan it: no typing on each device. The same button reads a FreeKiosk Cloud enrollment code. Cloud now has its own tab in the settings and a card on the welcome screen.
- FR : Nouveau : configurez un appareil en scannant un QR code au premier lancement. Créez le code sur freekiosk.app/setup-qr avec la page, l'orientation, la luminosité et le code PIN, puis scannez-le : plus rien à saisir sur chaque appareil. Le même bouton lit aussi un code d'enrôlement FreeKiosk Cloud. Cloud a maintenant son propre onglet dans les réglages et une carte sur l'écran d'accueil.

### What's new in 1.1.0

1.0.2 was never released: its notes are part of these.

- EN: New: FreeKiosk Cloud. Enroll the iPad or iPhone with a code or a QR code from your Cloud account, then see it in your fleet, change its settings and send it commands (reload, message, screenshot, speech) from the dashboard.
  New Dashboard mode: a grid of tiles, each opening its own page, with a navigation bar and
  two-finger gestures. FreeKiosk now speaks German, Spanish, Italian, Dutch, Polish, Brazilian
  Portuguese and Simplified Chinese, in addition to English and French. Kiosk pages can now use the
  device location, for a map or the nearest store: iOS asks for permission once. You can now reset all settings from the Security tab.
- FR : Nouveau : FreeKiosk Cloud. Enrôlez l'iPad ou l'iPhone avec un code ou un QR code de votre compte Cloud, puis retrouvez-le dans votre parc, changez ses réglages et envoyez-lui des commandes (rechargement, message, capture d'écran, synthèse vocale) depuis le tableau de bord.
  Nouveau mode Tableau de bord : une grille de tuiles qui ouvrent chacune leur page, avec une
  barre de navigation et des gestes à deux doigts. FreeKiosk parle désormais allemand, espagnol,
  italien, néerlandais, polonais, portugais du Brésil et chinois simplifié, en plus du français et de
  l'anglais. Les pages du kiosque peuvent maintenant utiliser la position de l'appareil, pour une
  carte ou le magasin le plus proche : iOS demande l'autorisation une fois. Vous pouvez maintenant réinitialiser tous les réglages depuis l'onglet Sécurité.

### Review notes (since 1.1.0)

The reviewer needs a FreeKiosk Cloud account to test the Cloud link. A demo organization exists on
cloud.freekiosk.app for that; its login and enrollment codes are in the team password manager, never
here. Notes to paste (EN): enrollment is optional and starts from the Cloud card on the first screen or from Settings > Cloud; enrolling erases the local settings, as on Android, and the device then asks for a new
PIN; codes are single-use, two are provided; on first sign-in the dashboard asks to accept its terms.

### Keywords (100 characters max)

- EN: `kiosk,kiosk mode,signage,dashboard,smart home,guided access,fullscreen,browser,display,lock,lobby`
- FR : `kiosque,borne,affichage,tableau de bord,domotique,accès guidé,plein écran,navigateur,écran,accueil`

## Screenshots

Required sizes: iPhone 6.9" and iPad 13". Take them in the simulators (iPhone 18 Pro Max,
iPad Pro 13-inch (M5)), English and French, from a blank install:

1. Welcome screen "Your Kiosk Is Ready" (shows the gesture and the practice zone)
2. Settings, General tab
3. Settings, Display tab (zoom, screensaver)
4. Settings, Security tab (URL filter, PIN)
5. A kiosk page full screen (use a neutral demo page, never a customer's)

The `StoreScreenshots` UI test takes all of them on a demo lobby page (skipped unless asked).
Run it once per device and language, one run at a time:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
mkdir -p /tmp/store/iphone69
TEST_RUNNER_STORE_SCREENSHOTS_DIR=/tmp/store/iphone69 TEST_RUNNER_STORE_LANGUAGE=fr \
  xcodebuild test -project FreeKiosk.xcodeproj -scheme FreeKiosk \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' \
  -only-testing:FreeKioskUITests/StoreScreenshots CODE_SIGN_IDENTITY=-
```

Output: `<lang>-1-kiosk.png` … `<lang>-5-security.png`, at 1320 × 2868 (iPhone 6.9") and
2064 × 2752 (iPad 13"). The PNGs are not committed.

## Notes for App Review

> FreeKiosk is a configurable kiosk browser for businesses (lobbies, shops, meeting rooms, home
> dashboards): the operator sets one web page that the device shows full screen, with the settings
> protected by a PIN. It is part of the open-source FreeKiosk kiosk project.
>
> To review:
> 1. On first launch, enter any address, e.g. https://www.apple.com, then choose a PIN (e.g. 1234,
>    entered twice).
> 2. The welcome screen explains how to reopen the settings: tap 5 times quickly at the same spot,
>    then enter the PIN. "Open Settings First" goes there directly.
> 3. The settings show the kiosk options (rotation, planner, URL filter, screensaver...).
> 4. Locking the device to the app uses the system Guided Access, set up by the operator
>    (Settings > Accessibility > Guided Access); the app shows the steps and its status.
>
> The app collects no data and has no account. Camera and microphone are only used if the page the
> operator chose asks for them (video calls, QR codes).

Keep other mobile platforms (Android) out of the metadata and the app (guideline 2.3.10), and no
third-party trademarks in the keywords (2.3.7).

Risk to keep in mind: guideline 4.2 (minimum functionality / "repackaged website"). The notes
present FreeKiosk as a configurable kiosk tool, which comparable apps on the store are.

## App Privacy (nutrition label)

Since 1.1.0 (FreeKiosk Cloud link). Without enrollment the app sends nothing to RushB or third
parties. An enrolled device sends, every 30 s while open, the data below to FreeKiosk Cloud. The
"optional disclosure" exemption does not apply: the collection is not infrequent.

| Apple category | What is sent | Purpose | Linked to the user | Tracking |
|---|---|---|---|---|
| Browsing History | the URL of the page shown | App Functionality | Yes (the organization's account) | No |
| Other User Content | screenshots, only when requested from the dashboard | App Functionality | Yes | No |
| Other Diagnostic Data | battery, iOS and app versions, uptime, brightness | App Functionality | Yes | No |
| Other Data Types | kiosk settings, time zone, local IP address | App Functionality | Yes | No |

No location, no advertising identifier, no contact data. Up to 1.0.1 the label was "Data Not
Collected".

## Privacy policy (text for the website)

### EN

FreeKiosk (iOS) does not collect, store or share personal data. The app has no account and no
analytics. The settings, the PIN (stored as a one-way hash in the device Keychain) and the website
password, if any, stay on the device. The app only connects to the web pages its operator configures;
those sites have their own privacy policies. If a configured page asks for the camera or microphone,
iOS asks for permission first; the app itself records nothing. Contact: see the support page.

### FR

FreeKiosk (iOS) ne collecte, ne conserve et ne partage aucune donnée personnelle. L'application n'a
ni compte ni mesure d'audience. Les réglages, le code PIN (conservé sous forme d'empreinte
irréversible dans le trousseau de l'appareil) et l'éventuel mot de passe de site restent sur
l'appareil. L'application ne se connecte qu'aux pages web configurées par son exploitant ; ces sites
ont leur propre politique de confidentialité. Si une page configurée demande la caméra ou le micro,
iOS demande d'abord l'autorisation ; l'application elle-même n'enregistre rien. Contact : voir la page
d'assistance.

## Upload (from the Mac, no GitHub Actions)

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodegen generate
xcodebuild archive -project FreeKiosk.xcodeproj -scheme FreeKiosk -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/FreeKiosk.xcarchive -allowProvisioningUpdates
# Upload to App Store Connect (TestFlight), with the Apple ID signed in to Xcode:
cat > build/ExportOptions.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>teamID</key><string>QF2LGK96Q9</string>
<key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
EOF
xcodebuild -exportArchive -archivePath build/FreeKiosk.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist -exportPath build/export -allowProvisioningUpdates
```

The App ID `com.freekiosk.ios` is registered in the developer portal and the app record exists in
App Store Connect. Version 1.0.0 (build 3) was approved and released on 2026-11-29; 1.0.1 (build 4)
was submitted after it.

Bump `CURRENT_PROJECT_VERSION` in `project.yml` for every upload, and `MARKETING_VERSION` for every
new version.
