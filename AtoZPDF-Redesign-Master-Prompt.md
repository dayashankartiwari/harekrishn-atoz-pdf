# Harekrishn AtoZ PDF — Flutter redesign master prompt

## Instructions for the IDE agent

Work as a senior mobile product designer and Flutter engineer in the current repository. Implement the redesign in code. Start with a short audit and an ordered plan, then proceed through the work without waiting for routine approvals. Keep the app runnable between stages. Produce a usable app on Android and iOS, a small reusable design system, tests and honest verification notes. A proposal or static mockup alone is insufficient.

**Product goal** — A first-time user can scan a document or import a file immediately. A returning user can resume a document, search inside a scan, extract text or meet an upload size limit without learning PDF terminology. The document is the focus. Glass belongs around the controls.

**First complete demonstration** — Import three photographed pages, correct their order, recognise English or Hindi text, save the PDF, find it by a word on page two, export a copy under 500 KB if achievable and reopen the original. Demonstrate cancellation and recovery when a target is impossible.

## 1. Source of truth and boundaries

Use the current checkout after the user's rollback. The reviewed archive was harekrishn-atoz-pdf-main.zip, Flutter package pdf_maker, version 1.0.12+14, 29 Dart files, with both android/ and ios/. Older README text describes split repositories. Inspect the current tree before acting. Ignore old redesign assumptions and never merge old snapshots over this checkout.

- Expected Mac folder is /Volumes/MacProjects/Projects/Antigravity/harekrishn-atoz-pdf. Work from the root containing pubspec.yaml. Respect instructions in the checkout. Record git status, branch and initial test failures. Preserve existing working changes. Use an existing development branch or create a local redesign branch from the intended working tree if on main. No destructive resets, device wipes, publishing, automatic commits or pushes.
- Preserve package name, product name, app IDs, app icon unless explicitly approved, signing, startup recovery, storage format, locks, user files, preferences, existing localisations and platform integrations. Do not import private keys or add credentials. Never request passwords in chat.
- Inherit PATH, PUB_CACHE, GRADLE_USER_HOME and ANDROID_HOME from the IDE. The user already has external-SSD tooling. Do not reinstall SDKs, change shell profiles, move the project, or hardcode machine paths in Dart. Keep dependencies pinned. Use built-in Flutter controls first.
- Inspect the Android release-key assertion in android/app/build.gradle.kts. If it blocks debug builds without a signing key, scope validation to release tasks, keep release signing mandatory and test both paths. Never use a debug key for distribution. Do not change signing settings to fix cosmetic issues.
- Preserve free, local use without an account. No promotional banners, fake subscription stars, nonfunctional controls, sample documents in production, analytics or silent network uploads. A successful build does not establish feature parity.

## 2. Interaction references and original direction

Use the following public references for product decisions. If the three supplied Adobe Scan screenshots are available, inspect them for dark-surface contrast, aligned coloured icon tiles and the elevated capture control. The specification is sufficient without those images. Create original UI and assets. Avoid third-party logos or pixel-for-pixel copying.

| Reference | Useful pattern | Application here |
|---|---|---|
| [Adobe Scan on iOS](https://www.adobe.com/devnet-docs/adobescan/ios/en/manage.html) | Actions on recognised content in preview | Let people copy or translate selected text in place. Keep important actions next to the preview. |
| [PDF Expert](https://support.readdle.com/pdfexpert/en_US/tips-and-tricks/create-your-own-toolset) | Favourite tools | Let users choose and reorder four frequent actions without scrolling through the full catalogue. |
| [Genius Scan](https://help.geniusscan.com/document-management/organizing-documents) | Find documents through folders and tags | Show folders, favourites and filtering in Files. Add optional local tags without changing how originals are stored. |
| [iLovePDF Mobile](https://www.ilovepdf.com/mobile) | Clear individual tasks such as compressing and signing | Use verb-first tool titles and bring the user directly to the correct file picker or action. |

In the reference screenshots, repeated “Try now” buttons compete for width, a large header takes space and a floating bar covers the bottom row. Fix all three. Keep the floating glass appearance, give the full row a single tap action and calculate the bottom inset from the real navigation height.

## 3. Visual template — dark ink, frosted glass, blue and sea green

Aim for a calm workspace where real paper thumbnails stand out. Use a neutral ink canvas, one diffused blue highlight behind the top third and one low-opacity teal edge glow. Keep the document itself opaque, sharp and colour accurate. Avoid noisy textures, moving backgrounds, rainbow gradients, giant marketing cards, decorative charts and excessive shadows. Use the same component geometry in both themes.

### Colour tokens

Create an AppTokens ThemeExtension alongside ColorScheme, then remove scattered palette indexing. Use sRGB hex values as starting tokens. Validate the final composited colours on each surface.

| Role | Dark | Light |
|---|---|---|
| Canvas | #090F19 | #F3F6FA |
| Opaque panel and fallback | #131E2D | #FFFFFF |
| Raised surface | #1B2A3D | #E9EFF7 |
| Primary text | #F4F8FF | #101B2C |
| Supporting text | #B5C3D6 | #475970 |
| Divider | #314054 | #D6DFEB |
| Primary action | #76B8FF | #1558C8 |
| On primary | #07192D | #FFFFFF |
| Capture and success | #5ADBC1 | #006D5C |
| OCR and translation | #5ED6ED | #00697B |
| Edit and sign | #C2A4FF | #6941B9 |
| Protect and warning | #F5C273 | #885000 |
| Destructive action | #FF9299 | #B42335 |

- Primary actions are blue. Green identifies capture and successful states, cyan text recognition, violet editing, amber security. Blue covers files, organisation and export. Use red only for errors and destructive choices. Never use colour as the sole cue.
- Keep the original GlassBackground and GlassCard API compatible while refactoring lib/ui.dart. Current GlassCard blurs every tile at sigma 14. Implement three material levels. The canvas uses a static gradient. Scrolling rows use translucent painted fills with a fine border. The floating dock and active sheet use a tightly clipped BackdropFilter at sigma 14–18. Avoid overlapping live blurs. Use a dark #132033 fill at about 84% opacity or white at 88%, with a white rim at 12% dark or a slate rim at 14% light. Tune after checking real screenshots. Use opaque backgrounds with reduced transparency, high contrast or a user-selected reduced-effects option.
- Use native system typography with appropriate script fallback. Retain the bundled Noto assets for document generation. Type scale in logical pixels, size/line height/weight: page title 28/34/700, section 19/25/650 or 600, tool title 16/22/600, body 15/22/400, metadata 13/18/400, navigation 12/16/500. Respect system font scaling. Use sentence case. Avoid all-caps dashboards and low-opacity grey captions.
- Layout spacing scale 4, 8, 12, 16, 20, 24, 32. Horizontal margin 16 below 360 logical pixels and 20 on standard phones. Use 12 between cards, 24 between sections, 8 between heading and content. Radii 12 on icon tiles, 18 on cards, 24 on sheets, full pill for the dock. One restrained shadow per floating element. Keep ordinary rows flat.
- Use one rounded outline icon family. Prefer built-in outlined Material glyphs with matching filled active variants where available. Map by semantic ID, never list position. Use a 24px glyph on a 44px tinted tile with a 48px minimum touch area. Use scan corners for capture, a document with lines for text extraction, inward arrows for compression, a pen nib for signing, overlapping files for merge, scissors for extract, a shield for protect and a folder for Files. Verify glyphs exist in the installed SDK. Avoid emoji icons and icon-only ambiguity.

### Motion that communicates state

| Event | Response |
|---|---|
| Press and release | 0.98 scale or soft tint over 90–120 ms, restore on cancel |
| Select tab | 180–220 ms moving highlight, matching filled icon and visible label |
| Scan captured | Short thumbnail transition into the page tray, one light haptic if enabled |
| Pin shortcut | Star fills, announce new state, offer Undo |
| Save or export | Real progress, then checkmark and a useful Open or Share action |
| Error | Preserve entered values, explain the cause and offer a specific recovery action |

Use implicit animations and disable unnecessary motion when requested. Avoid idle icon loops. Guard against double taps launching two cameras, saving twice or opening duplicate sheets.

## 4. Screen-by-screen construction

### Navigation and first run

Use four persistent destinations plus one action, visually ordered **Home · Files · Scan · Tools · Search**. Settings moves to a gear at top right. Scan opens the camera directly, with an accessible source menu available beside the shutter for imports. If the native scanner cannot host custom UI, provide these alternatives in the app before entry and on permission failure. Preserve the existing camera, scanner and file picker routes. Cancelling restores the previous tab and scroll position.

Create a floating glass dock inset 16 horizontally, 10 above the bottom safe area. Nominal body height 68, central scan button 56 with a 10px rise, five equal touch columns. Highlight only the current destination. At large type expand or adapt the navigation while keeping labels accessible. Account for the existing global SafeArea in main.dart exactly once. Add enough end padding for the full dock, raised button and 16px clearance. Hide the dock in the editor, scanner and focused text entry. Honour Android back, iOS edge swipe and unsaved changes. Close Safe and clear protected previews on leaving Files even when tabs remain mounted.

Replace the multi-step welcome with a short first-use panel. “Scan, edit and share PDFs” plus “Scan a document”, “Import a file” and “Explore tools”. Default to the supported device language on first launch with a visible language selector. Preserve saved language, theme, onboarding completion and LockGate. Request permissions in context. A returning user goes straight to their existing workspace after authentication.

### Home — layout target at 390 logical pixels

1. Align everything to x=20 and x=370. Header contains the existing product mark, “Harekrishn AtoZ PDF” and Settings. Avoid a second oversized “Home” heading. Shorten only the visible title if necessary and retain the full accessibility label.
2. A 48px search field reading “Search files, text or tools” enters Search with focus immediately. Preserve the typed query and a clean back path. The current read-only field just switches tabs.
3. **Quick tools** and a trailing **Edit** action. Four shortcuts in a 2×2 grid, each 169px wide at this size. Defaults: “Extract text”, “Compress PDF”, “Sign PDF”, “Merge PDFs”. Each has a leading tinted icon and aligned title, no tiny description. Minimum height 76. Each pair grows together to fit the longest translation. At narrow widths or large type use a single column. Provide an accessible reorder mode with Reset. Persist stable IDs.
4. A compact **Import** strip with “Photos” and “Files” on equal hit areas. Keep scanning prominent in the dock. Do not duplicate all eight existing starters on Home.
5. **Recent files** and **View all**. Use up to five real documents, portrait preview, name, page count, file size when known, date and one overflow menu. Display a neutral lock tile for protected items. “View all” opens Files with a clear recent sort. For an empty library show one useful card with “Your first PDF starts here” and “Scan a page” or “Import a file”. No fake activity.
6. At standard text on 390×844, the first document must be visible without scrolling. For tablet width ≥760 use a rail and two balanced panes with a maximum content width around 1120. Keep controls reachable in landscape, split view and narrow windows.

### Card alignment rules

Use LayoutBuilder and constraints. For width W, inset M and gutter G, card width = (W − 2M − G) / 2. Replace the hardcoded 1.45 aspect ratio, Spacer-based positioning and fixed thumbnail heights wherever they clip content. Use equal vertical alignment for leading icons, titles, metadata and chevrons. Avoid intrinsic measurement of entire scrolling lists. Use a shared title baseline and content-aware row height or switch to a list. Use directional padding and start/end alignment. Keep filenames distinguishable when truncating, preserve extensions where practical and show the full name in details. Nothing overlaps the dock at the bottom.

### Tools — the main visual reference screen

Compact “All tools” title, “Search tools” field and horizontally scrollable chips for All, Scan, Edit, Organise, Convert, Text and Protect. Collapse the title on scroll. Show a small Pinned section only when useful. With All selected, group related actions into lightly frosted panels. A tool appears once per group, with an optional pinned shortcut. Filtering and clearing search preserve user context.

Each row has 14px horizontal padding, 12px vertical padding, 44px icon tile, 12px gap, flexible title and subtitle, 8px gap and 20px trailing chevron. Aim for 76–88px at default scale. Subtitles wrap naturally. Inset separators begin under the text. The whole row opens the tool. Long press or an accessible contextual menu pins it. No tiny nested “Try now” pills. Show a file picker or import choices when a tool needs a source. If a document is already open, pass it directly after checking permissions.

| Group | Actions that must remain reachable |
|---|---|
| Scan | Scan document, Take photo, ID card, Import photos, Open file, Scan QR code |
| Edit | Edit pages, Crop, Rotate, Enhance, Add text, Edit recognised text, Highlight, Sign, Watermark |
| Organise | Merge PDFs, Extract pages, Reorder pages, Compress PDF |
| Convert | Images to PDF, Export JPG, Export PNG, Save text |
| Text | Extract text, Translate, Rebuild document, Write by hand, Solve maths |
| Protect | Password-protect PDF, Mask details, Find sensitive text, Safe, App lock |

Trace every entry to a real callback. Do not claim full Word editing, scanned handwriting recognition or irreversible redaction from existing overlays. The current Split action selects pages for a new file, so call it Extract pages. A separate Split tool must actually produce multiple outputs.

### Files, search and settings

- Files supports All files, Favourites, Folders and Safe. Offer list/grid, sort by name/date/size, multi-select, move, rename, tag, share and confirmed delete. Reorder merge inputs before saving. Do not imply cloud backup. Store new pin, tag and recent IDs locally with backward-compatible defaults. Clean stale IDs. Preserve folders and actual page order.
- Search by tool synonyms, filenames and eligible OCR text. Reuse current search behavior and add result groups, short matching excerpts and direct page navigation where coordinates exist. “Shrink” finds Compress PDF, “combine” finds Merge PDFs, “read image” finds Extract text. Support localised aliases. Debounce around 200 ms and ignore stale responses. Never display a locked name, OCR match, preview or recent query from Safe outside authorised context.
- Settings groups Appearance, Language, Scan defaults, Text recognition, Export and Privacy. Make theme System/Light/Dark and reduced effects easy to reach. Reuse existing preference keys. No avatar, fake sign-in, empty cloud options or account wall.

### Capture, edit and preview

- Camera has close, flash when supported, live boundary overlay, one prompt, large shutter, import action and page tray. Keep native scanner controls on native screens. Show guidance only when detected, e.g. “Move closer”, “Hold steady” or “Too dark. Try the flash.” Handle unsupported simulator cameras with “Choose photos” and “Open a file”. Keep both sides of ID capture, retake, manual corners, add more, drag reorder and undo removal.
- Use one dark neutral work surface around a bright document. Top row contains Back, filename, Undo, Redo and Save, collapsing secondary actions on narrow screens. Bottom has a thumbnail strip and contextual tools for Pages, Mark up, Enhance, Text and Protect. Only display settings for the current selection. Protect signatures, highlights and masks when cropping or rotating. If a destructive crop loses overlays, warn before applying and support undo. Preserve zoom and active page on return.
- Viewer shows Document and Text tabs, “Page 2 of 5”, Search, Edit and Share. Let users copy or translate selected text. If no OCR exists, show “No text yet” with “Extract text”. Use contextual overflow for rename, protect and export. Keep preview and exported content consistent.
- Imported PDFs currently render to images in pickers.dart. Preserve originals. Inform users before conversion if forms, links, selectable text or signatures may be lost. Save changed imports as copies. Hand-drawn signatures are visual marks.

### Extract text and compression

- Promote OCR from an editor toggle to a main task. Sources include Camera, Photos, Files and Library. Reuse the ML Kit page and word recognisers in ocr.dart. Default to the last chosen writing system. Show “English and Latin scripts”, “Hindi and Marathi”, Chinese, Japanese and Korean where supported. UI language and recognition script are distinct. Test native model availability. If a model fails, offer another choice. Do not invent accuracy scores.
- Show progress by page with Cancel. The results screen offers Original and Text, with side-by-side Compare on larger displays. Allow editing corrections, copy, translation, sharing, TXT and searchable PDF export. Keep corrections separate if they cannot be mapped safely to the image. Never reuse stale OCR after masking, crop or replacement.
- Reuse export_dialog.dart's size loop and current 1/2/5/10 MB choices. Add 100/200/500 KB and a custom unit field. For strict portal limits use decimal bytes, explicitly state units, validate amounts and test boundary cases. Show actual original/result sizes, a preview and the target. Stop once a satisfactory result is produced. If impossible, offer the smallest measured result only after confirmation. Keep the original. Preserve passwords, safe OCR, resolution and visual masks. Test multi-image ZIP and iPad sharing.

## 5. Copy deck

Use these English defaults as the source for translation. Add keys to lib/l10n.dart with correct order for all 16 existing languages. Preserve RTL and plural forms. No concatenated English fragments. Track any strings needing native review. Use the person's action and outcome wherever possible.

| UI location | Label | Supporting copy or response |
|---|---|---|
| Import | Open a file | Choose a PDF or image from your device. |
| OCR | Extract text | Copy or translate words from a scan. |
| Merge | Merge PDFs | Choose two or more files and set their order. |
| Split selection | Extract pages | Save selected pages as a new PDF. |
| Target size | Compress PDF | Choose a file size for sharing or upload. |
| Signature | Sign PDF | Draw a signature and place it on the page. |
| Digital ink | Write by hand | Turn strokes on this screen into typed text. |
| ID capture | Scan an ID card | Place both sides on one page. |
| Masking | Mask details | Cover selected words or areas in the exported copy. |
| Zero results | No matches | Try a file name, a word in a scan or a tool. |
| Permission denied | Camera access is off | Choose photos or allow camera access in Settings. |
| OCR progress | Reading page {current} of {total} | Cancel |
| Size miss | Couldn’t reach {target} | Smallest result: {actual}. Save this copy? |
| Save failure | Couldn’t save changes | Keep editing or try saving a copy. |
| Save success | PDF saved | Open · Share |
| Delete | Delete “{name}”? | Use “Delete” and “Cancel”. Explain whether recovery is possible. |

## 6. Engineering plan

1. **Baseline.** Inspect project instructions, Git changes, pubspec, lockfile and both platform folders. Run flutter --version, flutter doctor -v, flutter devices, flutter pub get, flutter analyze and flutter test. Record existing failures separately. Capture current key screens with synthetic data. The snapshot only has a title test. Add meaningful regression tests first.
2. **Foundation.** In main.dart, ui.dart and small modules under lib/design/ introduce tokens, GlassSurface, ActionTile, ToolRow, DocumentRow, EmptyState, ProgressSheet and the dock. Preserve theme listeners and lock gating. Compare a real Home and Tools screenshot in both themes before propagating patterns. Correct clipping and visual imbalance in code.
3. **Routes.** Break library_page.dart into small screens incrementally. Map _starters, _addSheet, _actions, _home and _openDoc into a single registry of ToolSpec with id, titleKey, subtitleKey, category, icon, source types, search aliases, auth requirements and handler. Pins reference IDs. Reuse callbacks from Home, Search, Viewer and Tools. Avoid duplicating business logic or replacing the entire state-management approach. Do not couple colours to item order.
4. **Flows.** Migrate onboarding.dart, viewer_page.dart, edit_page.dart, export_dialog.dart, camera_page.dart and crop_flow.dart. Preserve rebuild_page.dart, ink_page.dart, math_page.dart, qr_page.dart, translate_page.dart and their underlying operations. Keep heavy work off the UI thread where supported. Use bounded page processing, lazy lists, thumbnail caching and cancel-safe async operations. Dispose controllers and check mounted after awaits.
5. **Persistence and privacy.** Keep Store, ScanDoc and PageSave compatible. The existing save path deletes assets before finishing replacement. Before changing writes, cover it with a synthetic legacy fixture and stage replacements in a sibling temporary directory. Verify output, swap with rollback, recover interrupted writes and avoid indexing temp files. Preserve page bases, overlays, IDs, timestamps, folder, lock flags and OCR. Never wipe real app data to fix a test. Enforce auth on every entry, including _actions document selection, merge, share and search. Hide private previews when backgrounded. A lock is not proof of encrypted storage. Never log actual document data, keys or OCR text.
6. **Test and iterate.** Test Android and iOS, then inspect screenshots and refine alignment, hierarchy, touch feedback and wording. Work through independent items even if signing or a device blocks one build.

## 7. Later enhancements, separated from this UI release

Document these as a backlog. Do not add empty tiles, misleading badges, subscriptions, Google credentials or new infrastructure in the redesign. Keeping an integration optional means local features work with no account.

- Drive with the system picker first. Support importing a user-selected PDF from a configured file provider and exporting a chosen copy using native Files or share flows. Verify availability on each OS. Dedicated Google Drive browsing, automatic backups and conflict resolution require a separate integration with explicit consent, provider configuration and private-file exclusions. Never describe system picking as automatic sync.
- Permanent redaction with flattened sanitised pixels, regenerated text and verification that hidden data cannot be recovered from export. Keep reversible masks clearly distinct.
- Book spine correction, whiteboard cleanup, duplicate suggestions, filename suggestions and a recoverable trash folder.
- Validate real Office exports, image-based handwriting recognition, local object cleanup and document Q&A separately. Verify output and model support before advertising them. Do not send documents to external AI services by default.

## 8. Acceptance tests and delivery

| Test | Pass condition |
|---|---|
| Geometry | Check 320, 360, 390, 430 and 768 logical pixel widths, landscape, keyboard, 100%, 130% and 200% text. No clipped labels, yellow Flutter overflow, blocked last row, double bottom padding or unreachable actions. |
| Appearance | Both themes and reduced effects. Contrast at least 4.5:1 for ordinary text and 3:1 for large text and meaningful controls against the actual composited backdrop. Keep focus, icons and text legible on bright thumbnails. |
| Accessibility | VoiceOver and TalkBack names and actions, target sizes, keyboard navigation, no gesture-only features. Test English, Hindi, Marathi and Arabic screenshots. Check every language key. |
| Discoverability | Scan is one tap from Home. Import is one tap to the source picker. OCR and Compress are one tap to the tool. Tapping a search result opens the right flow. No duplicate routes, inactive buttons or decorative chevrons. |
| Document integrity | Import, edit, merge, extract, save, cancel, force a failed save, reopen an old fixture, find text and export. Verify original checksums where originals must remain unchanged. Locked documents never leak through a shortcut. |
| Devices | Test the iPhone simulator plus Android debug build. Verify camera, real file providers, biometrics, sharing and OCR on physical devices when available. Mark unavailable checks pending. |
| Performance | Profile scrolling a long real-looking list with 100 synthetic records and previewing a multipage document on hardware. Compare before and after. Investigate jank and full-image decodes. Never claim release performance from simulator debug mode. |

Run applicable checks from the project root after each meaningful stage. Format only Dart files you changed. Do not silence diagnostics or modify tests merely to make them pass.

~~~sh
git diff --check
flutter analyze
flutter test
flutter build apk --debug
flutter build ios --simulator --debug
flutter devices
~~~

Use flutter run -d followed by a detected simulator or authorised device ID when testing interactively. Avoid committing IDs, provisioning files or machine settings. If a toolchain is missing, provide the exact failure and finish the platform-independent work.

At handoff include a short summary, changed files, before/after screenshots for Home, Tools, Files, OCR and Editor where available, test counts, build results, actual APK path if generated, open issues and exact run commands. Separate implemented and verified work from untested or deferred features. Keep docs/redesign-status.md current so another coding session can resume. Do not stop at a plan. Start by inspecting the current checkout now.
