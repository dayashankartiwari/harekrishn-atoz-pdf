# Store forms for ScanFam (answers to fill in)

Based on what the v1.2.44 build contains. Check each answer once more against the store's own form on the day you submit, because the forms change.

## Google Play: Data safety

| Question | Answer | Why |
|---|---|---|
| Does the app collect or share user data? | Yes (only the item below) | ML Kit sends diagnostics to Google |
| Personal info, financial info, health, messages, contacts, location | Not collected | None are read |
| Photos and videos | Not collected | Pictures are processed on the phone and never leave it. Sharing is done by the user |
| Files and docs | Not collected | Same |
| Audio | Not collected | The microphone permission is removed in this build |
| App activity, web browsing | Not collected | No analytics code |
| App info and performance (Diagnostics) | Collected, not shared with others, optional: no | Google ML Kit sends performance data and error codes (per Google's ML Kit disclosure) |
| Device or other IDs | Collected for the model download features (Translate, Handwriting) | ML Kit uses a Firebase installation id for model download (per Google's disclosure) |
| Is all data encrypted in transit? | Yes | Google states HTTPS |
| Can users ask for data deletion? | Not applicable: no account and no data held by you | Uninstall removes local data |
| Privacy policy URL | Required: put the published link to `docs/PRIVACY-POLICY.md` | See "Hosting" below |

## Google Play: other forms
- Target audience: 13 and over. Not designed for children.
- Ads: No ads.
- App access: no login needed.
- Permissions declaration, no special permission is used. Camera, Photos (READ_MEDIA_IMAGES for the camera preview picture) and biometric are normal runtime permissions. Be ready to explain READ_MEDIA_IMAGES: "shows the newest photo on the camera screen button". Google restricts broad photo access, so if review objects, remove the thumbnail feature.
- Content rating questionnaire: a tool app, no violence, no user content sharing between users.
- Permissions that other libraries add and that stay: INTERNET, ACCESS_NETWORK_STATE, WAKE_LOCK, RECEIVE_BOOT_COMPLETED, FOREGROUND_SERVICE, USE_FINGERPRINT, WRITE_EXTERNAL_STORAGE (Android 9 and below only). They come from Google and androidx libraries, mainly for model downloads.

## Apple App Store: App Privacy ("nutrition label")
| Item | Answer |
|---|---|
| Data used to track you | None |
| Data linked to you | None |
| Data not linked to you | Diagnostics (performance data) if you keep ML Kit on iOS |
| Privacy policy URL | Required |

Usage texts already in Info.plist: Camera, Photo Library, Photo Library Add, Face ID.

Apple also expects a privacy manifest file (`PrivacyInfo.xcprivacy`) in the app. The project has none. The Google ML Kit pods carry their own, but the app should declare its own required-reason API use. It needs a file added in Xcode and a check on a Mac or in the iOS CI job. It is not done yet.

## Hosting the privacy policy
Both stores need a public web link. This repository is private, so GitHub Pages cannot serve it. Options: a free Google Sites page, a public GitHub repo with Pages, or any website you own. Paste the text of `PRIVACY-POLICY.md` and fill in the name, email and date placeholders first.

## Licences
The app has an Open source licences screen (Settings). Nothing else is needed for the packages checked.
