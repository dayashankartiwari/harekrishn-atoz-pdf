# Harekrishn AtoZ PDF — Revision 04.1
## Correct the installed experience

Implement this correction in the existing Flutter checkout on feature/ui-revision-04. It supersedes conflicting Revision 04 instructions. Preserve uncommitted work, signing, IDs, user data, original image colours, OCR safeguards, privacy and the approved AZ Ribbon + Frame logo. Do not reset, commit, push, publish or clear app data. No new branding exercise. Inspect the live routes and handlers, then implement and verify. No additional planning approval needed.

### Evidence from the Motorola recording 1000072845.mp4

- 00:03–05 shows a brief blank dark frame then Home. The approved branded loading composition is absent in this launch. Determine whether this was a cold or warm start through testing.
- 00:05–10 shows Scanner, Photos, Merge PDFs and Mask details. Tools are buried inside +. The Create sheet shows untranslated openFile text.
- 00:13–23 shows Crop 1 of 2 immediately after gallery selection. The forced step still exists.
- 00:23–45 shows Review with both Edit and Create PDF, a second editor with a checkmark, then another crop screen. A crop message reports that annotations were removed.
- 00:47–56 shows Export with format chips and Share, system sharing, then another screen with Share. A raw savePhone label appears.
- 00:57–61 shows an empty Recent panel immediately after save. My Files contains the PDF. Returning to Home makes it appear. The recording ends at the launcher without a visible exit hint.

These observed behaviours matter more than prior completion summaries. Trace all entry points. If the recording is unavailable locally, use these observations. Test the release APK built from this branch and distinguish it from older packages with the same version. Use a unique artifact filename and record SHA-256.

## 1. Restore discovery without bringing back 33 tiles

Home has ONE row by default, in this order: Scan · Photos to PDF · Merge · More. More is always visible, labelled, fixed last, and opens Tools directly in one tap. Use a distinctive four-square icon. Never hide it under +, Settings, overflow, a horizontal scroll, or pin customization. When space is limited use a 2×2 layout. Keep the existing Home / + / My Files dock. The plus opens only creation choices. Remove the nested More tools row there.

Allow the first three positions to be customized with eligible standalone tasks. Deduplicate photo aliases and migrate saved pins without letting an old fourth pin displace More. Preserve the former fourth preference for recovery. Never default Mask details to Home. Use the same Photos to PDF label everywhere. Replace the large empty Recent box with a short hint and working Scan or import guidance. When populated, use an aligned, flat recent list.

Tools is a full screen with Back and a clear Tools heading. Use a compact three-column grid, consistent illustrated icons, quiet surfaces, short labels, no long descriptions or repeated Pinned group. Keep Compress in the first visible row. Example arrangement, only when supported:

- PDF tools — Compress PDF, Merge PDFs, Sign PDF
- Convert — Photos to PDF, PDF to images, Extract text
- Scan and protect — Scan ID, Scan QR, Protect PDF
- Other supported standalone tasks — Translate or Mask details if they can start with a file picker. Keep specialist utilities at the end.

Each task works directly. Open the picker with valid input types then take the user to the actual operation. For PDF to images, choose JPG or PNG inside that flow. Keep one registry and shared handlers. No standalone Rotate, Edit pages, Crop, Filters, Reorder, Add text, Highlight, or Settings tiles. Keep these functions available in context. No fake capabilities. Preserve old links.

## 2. Make photo import and editing feel like one task

Trace Home, Create, Tools, scanner and Add page separately. Remove mandatory crop from every ordinary gallery route, including legacy callbacks and plugin settings. Keep edge detection optional. Native scanner capture may include its own correction stage. Never repeat that correction automatically.

- One photo opens directly in a full-size preview. Show Save PDF as the primary action and a clearly labelled Add page option. Adding another image switches to review without losing edits.
- Two or more photos open immediately in Review pages in selected order. Show a two-column thumbnail grid, page numbers, one visible trash button per tile, separate drag handles, and a single Add page tile. No competing Edit button or duplicate + Add header. One lightweight hint says “Tap a page to edit · Drag to reorder”. Use one sticky Save PDF action with page count.
- Tapping a thumbnail opens that page. Header has Back, “2 of 3”, trash and Done. Keep Undo/Redo reachable in a compact contextual row when edits exist. Remove the filename from this toolbar. Done applies edits to the draft and returns to the same position in Review without saving, exporting or opening another editor.
- The canvas occupies the available centre. Use four evenly spaced labelled actions — Crop, Rotate, Filters, Mark up. Remove the editor More button by assigning its remaining capabilities to the correct context. Never show filter thumbnails until Filters is active. Show one tray at a time. Adjust belongs in Filters. OCR and password belong in save options.
- Crop uses the same canvas and shows only Reset, Detect edges and Apply. On Apply return directly to the same page. Preserve edits by transforming annotation coordinates where supported. If an operation will discard marks, warn BEFORE applying and allow Cancel. Never silently lose signatures or masks. Disable page swipes while drawing, cropping or zoomed in.
- Preserve immediate deletion, exact Undo, last-page handling and original source safety. Guard repeated taps. Do not destroy the previous saved PDF if a draft is discarded.

## 3. Replace Export with one short save interaction

For ordinary creation use Review or single preview → Save PDF → compact Save sheet → Save → PDF viewer. Do not push a generic Export route or a success screen after saving. Use the same handler for single and multi-page documents.

The sheet contains only:
1. “Save PDF” and a dismiss control.
2. A prefilled editable filename with one .pdf suffix. Keyboard stays closed until tapped.
3. A small line such as “2 pages · My Files”.
4. A collapsed “PDF options” row with a concise summary such as “Original quality · Fit to image”.
5. One full-width “Save” button.

Keep the document visible above the sheet. No format chips, password inputs, save-location decisions or Share button on the initial sheet. Expand options inline for supported page size, margins, orientation, quality, protection and optional searchable text. Keep OCR off by default for new scans. Text, PNG and JPG belong in viewer → Export a copy. Make Compress a setting, never a second PDF format. Adapt to keyboard, safe areas and large type. Cancel returns to the unchanged draft without writing a library entry.

On successful write, open the real saved PDF with a brief “Saved in My Files” confirmation. Keep Share visible in the viewer and Save to Files / Save to device accessible in its menu. Sharing and cancelling Share must return to the same viewer. Back returns to the originating screen with no stale editor, no duplicate success screen and no repeated export. Distinguish app storage from an external copy. Reuse the saved PDF for sharing. Preserve staged writes, optional OCR recovery and password/Safe protections. For existing documents keep the appropriate save or copy behaviour.

Publish the completed document once to the shared library state before showing the viewer. Invalidate thumbnail caches on a changed revision. Home and My Files must immediately agree after return without switching tabs, restarting or polling. Exclude protected content. Prevent older async refreshes from overwriting newer results. Show errors in place and preserve the draft if writing fails.

## 4. Fix branded startup

Inspect Android launch themes including Android 12+, splash artwork, activity startup, Flutter initialization order, startup_splash.dart, main.dart and the iOS launch storyboard. Verify the icon resource points to the approved AZ artwork and that the initialization widget actually paints on a release build.

Keep the native launch background #101319 with matching centered artwork. Transition seamlessly to one matching Flutter composition with centered AZ scanner mark, thin blue indeterminate line, Harekrishn AtoZ PDF and Scan. Edit. Share. near the bottom. Use an actual visible first Flutter frame before replacing it with Home. Run initialization concurrently. For fast cold launches allow a brief branded entrance and transition of roughly 600–800 ms total including time already spent showing branding, without a second timed wait. If loading takes longer, continue until ready and provide Retry on failure. Respect reduced motion. No fake percentage, white/blank frame, repeated logos, splash on resume or premature exposure of protected files. Preserve biometric lock and pending file opens. Verify a cold start separately from warm resume.

## 5. Android Back behaviour

At Home root only, first Android system Back shows “Press back again to exit” for two seconds. A second completed Back within that interval returns to the launcher via normal platform navigation. Do not kill the process. Reset on timeout, backgrounding, navigation or interaction elsewhere. Support both gestures and navigation buttons with Flutter PopScope or the equivalent supported by this SDK. A cancelled predictive gesture does not count. Close keyboard, sheet, search, selection or nested routes first. My Files Back returns to Home. Respect unsaved changes. Do not intercept the system Home gesture. Keep iOS native navigation.

## 6. Verification before declaring completion

- Fix untranslated identifiers, including openFile and savePhone. Check all 16 languages, long labels, light and dark, 320/390/600 widths and 200% text.
- Add regression tests for More with legacy pins, direct Tools access, absence of page operations in Tools, one and two image imports via each entry point, no automatic crop, editor Done, deletion and Undo, save cancellation, duplicate taps, save then immediately visible Recents, one share handoff and Android Back expiry.
- Run flutter analyze, flutter test and git diff --check. Produce a signed release APK in a distinct rev04.1 folder with the existing signing configuration. Verify iOS compilation when available.
- Record a real cold launch and the following continuous journey on Motorola Edge 60 Stylus when connected. Home → More → Tools → Back → Photos to PDF → two images → Review → edit page 2 → Done → Save PDF → Save → viewer → Share → cancel → Back → verify Recent → Back twice. Also test opening an existing PDF. Check no forced crop, hidden tools, duplicate dialogs or missing pages.
- Provide the recording or clearly label hardware checks pending. Report the exact release APK path, digest, tested device, visible before/after differences and outstanding defects. Widget goldens alone cannot confirm startup, system Back or native sharing. Leave changes uncommitted for user review.
