# Harekrishn AtoZ PDF — Revision 04
## A simpler journey from photos to a finished PDF

You are the Flutter engineer and product designer working on the existing Android and iOS app in Antigravity. Implement this brief in the live project. Treat the reference as a demonstration of good interactions. Create an original visual identity. This document is self-contained.

### Definition of success

A first-time user can choose three photos, correct one sideways page, change their order, save a single PDF and share it without opening a tool catalogue or choosing a file format. A returning user can find and share yesterday's PDF straight from Home. A user who only wants to rotate one page never needs to leave the document or pick the file again.

### What to take from the supplied two-minute recording

| Approximate time | Observed interaction | Decision for this app |
|---|---|---|
| 00:09–00:22 | Home, tool tiles, file previews and a central plus | Keep the clear document list and central action. Retire the large grid of competing tools. |
| 00:23–00:30 | Gallery marks selected images in order and shows an import count | Carry the selected order through to the final PDF. Use the native picker when it meets the need. |
| 00:31–01:03 | Full-page crop, rotation, thumbnail filters and adjustments | Keep the document large. Make corrections optional. Avoid forcing a trip through every page. |
| 01:04–01:24 | Page overview with thumbnails, removal and adding a missing page | This is the central screen for multi-page creation. Preserve the draft when adding a page. |
| 01:25–01:39 | Filename, paper size, compression, margins and preview | Put common choices first. Reveal specialist options on request. |
| 01:46–02:04 | Finished PDF preview, Share, Open, system share sheet and Files | Confirm success with a real preview and two obvious next steps. |

Exclude the ad interruptions, rating prompts, repeated plus buttons, generic “Tip” dialogs, automatic enhancement, and unrelated post-save feature promotions. Never use the recording's private documents as assets or fixtures.

## 1. Start from the merged project safely

Inspect git status, current branch, origin/main and the actual code. Revision 03.1 was merged via PR 1. Use a new feature/ui-revision-04 branch based on the up-to-date origin/main if available, or continue that branch if it already exists. Preserve uncommitted local Android and Xcode settings, backup files and user work. Use a separate worktree if switching would overwrite edits. Do not reset, clean, force, commit, push, change credentials or alter app IDs. Keep existing SSD paths and caches. No dependency upgrades without a specific need.

Read the tool registry, dispatch, shortcuts, app shell, document viewer, import session, crop, editor, export, storage, localization and lock code before changing layout. Compare the actual registry with the inventory below. Identify duplicate routes and any missing capabilities. Record a short implementation plan and then implement, test and refine. An explanation alone is insufficient. Do not rebuild the project from scratch.

## 2. Replace the dashboard with two destinations

**Bottom navigation** — Home on the left, a central Create action with a plus, Files on the right. Create opens a sheet and never becomes a selected tab. Restore the previous tab and scroll position on dismissal. Put a localized accessible label on the plus. Use restrained translucent glass only on the dock and sheets, with an opaque high-contrast fallback. Clear the gesture inset and give the last row bottom padding.

**Home** — At 390 logical pixels, use 20 px side insets. Place a 28 px Home heading, one Search action and Settings in the safe header. Directly below, one compact row of four labelled actions. Default to Scan, Photos to PDF, Merge and Compress. The four positions are editable through Settings → Home shortcuts. Allow only tasks that make sense before choosing a file. Respect valid existing pins. Preserve old preferences and map aliases, filling vacated positions without duplicates. On small screens or large text wrap to two columns. No second row, separate Import button, search field, welcome banner, stats or suggestions.

**Recent** — Start directly below the shortcuts with “Recent” and “View all”. View all selects Files. Show a continuous list with real uncropped page thumbnails, title, compact localized detail such as “3 pages · 842 KB · Today”, Share and overflow. Keep the overflow button reachable and move Share there on narrow screens. Display at least three whole rows on a 390 × 844 screen at standard text size when available. Open the viewer on row tap. For a new user show one quiet line, “Your saved PDFs will appear here.” Keep creation actions visible. Never populate fake files. Surface a recoverable draft only when one genuinely exists.

**Files** — All documents, favourites and folders using the actual storage model. Keep Safe visibly accessible and locked. Support sorting, selection and useful bulk actions. Show Merge only with two or more eligible PDFs. A search icon here opens the same search as Home. One search control per visible screen. Search results prioritize documents and authorized OCR matches. Never index locked content into public results. Keep a secondary path to uncommon actions via Create → More actions. Remove global Tools and Search tabs.

**Create** — Show Scan document, Photos to PDF, Open file and Scan ID in a short list. Add More actions as a compact final row. The primary Home shortcuts are direct accelerators. Both entry points must use the same code path. More actions is one compact list for remaining independent jobs with a clear input, such as Merge PDFs, Compress PDF, Extract text and Scan QR code. No nested catalogue or repeated editor buttons. Avoid making a user who already has a file open select it again.

## 3. Give each capability a clear home

Keep stable IDs, existing permissions, translations, stored references and working handlers. Remove redundant entry points without deleting capabilities. Use one central action definition with supported input, allowed surfaces, label, icon and dispatch. Check eligibility at runtime. Do not leave obsolete actions in pinning, suggestions or global search. Redirect older deep links into the relevant context.

| Existing IDs | New placement and behaviour |
|---|---|
| scan_doc, take_photo, id_card | Scan opens the camera directly. Keep ordinary photo capture and ID as named modes. ID shortcut selects that mode. |
| import_photos, images_to_pdf, open_file | One Photos to PDF flow for gallery aliases. Route an opened PDF to the viewer and images to review. |
| edit_pages, reorder_pages, extract_pages | One Pages view inside a document. Enable drag reordering, accessible Move earlier/later and Extract selected pages. |
| rotate, crop, enhance | Select a page and tap Crop or Filters. Include one-tap 90° rotation in the page toolbar and Undo. Never advertise Rotate, Crop, Enhance or Edit pages as standalone utilities. |
| add_text, edit_text, highlight, sign_pdf, write_hand | One Mark up tray with labelled actions. Distinguish text overlays from editing recognized text. If handwriting recognition has a separate input workflow, keep it accessible from text actions. |
| merge_pdfs, compress_pdf | Home shortcuts and relevant document or selection actions. Preselect current documents. Show output size only when known. |
| export_jpg, export_png, save_text, watermark, protect_pdf | Viewer → Export or Save a copy. A single format selector and relevant options. Offer watermark or password only for supported output formats. |
| extract_text, translate, rebuild_doc | One Text flow. Recognize on explicit request, then offer Copy, Translate and existing editable-document actions. Do not imply full PDF text editing where unsupported. |
| mask_details, find_sensitive | One document privacy flow with review before applying changes. Do not call a visual overlay secure redaction. Verify exported pixels, selectable text and metadata before making privacy claims. |
| open_safe, app_lock | Files → Safe and Settings → Privacy. Never ordinary tool cards. |
| scan_qr, solve_math | QR in camera modes or More actions. Keep math in a secondary utilities section of More actions, out of core PDF screens. |

## 4. Make the page review experience the centre of the app

**Happy path** — Home → Photos to PDF → select images → review → Save PDF → Share. With the system picker excluded, target three in-app taps from Home to a saved multi-page PDF including the final Save confirmation. Never force a filter, tutorial, login or page size decision.

1. Keep one opaque import session from selection through review. Show the first usable preview promptly and load the rest in order. No Home flash, blank editor or “No pages” between steps. Cancelling the picker while adding pages must return to the prior draft.
2. For one image, show one large preview with optional edits. For multiple images, start in a two-column contact sheet with consistent portrait frames, true page aspect ratios, page numbers, drag handles and one Add page tile. Keep a sticky “Save PDF” action clear of the grid. Use a short editable title such as “Scan 17 Dec 2026”. Tapping a page opens it at full size. Do not require Next for each unmodified photo.
3. Full-page view uses a graphite canvas, Back, page position and Done. Put Crop, Rotate, Filters and Mark up beneath the image. Only the active tool expands. Retain real filter thumbnails, adjustment reset, comparisons and magnification. A single tap rotates 90° clockwise. Scope edits to this page by default. Offer Apply to all only for appropriate adjustments. Done returns to review at the same page.
4. Select for multi-page operations. Show only relevant actions such as Rotate, Extract and Remove. Reorder with drag or accessible buttons. Undo accidental deletion. If the final page is removed, offer Add page or Discard draft. Never let Save create an empty PDF. Warn before discarding unsaved work.
5. Respect prior edits in existing documents. Keep original colour, neutral adjustment and no automatic cleaning on every new page. Edge detection may suggest a crop. Preserve the full photo until accepted. Never auto-apply B&W or remove faint text and coloured stamps. Keep native scanner output under review for baked-in enhancement.
6. Existing PDF viewer opens for reading with Share, Pages, Mark up and More available. Do not flatten a text PDF just to display or reorder pages. Preserve existing searchable text and vector content wherever supported. If a transformation is lossy or affects an existing signature, explain it and make a copy. Never silently overwrite the original.

## 5. Save once and make the result obvious

- Save PDF opens one compact sheet. Show editable filename with extension handled once, page count, destination “My Files” and a primary Save button. Default to original quality, fit to image without stretching, no new margins and OCR off for new scans. Keep the keyboard closed until the user edits the name.
- Expand “PDF options” for page size, margins, orientation, compression, password and searchable text. Show a preview for layout changes. Reuse working controls. Implement Fit and A4 first if missing. Preserve aspect ratio, centre the image and never clip content. Do not display unsupported settings or dummy switches. Make advanced settings reversible.
- Keep Save to Files on iOS and Save to device on Android distinct from app storage. On success show a real first-page preview, filename, page count, size and accurate storage location with Share and Open. Offer Save a copy in the overflow or system share sheet. If the external picker is cancelled the in-app document must remain available. Share must use the already generated file.
- Preserve Revision 03.1 saving before OCR for ordinary files. If password or Safe protection was requested, keep intermediates protected and never expose an unprotected copy in Recent or fallback. Preserve existing OCR for unchanged pages and do not reintroduce masked text. Progress must use actual stages. Guard double taps, clean temporary files and support recovery after failure. Say “Saved in My Files” only after a successful write.
- If OCR fails after ordinary saving, say “PDF saved. Text recognition didn’t finish.” Offer Retry. If a file write fails, keep the draft with a specific retry action. Never navigate away on failure.

## 6. Visual direction and interaction details

- Aim for a quiet, precise document library. Let real paper thumbnails, clear type and aligned rows carry the design. Use platform typography and existing theme tokens. Dark canvas #101319, surface #1A1F29, text #F2F4F8, secondary #AAB3C1, accent #90B4FF. Light canvas #F7F8FA, surface #FFFFFF, text #17202E, secondary #536174, accent #2555BF. Keep editing canvas #161920. Check actual contrast for selected and disabled states.
- Use 4/8/12/16/20/24 spacing, 20 px section titles, 16 px document titles and 13 px metadata at normal scale. Give document previews approximately 48 × 64 px and generous vertical padding. Use thin separators and consistent baselines. No individual card around every row. Use one strong primary button per active surface.
- Retain the best illustrated SVGs for the four shortcuts. Normalize visual weight, internal padding and perspective. Use simple 22–24 px outline icons for controls, 48 px touch areas and visible labels for unfamiliar actions. Avoid emojis, glowing gradients, decorative blobs, repeated nested panels and visual clutter.
- Keep native app-icon launch directly into Home after required authentication. No forced delay. Preserve language preferences, all 16 translations, plural forms, RTL and accessibility. Keep optional contextual help. Use a brief inline hint for unfamiliar gestures. Never interrupt a first scan with consecutive help sheets. Preserve manual How to use and previously dismissed tips.
- Keep transitions short, approximately 150–220 ms, respect reduced motion and avoid animation during heavy processing. Use a subtle haptic cue on successful reorder or capture. Keep glass effects bounded to prevent excess rendering.

## 7. Delivery and evidence

1. Capture current Home, Files, review, editor and save screens with synthetic documents. Implement one complete photo-to-PDF journey first. Inspect its rendered screens before migrating the remaining actions. Fix clipping, low contrast and duplicate controls before proceeding.
2. Test small and standard phones, tablets, dark/light themes, long translations, RTL and 200% text. Test TalkBack/VoiceOver labels, back gestures, keyboard, safe areas and touch targets. Inspect goldens before accepting changes.
3. Automate the three-photo workflow. Select A, B, C. Rotate only B, move C first, remove A, add D, then save. Verify C, B, D in the PDF, correct rotation, original colours, one library entry and successful reopen. Cover cancellation, missing file, duplicate name, no storage, protection, lock, OCR failure and share cancellation. Verify that every former registry ID still has an accessible route and no contextual-only action leaks into Home or More actions.
4. Measure release performance on the Motorola Edge 60 Stylus and paired iPhone if reachable. Compare three runs for one 12 MP photo and a ten-page batch. Track time to first preview and full Save tap to usable PDF. Aim for under two seconds for a single unedited image with OCR off. Do not claim a storage microbenchmark measures the full journey. Bound preview memory, reuse unchanged PDF bytes and keep heavy processing off the UI thread.
5. Format changed files only. Run flutter analyze, flutter test and git diff --check. Build a release APK using existing signing, check the certificate and non-debuggable flag, and stage separately from Revision 03.1. Build iOS where available. Never publish or alter signing. Explicitly identify any hardware-only checks still pending.
6. Return before and after screenshots, a short recording of the finished workflow if possible, an action placement table, test results, measured timings, actual artifact paths and remaining issues. Distinguish widget renders from real device captures. Leave all work uncommitted for review.
