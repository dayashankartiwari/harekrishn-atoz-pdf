# ScanFam agreed design (v1.2.27)

## Reference
- Design canvas: https://claude.ai/artifact/DmK4PVX6cfkR9Y8qeqvSi6
- Style N: pastel gradient background, frosted glass cards, pastel icon tiles, blue-violet call-to-action card, floating pill bottom bar.
- Default theme Light. Dark and System in Settings.

## Splash
- Sample: ~/scanfam-previews/Splash-current-with-tagline.mp4
- Keep the current animation in lib/design/scanfam_mark.dart unchanged (printer pops in, page slides out, ScanFam rolls into the label, light blinks then stays green).
- Below the logo: "ScanFam" (bold, large), then "Documents made easy" (bold, dark navy, 17 px). Gap between the two doubled (about 12 px).
- No white or dark flash before the splash. Start on the pastel background.
- Startup delay is 3.8 seconds so the tagline finishes fading in.

## Bottom bar
- Sample: ~/scanfam-previews/Bottom-bar-4-tabs.png
- 4 tabs: Home, My Files, Tools, Settings. No centre camera button.
- Curvy outline icons: house with arched door, open folder, four rounded squares, classic gear.
- Active tab: soft pill behind the icon, icon lightly filled. Light and dark variants.

## Welcome tour
- Sample: ~/scanfam-previews/Tour-G-scan-sort-find-sign-convert-protect.mp4
- 6 pages: Scan, Sort, Find, Sign, Convert, Protect.
- Big coloured word, paper cards, Skip, language button, Continue / Get started, dots.
- Scan: scan bar, cards drop in scattered. Sort: cards snap into a grid. Find: search "invoice" types, one card grows with a tick (search pill spaced away from the cards). Sign: signature draws itself. Convert: PDF, DOC, TXT chips pop in. Protect: cards dim, padlock closes.
- Reduced motion: still frame.

## Camera
- Layout: ~/scanfam-previews/Camera-new-layout.png
- Top row: cross, Auto/Manual, flash, grid. Zoom pill (1x) and resolution picker.
- Modes: QR Code, Documents, ID Card, Passport, Signature, Receipt, Math.

## Speed fix (crop to editor)
- Analyse a smaller copy (about 1600 px) of each page.
- Save at 90 percent quality instead of 95.
- Prepare pages in parallel with per-page progress.

## Build rules
- One APK at the end, v1.2.27+46, signed and verified.
- No commit or push until asked.
- Translations are not native-reviewed.
