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

Graphics: `images/icon.png` (512x512) and `images/featureGraphic.png` (1024x500). You still need **2 to 8 phone screenshots** (16:9 or 9:16, at least 1080px on the short side is safest). Capture the home screen, the pad, the keyboard and the saved-devices sidebar on a real phone.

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
  - Does the app collect or share user data? **No.** Saved TVs, pairing tokens and settings stay on the device, and Wi-Fi name / location never leave it, so under Play's definitions nothing is "collected".
  - The share-with-Mac transfer goes device to device on the local network, not to the developer, so it is not collection either.
  - If a later version adds the anonymous statistics described in the privacy policy, update this form *before* releasing it.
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
- *How does your app provide value to users?* One tap finds Roku, Samsung, LG webOS and Android TV / Google TV sets on the home Wi-Fi and opens a full remote with a keyboard, with no account, no ads and nothing sent to a server.
- *How many installs do you expect in your first year?* [Pick the bracket you believe, e.g. 1,000 to 10,000]

**Production readiness**
- *What changes did you make based on what you learned during testing?* [Real list, e.g. hardened phone-to-Mac sync and SSDP discovery, moved saved devices into the sidebar]
- *How did you decide your app is ready for production?* [e.g. testers could find and control their TVs across brands with no crashes reported in the last week]

## Before you submit

- README notes that a Paris app-marketing company already uses the Farly name. Check the trademark before publishing.
- Check the support page works for Android users (it may only mention TestFlight).
