# App Store Connect answers for Farly (iOS 1.0)

Listing text is in `metadata/ios/en-US/` (fastlane `deliver` layout). Screenshots are in `screenshots/en-US/`: `iphone69-*` (1320x2868, 6.9" iPhone) and `ipad13-*` (2064x2752, 13" iPad). Apple scales them down for smaller devices.

## App information

| Field | Value |
|---|---|
| Name | `name.txt` (Farly) |
| Subtitle | `subtitle.txt` |
| Primary category | Utilities |
| Secondary category | Entertainment (optional) |
| Content rights | Does not contain, show or access third-party content |
| Copyright | 2026 Humayoun Baig |
| Price | Free |

## Age rating

Answer **None / No** to every question: no violence, sexual content, profanity, drugs, gambling, horror, medical content, user-generated content, messaging, web browsing or contests. Result: **4+**.

## App Privacy

**Data Not Collected.** Saved TVs, pairing credentials and settings stay on the device. The Wi-Fi name is read on the device and never sent. "Share with Mac" goes device to device on the local network, and the developer cannot access it. "Send feedback" only opens a pre-filled GitHub issue in the browser, which the user posts themselves.

## Export compliance

`ITSAppUsesNonExemptEncryption = false` is set in Info.plist (standard TLS only), so no questions appear per build.

## App Review information

- **Sign-in required:** No.
- **Contact:** your name, phone and email.
- **Notes:**

> Farly is a remote control for smart TVs on the same Wi-Fi network (Roku, Samsung, LG webOS, Android TV / Google TV). No account is needed.
>
> If no TV is on the review network, tap "Preview the pad" on the home screen to try the full remote, keyboard and settings without a TV.
>
> Permissions: Local Network is used to find TVs and send them commands directly. Location (When In Use) is used only because iOS shows the current Wi-Fi name only to apps with location access; Farly uses the Wi-Fi name to show the TVs saved on this network. Location is never stored or sent anywhere.
>
> Farly has no server, analytics or ads. Brand names are used only to say which TVs it works with; Farly is not affiliated with those companies.

## Version 1.0

- **What's New:** `release_notes.txt` (not shown for a first release).
- **Build:** pick the latest TestFlight build (1.0.0 (202611296) or newer).
- **Release:** "Manually release this version" lets you choose the day it goes live after approval.

## Before you press Submit

- README notes a Paris company already uses the Farly name. Check the trademark first.
- Try the latest build on a real iPhone with a real TV, including switching to another app and back (PR #25).

## Mac (macOS 1.0.0)

Same app record as iOS, so name, subtitle, category, age rating, App Privacy, content rights, price and availability are shared.

- Listing text: `metadata/macos/en-US/` (Mac-specific description, keywords, promotional text).
- Screenshots: `screenshots/en-US/mac-*` (2880x1800), made from real menu bar panel captures on a brand backdrop. The Wi-Fi name and TV address are blurred.
- Review notes: explain the menu bar panel, Scan / Add IP / Import from phone, and that the remote needs a real TV on the network.
- Build: 1.0.0 (202611296). Release: manual.
