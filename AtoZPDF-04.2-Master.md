# Harekrishn AtoZ PDF — Revision 04.2 master brief

Use this document as the sole design and execution brief for Revision 04.2. It replaces prior prompts. The existing Flutter project contains the approved AZ Ribbon + Frame logo. Both videos are optional. All necessary interaction details are below.

## Work in two stages with one review

**Stage A — do this first.** Inspect the current checkout, affected routes and available assets read-only. Confirm the branch is feature/ui-revision-04 and preserve the local Revision 04 and 04.1 edits. Create one lightweight, self-contained HTML preview outside the app source, with seven labelled views at the same phone scale. Reuse existing assets and synthetic documents. Use one shared layout and local SVGs. No external services, image-generation calls or multiple design alternatives. Show these views together in one review:

1. Startup with the corrected centred logo and footer.
2. Tools with the three rows specified below.
3. Complete illustrated icon sheet showing actual in-app sizes and Home shortcuts.
4. Crop with four corners, four edge handles and all five actions.
5. Filters with visible previews and Original selected.
6. Adjust with sliders, Reset, Cancel, Apply and Apply to all.
7. Review with three pages, Add images and Convert to PDF.

Make Next → Filters → Adjust → Apply → Done → Review clickable in the preview. Include a short implementation plan and likely sources of each measured wait, separating evidence from hypotheses. If a preview cannot be rendered locally, provide the working HTML and disclose that. Limit the written summary to 150 words. Stop for my approval. Do not edit app files, install packages or run builds during Stage A.

**Stage B — only after I approve.** Implement the approved design in the existing branch, measure and verify all sections below without more phase approvals. Preserve the app identity, existing local work, SSD paths, signing and package IDs. No Git reset, commit, push, publishing, uninstall or clearing user data. Do not stage private videos or local signing files. Keep updates brief. Report actual blockers without claiming tests passed if they did not run.

## Existing behaviour to protect

Keep Home / + Create / My Files, header Search, the current Settings and app lock. Keep original colour, neutral adjustments and OCR off for new scans. Preserve the existing save-before-OCR fallback for ordinary documents and never expose unprotected intermediate copies of protected files. Retain direct trash controls with exact Undo, immediate Recents refresh, Android double-back at Home only, saved language, all 16 locales and iOS navigation. Keep the editor background graphite and glass confined to the dock and sheets.

## 1. Reproduce before editing

The reference is 1000072841.mp4. The current recording is 1000072848.mp4. Use the following descriptions if the recordings are unavailable. Do not add either video or any private document from it to Git, tests or promotional material. Use synthetic receipts and letters.

| Recording | Time | What matters |
|---|---|---|
| Current | 00:13–19 | Tools still includes App lock, Safe, Open a file, To TXT, Word-style editor, Write by hand, Smart mask and Math solver. Icons are small outlines on largely empty tiles. |
| Current | 00:30–52 | After three photos are chosen through + → Photos to PDF, a spinner fills the screen for approximately 20 seconds. |
| Current | 00:52–01:37 | Crop appears before its image, controls are dimmed for part of the time and the proposed crop sometimes cuts through the page. This interval includes user interaction. |
| Current | 01:38–02:21 | Preparing page 1, 2 and 3 blocks review for roughly 43–45 seconds. |
| Current | 02:22–02:27 | Review opens. Filters are buried in the editor reached by tapping a page. |
| Reference | 00:31–37 and 00:42 | Large image, blue four-corner crop, edge handles, small page counter, Left / Right / Auto Crop / No Crop / Next. |
| Reference | 00:38–40 and 00:54–62 | Image above an always-visible strip of real filter previews, page arrows, rotation, Adjust and Done. |
| Reference | 01:05–01:24 | Two-column page review with Add Images and Convert to PDF. |

Treat these as video observations. Verify code causes with traces. Check the installed build and branch first. Trace Home → Photos to PDF, + → Photos to PDF, More → Photos to PDF, Add page, Open file → images and camera separately. Previous fixes to edit_page.dart did not establish that the + route was fixed. Inspect library_page.dart, import_session.dart, crop_page.dart, edit_page.dart, multi_page_review.dart, imaging.dart and platform picker callbacks or their current equivalents. Remove competing handlers. Use one session with stable page IDs and one ordered draft.

## 2. Exact screen order and controls

**Choose photos → Crop → visible filter previews → Review → Convert to PDF → Save → viewer.**

Match the reference placement, proportions, action order and movement between states. Use the app's own icons, strings and real images. Exclude ads, upsells and rating prompts. Keep the user in one opaque session. Never push Home, a nested generic editor, an empty crop frame or a blank loading route between steps.

### A. Crop

- Graphite full screen with a compact top bar. Back, current image name with ellipsis, pencil to rename. Use a friendly fallback such as Page 1 if the original name is not available. No repeated “Crop 1 of 3” header and second counter.
- Size the photo to the largest contained rectangle with room to grab edges. Keep landscape images landscape. Place a single dark translucent “‹ 1/3 ›” control at the lower centre, away from handles. Swiping at base zoom or tapping arrows changes the page while retaining its state. With one page show 1/1 without arrows.
- Bottom row in order: Left, Right, Auto Crop, No Crop, Next. Use labelled icons and a filled blue Next. Use compact translated labels with accessible full names. Keep controls clear of system gestures.
- Next opens the filter screen immediately on the current page for one OR many images. Never loop through N compulsory crop screens. No Crop restores whole image. Untouched pages retain the full original unless the user explicitly accepts an edit. Next accepts the visible crop for the current page only. A user can swipe to correct another crop or return from filters. Keep the five controls. Use the one-time inline hint “Next opens filters”.
- Show four round corner handles, four pill edge handles and a thin blue outline. Use small visible handles with enlarged invisible touch areas. Drag a corner independently. Drag an edge to move both ends together. Display a magnified loupe away from the finger. Do not let a swipe change pages while a handle is active.
- Compute the initial suggestion from a reduced, orientation-corrected image. Validate convexity, non-crossing corners, minimum area, boundary support and confidence. Include difficult cases such as patterned fabric, shadows, faint page borders, sideways photos and screenshots. If uncertain, select the full image and let the user tap Auto Crop. Never silently keep a thin strip or partial-page result. If the user starts dragging, ignore late automatic results. Reset and Undo must work.
- Store corners normalized to oriented source coordinates. Invert the actual letterbox/zoom transform for drag positions, map points correctly through 90° turns, and apply perspective correction at final resolution. Never repeatedly encode the cropped JPEG. Preserve annotations by mapping their coordinates or warn before accepting a destructive crop.

### B. Filters — essential screen

- This screen must appear as soon as Next is pressed, including through the + route. Do not require Review → tap page → Filters. Reopening a page from Review goes directly here with a Crop shortcut.
- Header: Back to crop, compact editable filename, crop icon and trash. Keep Mark up accessible as a contextual action without displacing the reference bottom controls.
- Main region: large corrected image on near-black, pinch zoom and press-and-hold original comparison. Put one “‹ 1/3 ›” pill near the bottom of the image. Never duplicate the page counter in the header.
- Immediately below: one horizontal filmstrip of ACTUAL previews of this page. Always expanded. Start with Original, Enhance, Grayscale, B&W and Clean. Show approximately five previews at normal phone width, each roughly 56–64 logical pixels wide, with its short caption on a small bottom band. Indicate selection with a crisp blue border and highlighted caption. Never show stock icons in place of processed thumbnails. Build from a single tiny preview, independently of the full-size render.
- Bottom row in order: Left, Right, Adjust, Done. Use a blue outlined Done pill. Adjust opens a compact panel with brightness and contrast, Reset, Cancel, Apply and explicit Apply to all. Keep all previously working manual controls reachable. New pages always start in Original with no automatic tonal changes. Scope changes to the current page by default.
- Done takes the whole draft to Review immediately. Do not perform a full-resolution batch render on Done. Preserve state for every page on Back, Next, Done, rotate, reorder, add and delete. Do not show the old generic Crop / Rotate / Filters / Mark up toolbar as the landing screen.

### C. Review and output

- Match the reference two-column page grid. Show a short editable document title, clear page numbers, true page proportions, a single Add images tile, separate trash and drag controls, and a fixed Convert to PDF button. Show trash on each page and in the editor. Undo restores the page at its original index with all edits. For the final page offer Add page, Cancel or Discard draft. Never delete the gallery original or overwrite an existing PDF on discard. Preserve edits on all other pages when adding new ones. Adding photos starts on the first newly added page.
- Keep one compact Save sheet with filename, page count, My Files destination, collapsed PDF options and one Save button. Retain Fit/A4, margins, compression, password and optional OCR. Keep JPG/PNG in Export a copy. Show Saved in My Files only on successful write. On failure preserve the draft. Avoid repeated format choices. Save to the library once, open the actual viewer and refresh Recents. If usable, show the output size beside the saved page count. Do not show an estimate as final.
- Keep original colour and sharpness in generated PDFs. Retain the existing safeguards for masks, encryption and searchable text. Keep OCR off by default. Do not rasterize an existing text PDF merely to view it.

## 3. Tools and icons

Default Home to Scan / Photos to PDF / Merge / More. Preserve three valid custom pins. More stays fixed in fourth place. More opens one screen. Use exactly these nine positions where supported. Do not append a fourth group, a More tools bucket or Jump to menu. Never add a fake capability.

| Section | First | Second | Third |
|---|---|---|---|
| PDF tools | Compress PDF | Merge PDFs | Sign PDF |
| Convert | Photos to PDF | PDF to images | Extract text |
| Scan & protect | Scan ID | Scan QR | Protect PDF |

Render each category as a heading with a row of three actions. Compress, Merge and Sign form the first row. Use the same icon asset for the same action on Home and Tools.

- Move Safe to My Files and App lock to Settings → Privacy. Open file and ordinary camera scan already live in Create. Keep Translate, editable text and Save as TXT inside the extracted-text result. Combine Smart mask and manual masking under document privacy. Place handwriting and math, if retained, in Settings → Optional utilities. Keep data and older links functional.
- Never expose Crop, Rotate, Filters, Edit pages, Reorder, Mark up or similar controls as standalone cards, pins, global search suggestions or a fallback catalogue. Apply an explicit curated list across all surfaces instead of displaying all registry items by default.
- Replace the tiny thin outline glyphs. Aim for compact, filled, two-tone illustrated objects with a common 48 × 48 SVG viewBox, consistent optical weight and minimal internal whitespace. Render a 36–40 dp visible object on Tools and 30–34 dp on Home. Soft neutral surfaces, 14–16 dp radius, little or no border. No outlines inside outlines, glowing icon boxes, emoji or tiny text strings.
- Scan uses blue scanner corners and a sheet. Photos to PDF uses a coral folded page with photo inset. Merge uses overlapping amber sheets and a clear joining arrow. Compress uses a teal sheet and inward arrows. Sign uses a violet nib and ink stroke. PDF to images uses a photo emerging from a sheet. Extract text uses framed text lines. Scan ID uses a two-tone ID, Scan QR a legible locator pattern, Protect PDF a lock on a page. More uses four solid rounded squares.
- Keep toolbar glyphs simple and monochrome. Preserve the approved AZ app logo. Check icons in both themes at actual device size. Use “Home” or the existing brand heading once. Remove the redundant Quick actions heading if it provides no control.

## 4. Speed is a release requirement

- Measure on release or profile hardware. Instrument picker return, file access, first preview painted, first enabled controls, edge detection, perspective preview, filter strip ready, Done to review, PDF generation and disk write. Separate picker/cloud wait, deliberate user input and actual app processing. No filenames, private image data or OCR text in logs.
- Inspect eager _normalizeAll, full image byte lists, serial decode/encode, EXIF rotation, full-resolution edge detection, per-page perspective loops, thumbnail generation and blocking build methods. Verify bottlenecks rather than assuming a cause.
- Keep source file references with durable session access. Load current preview first using a decoder that actually downsamples where possible. Do not await full normalization of every selected photo. Queue adjacent previews with bounded concurrency. Display available pages progressively. Keep editing responsive while detection runs. Offer cancel and retry on failure. Never draw crop handles before the image is ready.
- Keep rotations, quad, filter parameters and overlays as reversible metadata. Cache bounded thumbnails by stable page ID and edit revision. Invalidate only changed pages. Cancel stale jobs. Keep UI-thread work light. Avoid full bitmaps moving repeatedly between isolates. Use an efficient native or optimized implementation for expensive transformations if profiling supports it.
- Render full quality once per changed page at final save, or reuse an already valid render. Pass unmodified compatible originals through when safe. Do not trade away clarity, orientation, masking or OCR accuracy for timing. Avoid generating the PDF a second time for ordinary sharing.
- On the Motorola Edge 60 Stylus, test the same three local high-resolution photos three times. Report before/after median and worst timings. Goals: first usable preview under 1.5 s from local picker return, filter previews under 500 ms from Next, review interactive under 500 ms from Done, three unmodified local JPEGs saved in under 3 s. Measure edited pages separately. These are targets, never claim them from a Mac storage microbenchmark.

## 5. Mandatory startup alignment correction

The Motorola recording 1000072848.mp4 at approximately 00:03–00:04 shows a dark frame, then the entire branded splash shifted left. On a 1080 px wide recording the visible logo and footer appear centred around x=300 instead of x=540. Home then briefly shows empty shortcut tiles. Correct layout and handoff while retaining the approved AZ logo and branding. This section overrides any earlier request to leave startup unchanged.

- Inspect startup_splash.dart, main.dart, brand_mark.dart and native launch resources. Verify parent constraints in the actual startup route. Check for a shrink-wrapped Stack or Column, a positioned child sized only to its content, and asymmetric padding inside assets. Measure before assuming the cause.
- Give the Flutter splash full viewport constraints using a full-size Scaffold body and SizedBox.expand or equivalent. Use Stack with a full-size centred logo layer. Position the footer independently with left and right set to zero and a centred Column. Never centre the logo and footer together as one vertical group. No hard-coded screen coordinates or device-specific offsets.
- Centre the visible AZ mark horizontally and vertically in the viewport. Centre the entire progress track, Harekrishn AtoZ PDF title and Scan. Edit. Share. tagline on the same horizontal axis. The moving fill can be asymmetric. Use equal horizontal padding, centred text and one bottom safe inset with 36–48 logical pixels of breathing room. Preserve legibility without clipping at large text sizes. Use a responsive fallback for short landscape screens.
- Keep the graphite #101319 background continuous. Match the native and Flutter mark positions and apparent size. Check Android legacy and Android 12+ launch themes and iOS storyboard. Prevent blank transitions, sideways movement, double splash and empty shortcut tiles. Prepare only the small launch and first visible Home assets early. Do not add another timer or block startup on document processing. Respect reduced motion and authentication.
- Add geometry tests for the actual splash at 320, 390 and 600 dp widths, portrait and landscape, asymmetric insets, RTL and enlarged text. Assert logo, progress track and text centres are within 2 logical pixels of the viewport horizontal centre on portrait phones. Capture a real cold-start recording and inspect native launch, mid-animation and first Home frames. Include a corrected splash preview in the design review. A static mockup alone cannot verify the handoff.


## 6. Evidence required before handoff

1. Test the + path first. Select three images → crop page one → Next → see filter previews without an extra tap → change page two only → Done → reorder → delete and Undo → Convert to PDF → Save → reopen and inspect output. Repeat with Home, More and Add images. Test a single image, ten images, low-confidence crops, rapid page switches and cancellation.
2. Assert exact visible tool IDs and absence of stale pins. Test transforms after rotation, a handle drag at zoom, preserving manual edits against late detection, filter isolation, no blank crop and no whole-batch render on Done. Retain all previous regression coverage that still applies.
3. Verify small screens, large type, RTL, translated labels, light/dark contrast and safe insets. Run scoped formatting, flutter analyze, flutter test and git diff --check. Build and verify a signed release APK in a new rev04.2 folder without touching earlier artifacts. Verify iOS compilation where available.
4. Deliver actual screenshots of Tools, Crop, Filters, Review and Save. Provide a continuous hardware recording and timing table if connected. Otherwise identify unverified checks explicitly. Include build path, digest and unresolved regressions. Do not call the observed delays fixed without measurements. Leave the changes uncommitted.
