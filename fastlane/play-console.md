# Google Play Console answers for Farly

Listing text and graphics live in `metadata/android/en-US/` (fastlane `supply` layout). Upload them by hand in **Grow users > Store presence > Main store listing**, or with `fastlane supply --skip_upload_apk --skip_upload_aab`.

## Store settings

| Field | Value |
|---|---|
| App name | `title.txt` |
| Category | Tools (app) |
| Tags | Remote control, Smart home |
| Email | your support address (required, shown publicly) |
| Website | https://humayounbaig.github.io/farly/ |
| Privacy policy | https://humayounbaig.github.io/farly/privacy.html |

Graphics: `images/icon.png` (512x512) and `images/featureGraphic.png` (1024x500). Screenshots are in `images/phoneScreenshots/` (7) and `images/tenInchScreenshots/` (5), all 1080x1920. Sources and `render.sh` are in `store-assets/`. To use `store-assets/play-promo-1080x1920.mp4`, upload it to YouTube (public or unlisted, ads off) and paste the URL.

Alt text:

| File | Alt text |
|---|---|
| `featureGraphic` | Farly direction pad beside the words Every room, one remote |
| `phone_01`, `tablet_01` | Remote screen with direction pad, volume, play and app buttons |
| `phone_02`, `tablet_02` | List of four TVs found on the home Wi-Fi |
| `phone_03`, `tablet_03` | Typing a search for the TV on the phone or tablet |
| `phone_04`, `tablet_04` | Slider that jumps to a point in the video |
| `phone_05`, `tablet_05` | Arrange mode for reordering and hiding remote keys |
| `phone_06` | Saved TVs on this Wi-Fi and at a beach house |
| `phone_07` | Remote with play and menu keys, no account and no ads |

## App content (Policy > App content)

- **Privacy policy**: URL above.
- **Ads**: No, the app does not contain ads.
- **App access**: All functionality is available without special access. Add this instruction: "No account is needed. Without a TV on the network, tap **Preview the pad** on the home screen to try the full remote."
- **Content rating** (IARC): category *Utility, Productivity, Communication or Other*. Answer No to every question (no violence, sexuality, gambling, user interaction or chat, no location sharing with other users, no digital purchases). Expected result: Everyone / PEGI 3.
- **Target audience**: 13-15, 16-17 and 18+. Leaving out under-13 keeps the app out of the Families program requirements.
- **News app**: No.
- **Government app**: No.
- **Financial features**: None.
- **Health**: None.
- **Data safety**:
  - Does the app collect user data? From the first version with anonymous stats, **Yes**: *App interactions*, *Crash logs* (error types only), *Diagnostics*. Collected, not shared; **optional** (notice with Turn off on first open, switch in Settings); purpose **Analytics**; encrypted in transit. There is no way to request deletion, because nothing identifies a user. Saved TVs, pairing tokens and settings stay on the device, and Wi-Fi name / location never leave it, so under Play's definitions those are not "collected".
  - The share-with-Mac transfer goes device to device on the local network, not to the developer, so it is not collection either.
  - Update this form *before* releasing the first version with anonymous stats.
- **Location permission**: foreground only (`ACCESS_FINE_LOCATION`, used to read the Wi-Fi name). No background-location declaration is needed.

## Release

1. Create the upload key once (keep it and the passwords backed up; losing it means asking Google to reset it):
   ```bash
   keytool -genkey -v -keystore ~/farly-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Create `android/key.properties` (gitignored):
   ```properties
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=/Users/<you>/farly-upload.jks
   ```
3. Build: `flutter build appbundle --release`, then upload `build/app/outputs/bundle/release/app-release.aab`. Let Play App Signing manage the app signing key.
4. Bump `version:` in `pubspec.yaml` (the `+` build number is the versionCode) for every upload, and add a matching `metadata/android/en-US/changelogs/<versionCode>.txt`.

## Applying for production (new personal accounts)

Play needs a **closed test with at least 12 testers opted in for 14 days in a row** before **Apply for production** unlocks on the Dashboard. Then it asks the questions below. Fill in the bracketed parts with what really happened; Google rejects answers that read as generic.

**About your closed test**
- *How did you recruit testers?* [Friends, family, coworkers, a post on X or Reddit, ...]
- *How easy was it to recruit testers?* [Your honest answer]
- *Describe the engagement you received from testers.* [How many used it on a real TV, which brands, how often]
- *Summarize the feedback you received.* [Real feedback: TVs that were not found, pairing problems, layout requests]

**About your app**
- *Who is the intended audience?* People who want to control their smart TV from their phone, especially when the remote is lost or for typing in TV search fields.
- *How does your app provide value to users?* One tap finds Roku, Samsung, LG webOS and Android TV / Google TV sets on the home Wi-Fi and opens a full remote with a keyboard, with no account and no ads, and commands never leave the Wi-Fi.
- *How many installs do you expect in your first year?* [Pick the bracket you believe, e.g. 1,000 to 10,000]

**Production readiness**
- *What changes did you make based on what you learned during testing?* [Real list, e.g. hardened phone-to-Mac sync and SSDP discovery, moved saved devices into the sidebar]
- *How did you decide your app is ready for production?* [e.g. testers could find and control their TVs across brands with no crashes reported in the last week]

## Before you submit

- README notes that a Paris app-marketing company already uses the Farly name. Check the trademark before publishing.
- Check the support page works for Android users (it may only mention TestFlight).
