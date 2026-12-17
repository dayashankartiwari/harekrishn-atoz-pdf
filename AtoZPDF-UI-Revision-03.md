# Harekrishn AtoZ PDF — UI Revision 03

## Instructions for Antigravity

Implement this revision directly in the existing Flutter project after the developer has saved Revision 02. This document is the complete brief. No patch, ZIP, HTML preview or additional prompt is required. Inspect the current source and implement the changes, then test and report results.

Stay on feature/ui-ux-redesign. Check git status and the latest commit before editing. Preserve local changes. If Revision 02 still has uncommitted application changes, identify them and pause for its checkpoint. The presence of this new brief alone should not block work. Do not commit, tag, reset, push or publish. Keep the existing SSD environment, signing, package IDs and storage formats.

## What changes from Revision 02

| Area | Revision 02 | Revision 03 |
|---|---|---|
| First launch | Welcome and language selection | App icon during startup, then Home. Respect the existing app lock |
| Home shortcuts | Four tools and a separate Import action | Two rows of four illustrated shortcuts including direct photo and file access |
| Recent files | Flat list | One grouped document panel with readable previews and quick actions |
| Tools | Open outline icon grid | Rounded tiles grouped by task with colourful illustrations |
| Visual identity | Mostly outline icons | Illustrated tool icons shared throughout the app, simple navigation icons |

Keep this revision focused on startup, Home, Tools and their shared icons. Preserve the crop flow, editor, filters, OCR, export, file management, security and first-use tool guides. Do not add converters, ads, accounts, cloud services or unrelated features.

## 1. Launch straight into Home

- Trace main.dart, onboarding.dart, the lock gate and native splash resources. Remove the welcome requirement from normal startup for both new and returning users. Keep language selection in Settings. Honour the saved language, otherwise use a supported device language with the existing fallback.
- Show the actual AtoZ app icon centred on solid graphite #151924 while the app initializes. Use the same artwork and background for Android legacy launch resources, Android 12+ splash themes and the iOS launch storyboard. Check the Android icon mask and iOS aspect ratio.
- Avoid a second splash, artificial timer, fake progress bar, tagline or white flash. If initialization continues after native launch, keep the same visual frame until ready. Surface an actionable retry if initialization fails.
- Open Home as the first ordinary screen. When app lock is active, authenticate before rendering any file names or thumbnails. Preserve pending imports and recovery flows. Resuming the app should retain the current task.

## 2. Home layout from top to bottom

Use home_screen.dart and existing navigation callbacks. At a typical 390 logical pixel width, use 16 px side margins and 12–16 px vertical gaps.

1. **Header.** Show a compact brand mark, the localized Home title and a Settings gear. Keep Search only in the bottom dock. Respect status bar and camera cutouts.
2. **Shortcuts.** Use four columns and two rows on standard phones. Centre a 30–34 px illustrated icon inside a 54–58 px circular surface. Place a 12–14 px medium-weight label below. Align icon centres and label baselines. Make the entire cell tappable.
3. **First row.** Keep the four saved shortcuts in the user's order. For a new profile use Extract text, Compress, Sign PDF and Merge PDFs. Keep customization available through a clearly labelled overflow action.
4. **Second row.** Use Image to PDF, Open file, Scan ID and All tools. Connect each to its existing action. All tools selects the existing Tools tab. If a shortcut is already pinned or unavailable, fill its place from other supported actions. Deduplicate by underlying workflow including photo aliases. Ensure both gallery and file import remain easy to reach.
5. **Recent panel.** Use one surface with 22 px top corners. Display Recent and View all in a single header. Show the newest documents first. Each row has a portrait preview using contain fit, file name, localized page count, date and size, then Share and overflow. Keep favourite, rename, move and delete actions available where supported. Respect protected-file restrictions. Use subtle separators and no nested cards. On narrow screens move Share into overflow if needed.
6. **Empty state.** Show a small original document illustration with “Your scans will appear here” and a short hint pointing to Scan or Image to PDF. Use real data only. Keep the dock clear of the last row.
7. **Dock.** Retain Home, My Files, central Scan, Tools and Search. Keep translucent glass on this dock and active sheets. Highlight the selected tab and preserve tab state. Keep the scan action visually prominent without covering content.

## 3. Illustrated icon family

Audit the tool registry and implement one shared mapping by stable tool ID. Use original bundled vector assets with consistent proportions, rounded corners, a restrained second shade and a recognizable silhouette. Use the same artwork for each action in Home, Tools, Search and guides. Keep ordinary controls such as Back, Settings and overflow as simple line icons.

| Action | Artwork | Colour |
|---|---|---|
| Image to PDF | Folded PDF sheet with small photo | Coral #FF606D |
| Scan | Four scanner corners and horizontal beam | Blue #598CFF |
| Open file | Open folder with paper insert | Gold #FFBC47 |
| Scan ID | ID rectangle with portrait and two lines | Teal #28C4AE |
| Extract text | Framed text lines and cursor | Turquoise #32BFAE |
| Compress | Document with inward arrows | Coral #FF606D |
| Merge | Two offset pages joining | Orange #FF9748 |
| Sign PDF | Fountain pen nib and signature | Violet #A785FF |
| Protect | Closed padlock with keyhole | Blue #598CFF |
| All tools | Four coloured shapes | Blue, teal and violet |

Cover every existing tool, including those outside this table. Avoid emoji, repeated generic PDF symbols and external network assets. Prefer existing SVG support and declare a direct dependency if importing it. Register assets in pubspec.yaml. Add a brief pressed state and respect reduced motion. Provide accessible names and avoid duplicate screen reader announcements.

## 4. Tools catalogue

- In tools_screen.dart retain the Tools heading and Jump to navigation. Organize supported actions once under Create, Organise, Edit, Read and convert, and Protect. Keep existing localized categories where equivalent. Hide empty sections.
- Use three columns on normal phones, two for narrow screens or larger type and four or more where space permits. Use 10–12 px gutters, 16–18 px corner radii and a 36–40 px illustration centred above the label. Use equal row heights calculated from the longest translated label. Let the grid reflow at high text scale.
- Keep the entire tile tappable. Preserve first-use guidance, Pin to Home and How to use through long press and an accessible alternative. Avoid a duplicate Pinned section, promotional banners and unsupported actions copied from reference apps.

## 5. Colour and spacing

| Element | Dark | Light |
|---|---|---|
| Background | #0E111A | #F5F7FB |
| Recent panel and tool tiles | #1E2433 | #FFFFFF |
| Shortcut circles | #242B3C | #E8EEF8 |
| Primary text | #F4F6FC | #172033 |
| Secondary text | #B4BED1 | #526079 |
| Selected control | #8BB5FF | #2057BB |

Use shared theme tokens scoped to these screens. Keep the graphite document editor unchanged. Use a 26–28 px semibold page heading, 18–20 px section headings and 15–16 px file names. Avoid decorative glow, gradients behind text and heavy borders. Use at least 48 logical pixels for touch targets. Check contrast, RTL, all 16 languages and text scaling. Localize new strings using the existing translation system.

## 6. Acceptance checks and handoff

- Add regression tests for clean startup into Home, locked startup without exposed content, saved language, unique shortcut actions, All tools navigation, icon coverage and recent files with zero, one and multiple pages.
- Check widths of 320, 390 and 600 logical pixels, light and dark themes, long translated labels and 200% text size. Verify the last item scrolls above the dock. Review visual differences before updating only intentional golden snapshots.
- Check on Motorola Edge 60 Stylus when connected and on an iPhone simulator where available. Test cold launch, resume, import from photos, crop, edit and export. Confirm no Home flash between Crop and Editor. Keep user files intact.
- Use the configured SSD tools. Run flutter pub get, format changed Dart files only, then run flutter analyze, flutter test and git diff --check. Resolve regressions and rerun affected checks.
- Build a release APK with flutter build apk --release using existing signing. Verify the actual signing certificate before calling it distribution-ready. Never generate keys or silently use debug signing. Check for debug banners and added watermarks. Run flutter build ios --simulator --debug on macOS.
- Return a concise summary with screenshots of launch, Home and Tools, the actual APK path, test and build results and anything unverified. Clearly distinguish mockups from device screenshots. Leave the changes uncommitted for review.
