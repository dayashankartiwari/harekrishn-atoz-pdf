# ScanFam agreed design (v1.2.35)

## Reference
- Design canvas: https://claude.ai/artifact/DmK4PVX6cfkR9Y8qeqvSi6
- Style N: pastel gradient background, frosted glass cards, pastel icon tiles, blue-violet gradient buttons, floating pill bottom bar.
- Default theme Light. Dark and System in Settings.
- Icons: the canvas icon set in `lib/design/sf_icons.dart` (`SfIcon`). Use a Material icon only when the set has no match.

## One look on every screen
- The global theme in `lib/main.dart` styles the back button (rounded glass), bold titles, list rows, tab bars, pop-up menus, inputs and buttons. Screens do not restyle these.
- Cards and rows use `NGlass`, `NIconTile`, `NSheetRow`, `NSheetTitle` (`lib/design/n_widgets.dart`, `n_sheet.dart`).
- Every file imports Material from `package:material_ui/material_ui.dart`, never `package:flutter/material.dart`. Mixing them breaks theme lookup and shows grey blocks in release builds.
- Text size follows the phone but is capped at 115 percent, so labels never break into pieces.
- Reduced effects (Settings) turns glass, blur and shadows into solid panels.

## Splash
- Keep the animation in `lib/design/scanfam_mark.dart` unchanged.
- Below the logo: "ScanFam" (bold, large), then "Documents made easy" (bold, 17 px, 12 px gap).
- Animation is 4.6 seconds, startup delay 4.8 seconds. Native launch screen is solid pastel, so there is no flash.

## Bottom bar
- 4 tabs: Home, My Files, Tools, Settings, with curvy icons.
- A raised gradient "+" button sits in the middle, with no label.
- "+" opens the Add sheet: Camera, Gallery (Photos on iPhone), Files.

## Home
- Six tiles: Camera, Gallery (Photos on iPhone), Files, Sign, Merge, Text.
- Camera opens the camera. Gallery and Files open their pickers directly.
- Empty state: "Nothing here yet. Tap + to scan or add."

## Names by phone
- Android says "Gallery". iPhone says "Photos". One word per phone, no notes or brackets in the app.
- Files is always "Files". My Files is always "My Files".

## Camera and QR
- Top row: cross, Auto/Manual, flash (grid on the camera). Zoom pill (1x) and resolution picker in the middle.
- Bottom: gallery, shutter, tick.
- Camera modes: QR Code, Documents, ID Card, Passport, Signature, Receipt, Math.
- QR / barcode and the Math camera are the same camera screen (`CameraPage`, `lockedMode`) without the mode strip, on Android and iPhone. QR Auto reads live frames at once, Manual reads when the shutter is pressed. High / Medium / Low works on both phones. No separate QR screen exists.
- Opening or sharing a PDF, Word or picture file with ScanFam (Open in / Share) copies it to the inbox queue and the library page imports it, on Android and iPhone.
- Closing the camera on lock or app switch waits until it is closed, and only one start runs at a time.

## Math solver
- Text box, then four options in one row: Write, Camera, Gallery (Photos), Files. Then Solve.

## Welcome tour
- 6 pages: Scan, Sort, Find, Sign, Convert, Protect.

## Settings
- Rows put the value under the title, so long values and large fonts never wrap the title.
- "Recognition Script" has a capital S.

## Build rules
- One APK at the end of a request, signed and verified. Never for partial work.
- No commit or push until asked.
- Translations are not native-reviewed.
