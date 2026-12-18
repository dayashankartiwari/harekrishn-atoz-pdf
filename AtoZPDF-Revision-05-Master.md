# Harekrishn AtoZ PDF | Revision 05
## Antigravity implementation brief

Implement this in the existing Android and iOS Flutter app. This is the single current brief. The design is approved. Work in the order below, starting with correctness. No new planning round, mockup generation, video search or intermediate approval. The optional AtoZPDF-Revision05-Home-and-Tools.png is a visual reference only. This file contains the complete requirements.

### Work economically

- Confirm the working root and inspect git status, branch and relevant diffs once. The expected checkout is /Volumes/MacProjects/Projects/Antigravity/harekrishn-atoz-pdf on feature/ui-revision-04 with uncommitted 04–04.2 work. Stay on the current working branch if it contains that work. Never switch to main to start over. Preserve local Gradle, Xcode, signing, SSD cache paths, application IDs and user edits. No reset, clean, stash, commit, push, publish, uninstall or clearing app data.
- Use focused searches and read only relevant implementations and tests. Ignore old prompts, build directories and generated files except when checking specific outputs. Reuse the existing registry, state, components and packages. No broad rewrites or dependency upgrades. Keep a compact checklist in docs/rev05-status.md with completed work, actual tests and next unfinished item. Resume from it if interrupted.
- Run targeted tests during each change. Run the full suite and release builds once at the end, repeating only failed or affected checks. Do not regenerate all goldens. Do not paste code or build logs into chat. Limit routine updates to milestone summaries. Continue independent work if hardware, credentials or one converter are unavailable.
- No new backend, paid services, document uploads, mandatory accounts, ads, external analytics or automatic watermarks. Keep the existing offline features and all 16 locales. Do not remove code for working features merely to simplify navigation.

## 1. Fix crop loss before visual changes

In the Revision 04.2 recording, earlier pages appeared uncropped in Filters, Review and the exported PDF. The third page looked different. Treat that as a symptom. Reproduce it first with three distinct synthetic pages with coloured borders, corner markers and readable text. Trace all entry paths including Home, + Create, More, Open file, camera and Add images. Inspect import_session, crop_page, edit_page, multi_page_review, imaging and pdf_builder. Find where crop metadata is omitted, reset or superseded by an old preview.

Keep separate Crop and Filters screens backed by ONE editing session. Each imported occurrence gets a stable page ID, even when the same photo is imported twice. Store ordered IDs separately from page state. Each page owns its source, orientation, normalized crop quadrilateral, rotation, filter, adjustments, marks, signatures, OCR validity and revision. Never key edits solely by array index or filename.

- Save the current page's edits on gesture completion and flush pending changes before swiping, tapping arrows, Next, Back, Done, reorder, adding photos or starting export. Next must retain all edited pages even if the user only presses it on the last one. Restore exact handles when returning to Crop. Preserve untouched pages and original gallery images.
- Normalize orientation once. Map viewport coordinates through the real zoom and fitted image bounds. Transform corners and overlays consistently after rotation. Reject crossing or tiny quads. Run detection on a reduced preview and fall back to full image on uncertain boundaries. Late detection must never replace manual selection. Keep loupe away from the active handle and screen edges. No Crop resets only that page's crop.
- Feed Filters, thumbnails, Review, PDF generation and viewer from the same committed page state. Original means neutral colour while retaining the crop and rotation. Cache by page ID, revision and preview size. Ignore stale asynchronous completions. Do not silently discard annotations or expose masked content. Keep undo and redo consistent.
- Keep Crop controls Left, Right, Auto Crop, No Crop, Next. Next opens the current page's real filter strip immediately without mandatory confirmation of each page. Show Original, Enhance, Grayscale, B&W and Clean, with visible selection and a before/after hold gesture. Preserve faint ink, stamps and signatures. Adjust includes Reset, Cancel, Apply and opt-in Apply to all for tonal changes only. Never copy crop geometry across pages. Done returns to Review. No Home flash or blank canvas.
- Checkpoint the draft locally after meaningful changes using the existing protection model. Restore interrupted work without duplicating library entries. Delete temporary draft data after confirmed save or explicit discard.

### Direct drag reordering

Remove the small corner drag handle. Tap a thumbnail to edit. Long-press anywhere on its image, then drag to reorder. A normal vertical swipe scrolls. Use a subtle lift, light haptic where available, visible insertion gap, animated surrounding tiles and edge auto-scroll. Cancelled drags restore the order. Keep the trash target independent. Exclude Add images from reordering. Renumber immediately. Offer accessible Move earlier / Move later and the hint “Tap to edit · Hold and drag to reorder”.

Preserve visible trash buttons in Review and the editor, double-tap protection, Undo restoring position and all edits, and Add page / Cancel / Discard draft for the last page. Never save an empty PDF or remove the source photograph.

**Blocking regression test** — Import A, B, C. Crop each differently, switching by swipe and arrows. Rotate B and apply grayscale only to C. Press Next from C. Inspect all previews, return to A and verify its handles. Move C first by dragging its centre. Delete B, undo, add a fourth page and remove it. Save, reopen and rasterize the actual PDF. Assert C/A/B order, expected retained and excluded markers, rotation, colour and correct page count. Include duplicate-source pages and delayed detection. A widget-only test of selected filters is insufficient. If this fails, fix before claiming the revision is ready.

## 2. Save, file size and viewer

The observed three-photo workflow took about 27 seconds at Save and produced 32.9 MB. The viewer briefly went blank between pages. These figures are observations, not a diagnosis. Time file reads, orientation, decode, crop/warp, filters, encoding, PDF assembly, storage and first display separately. Record sizes at each stage using non-sensitive fixtures. Check inflated images, repeated passes, embedded duplicates and unnecessary first-save rebuilds.

- Keep the fast first preview. Use bounded, cancellable background work, downsampled previews, adjacent-page prefetch and revision-based cache reuse. For edited images combine transforms into one full-resolution rendering pipeline and encode once per required output. Reuse compatible source bytes only if all requested changes are respected. Avoid processing the entire batch in memory. Keep originals outside the distributed file when they could leak cropped or masked data.
- Offer Original, Recommended, Small and Custom. Original preserves resolution and colour. Recommended balances readability and size for new exports with a visible selection. Respect explicit saved preferences. Never silently compress a user-selected Original. Show estimated size only when measurable. For Custom support 100, 200, 500 KB, 1, 2, 5 MB and typed limits. Bound retries, measure final bytes and offer a legible alternative when a cap cannot be met. Verify text and signatures at zoom. Never promise an arbitrary size.
- Review has a single Convert to PDF action, followed by filename, page count, My Files, collapsed options and Save. Keep Fit/A4, margins, orientation, password and optional searchable text. Show immediate “Creating your PDF” with real stage and page progress, prevent duplicate submissions, and permit safe cancellation before commit. Preserve draft and offer Retry on failure.
- Keep OCR off by default. Persist ordinary documents safely before optional OCR, update the same record atomically and retain a usable PDF if OCR fails. Never expose a plaintext fallback for password-protected or Safe documents. Invalidate stale OCR after edits, particularly masks. Keep iOS recognition memory bounded.
- Show a ready first-page preview while the viewer renders. Keep a placeholder for the correct page during swipes, never display the previous page as the new one. Prefetch adjacent pages within a memory budget. Hide the Text tab when no text exists and expose Extract text in actions. Preserve zoom, share, export and print. Share the already saved file. Cancel sharing back to viewer. Refresh Recent and My Files together on success.

## 3. Approved visual direction

Keep the existing centred AZ ribbon inside scanner brackets, splash and app lock. Use the selected dark midnight glass design as the default visual reference. Retain system/light/dark preferences. Midnight navy #081A38 header, restrained cobalt highlight, deep translucent blue library, white titles, muted light metadata and cyan selected underline. Light mode retains the navy header with #F8FAFF library and dark navy text. Keep glass bounded to the library and dock. Use actual Flutter widgets and independent SVG assets. No screenshot backgrounds, decorative badges or mock documents in production.

**Home** — AZ mark and AtoZ PDF at left, one Search and Settings at right. Two aligned rows of four shortcuts, with More fixed last. This replaces the old four-slot restriction.

| 1 | 2 | 3 | 4 |
|---|---|---|---|
| Scan | Photos to PDF | Merge PDF | Compress |
| DOCX to PDF | PDF to JPG | Scan ID Card | More |

Use the layout above for defaults. Preserve valid personalized shortcuts, avoid duplicates and allow reset. Use large illustrated coloured squares, consistent optical weight, short captions below and no nested cards. Blue scanner, coral image sheet, amber merging pages, teal compression arrows, blue Word sheet, violet image, turquoise ID and green four-square More. Preserve meaning across screens. Use a tiny direction arrow or destination badge to distinguish opposite conversions.

Below use one continuous panel with Recent, Favourites, Folders and a remembered list/grid toggle. Show real thumbnails, filename, localized count and size, star and overflow. Use subtle dividers, a helpful empty state and no duplicated actions. Keep the floating Home / + Create / My Files dock clear of content. Preserve Android double-back at Home only. Keep Safe inside My Files and App lock in Settings. Fix catConvert and audit visible localization keys. Ensure readable contrast, safe areas, 48 dp targets, screen-reader labels, RTL, reduced motion and large text. Reflow when necessary.

## 4. More opens All tools directly

Use four clearly labelled sections in the approved order, four columns on normal phones and responsive wrapping. This replaces the former nine-tool cap. The following 19 tasks are the complete target. Reuse one handler per workflow from Home, Tools and document context. If a file is open, reuse it. No standalone Crop, Rotate, Filters, Reorder or other minor page operations.

| Section | Tools in order |
|---|---|
| Convert (7) | Image to PDF · DOCX to PDF · PPT to PDF · PDF to JPG · PDF to Word · PDF to PPT · PDF to Text |
| Edit (5) | Merge PDF · Compress · Add Signature · Add Text · Doodle |
| Protect (4) | Mask PDF · Unmask PDF · Unlock PDF · Lock PDF |
| Popular (3) | Smart Scan · Scan ID · Print PDF |

- Map existing IDs first. Image to PDF and Photos to PDF are one flow. PDF to JPG may also offer PNG. PDF to Text uses embedded text first, optional OCR for scanned pages. Keep translation under text results. Doodle opens freehand drawing. Add Text and Add Signature open the correct editor mode. Keep Smart Scan, two-sided ID layout and native printing.
- Audit existing Office conversion engines once for Android/iOS support, license, fidelity, package size and offline behaviour. Implement feasible local conversions and verify outputs reopen correctly, including fonts, tables and slide layouts. Distinguish DOCX/PPTX from legacy PPT. Do not disguise plain text or flattened screenshots as editable Word/slides. If a reliable converter needs external infrastructure, payment or a product decision, mark the specific task pending and continue other work. Never upload documents or add misleading placeholders. Hide unsupported actions in release and use Extract Text for the DOCX Home slot only if unavailable. Report actual coverage out of 19.
- Mask PDF keeps reversible edits only in an authorized private draft. Unmask works only on compatible drafts. Explain this before use. Never advertise recovery of permanently removed data. Block unsafe share paths that would leak covered text, hidden layers, original images or OCR. For permanent redaction require separate verified sanitization. Unlock requires the correct password. Lock uses tested PDF encryption. Preserve the original until the new file is validated.

## 5. Verification and delivery

- Test crop/output, drag vs scroll, delete/undo, restart recovery, low storage, cancellation, rapidly switching pages, OCR failure, protection, legacy upgrades, all enabled tools, and one-tap More. Compare actual Home and Tools renders to the approved layout. Inspect dark/light, small screens and 200% text. Use synthetic fixtures only.
- On Motorola Edge 60 Stylus and paired iPhone when reachable, use release/profile builds and the same three local high-resolution photos. Compare baseline and final median of three runs, separating unmodified, edited and OCR-enabled cases. Record output bytes and peak memory when available. Targets are first preview under 1 s, filters under 200 ms, three ordinary photos saved under 3 s, ten under 8 s, first PDF view under 1 s and page changes under 300 ms. Report misses and hardware gaps honestly. Desktop microbenchmarks cannot establish these results.
- Format changed Dart files only. Run flutter analyze, flutter test and git diff --check. Create a verified signed universal Android release APK under a separate rev05 folder in /Volumes/MacProjects/Releases/Harekrishn-AtoZ-PDF/. Check certificate, non-debuggable flag, file size and SHA-256. No debug fallback. Inspect APK size by component before removing dependencies. Build iOS release with --no-codesign and identify it as unsigned. Preserve previous releases.
- Provide one short report with artifact paths, screenshots, test results, crop proof, timings, sizes, tool coverage and open blockers. Record details in the status file. Do not regenerate mockups, add unrelated features or start a Git publishing workflow. Leave the changes for device review.
