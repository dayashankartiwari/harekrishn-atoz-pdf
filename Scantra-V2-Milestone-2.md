# Scantra V2 | Milestone 2
## Antigravity implementation brief

Implement all sections below on feature/atoz-pdf-v2. Start from the working Milestone 1 tree, including uncommitted files. Check branch, status, diff and baseline tests first. Preserve unrelated changes. No reset, commit, push, purchases, cloud uploads, changes to IDs, signing, or public listings. Keep Scantra configurable. Reuse existing storage, PDF services, lock gate and all 16 languages. Preserve existing user documents and permissions.

This brief supersedes the three-shortcut layout and moves the four PDF tools below into M2. Use existing Scantra-V2 boards 00, 02 and 03 for visual direction and 04–06 for relevant details. If unavailable, use the written requirements. Skip new mockups and lengthy planning. Implement in the following order, running focused checks after each section.

## 1. Finish the shell

- My Files defaults to Import | Merge | Compress | Edit PDF in one row. Wrap to 2 by 2 on narrow screens or large text. Respect explicitly saved preferences, migrate old IDs without duplicates and expose Reset to defaults. Rename Home shortcuts to My Files shortcuts and accurately describe four slots.
- Import opens Photos or Files. Merge selects two or more PDFs. Compress selects one PDF. Edit PDF selects an existing or external PDF and immediately opens the shared editor. If launched from a document, skip the picker.
- Keep Files and Tools as destinations. Centre camera launches Document capture directly. Cancel returns to the previous tab and scroll position. Avoid the old Create sheet. Show a useful permission or unavailable-camera state with access to Import.
- Use the M1 pearl/charcoal themes, indigo outline icons, stronger geometric wordmark, 28–30 logical pixel headings, 26–30 icons and at least 48 touch targets. Use one font family with verified local weights and script fallbacks. Align Recent left and List/Grid right. Use genuine thumbnails. Remove the duplicate Import button and boxed empty state. Show a small illustration and “Tap the camera to scan, or choose Import above.” Adapt if shortcuts are customised.
- Group Settings into Appearance, Language, Scanner, PDF defaults, Storage & folders, Privacy, Help and About. Preserve working settings. Hide unavailable AI options. Blend native launch into Flutter with centred scanner mark, pearl light and matching dark theme, no artificial wait and no private content before unlock.

## 2. Tools and PDF operations

Keep the new actions visible directly on Tools in three-column tiles with adaptive wrapping. Use one registry for shortcuts, search and document actions. Put Merge, Split PDF and Reorder PDF in Organise. Put Edit PDF, Compress and Sign in PDF tools. Give Add Watermark and Remove Watermark adjacent tiles under Watermarks. Retain Convert and Protect plus access to existing scan, print and utility workflows. Route Add Text, Doodle, Highlight and Signature to Mark up. Crop, Rotate, Filters and Adjust stay editor-only. Separate reversible masking from permanent redaction. Keep scrolling content clear of the bottom bar.

All four new tools accept files from My Files or device storage and work offline. Show preview, page count, clear errors and Save a copy. Leave the source untouched. Use a PDF-aware engine that preserves text, vectors, dimensions, page rotation, annotations and links where supported. Verify installed library capabilities with small fixtures before adding dependencies. If an operation would silently flatten or lose important content, explain the limitation and refuse that operation. Require valid access for protected files. Warn about signature invalidation before modifying signed PDFs. Keep protected data protected. Clean temporary files on failure or cancel.

### Split PDF
Show numbered thumbnails. Support split after selected page boundaries, one file per page and custom groups such as 1–3, 4–6, 7. Show exact output ranges, count and editable base filename. Reject invalid, overlapping or out-of-bounds groups and flag omitted pages. Prevent empty outputs. Stage and validate all files before publishing. Avoid filename collisions. Show results with Open and Share all. A single-page input explains why it cannot be split.

### Reorder PDF
Reuse Review pages for existing PDFs. Hold anywhere on a thumbnail to drag, auto-scroll near edges, show live insertion and numbering, allow Move earlier/later and Move to page for accessibility and long files. Tap previews. Keep stable IDs, undo, redo, Reset and Save a copy. A reorder alone must preserve every page exactly once.

### Add Watermark
Support custom text or a transparent logo. Preview font, colour, size, opacity, angle, placement and single/tiled layout. Apply to all, current or selected pages. Respect rotated and mixed-size pages. Persist a separately identifiable watermark object with a stable identifier in the exported PDF so it survives sharing and reimport. Verify visibility in another viewer and print output. Do not rely on local app metadata alone.

### Remove Watermark
For authorised documents, reliably remove watermarks created by this app after export and fresh import. Also support independently identifiable third-party watermark objects where the engine can isolate them safely. Show selectable matches, page scope and before/after preview. Preserve other marks, signatures, body text, logos and underlying artwork. Never guess using repeated content alone. If flattened into pixels or inseparable, show “No removable watermark found. Try the original document.” No false success, painted rectangles or fabricated reconstruction.

## 3. Scanner and unified editing

- Implement live edge detection, stable auto capture with duplicate suppression, manual shutter, flash and gallery. Document and ID modes must work. ID front and back produce one PDF page. Book mode only when functional. Profile existing camera and processing before integrating native acceleration. Keep live analysis bounded and discard stale frames.
- Camera and imports use one draft with stable page IDs and original sources. Store crop coordinates, rotation, filter, adjustments, overlays and page order separately. Preserve through navigation, adding pages, cancellation and app backgrounding.
- Crop shows image and handles together, magnifier, Left, Right, Auto crop, Full image and prominent blue tick. Each tick commits once then advances. Swipe back restores edits. Skip all keeps confirmed crops and uses full image for remaining untouched pages. Final or single tick opens Filters. No tiny arrow dependency, flash of Home or blank frame.
- Open Filters visibly with real page thumbnails. Default Original, neutral adjustments. Enhance, Grayscale, B&W, Clean, brightness, contrast, reset, hold to compare and explicit all-pages scope. Share Crop, Rotate, Filters and Mark up controls. Preserve undo/redo and direct trash with Undo. Confirm before discarding last page. Done works without an edit and returns to exactly one Review. Existing saved-document edits return to the viewer. Preserve PDF text when annotating.
- Review supports tap to edit, whole-tile drag, direct delete with Undo, Add page and sticky Save PDF. Reuse these interactions in Reorder PDF.

## 4. Saving, export and speed

- Compact Save PDF sheet with editable filename, one extension, count and destination. Hide keyboard until editing. Dismiss it when changing options. Keep Save reachable. Collapse Fit/A4, margins, quality, target size, password and optional OCR. Show estimates honestly and warn if measured output misses the target.
- Save base PDF atomically before OCR. OCR defaults off and processes sequentially with bounded memory, cancel and retry. Keep one library entry. Never leave a plaintext intermediate in the library for password-protected saves.
- Success opens Viewer with a short saved confirmation. Back returns to originating library, never to completed draft. Failed save preserves edits. Share directly. Export a copy supports PDF/JPG/PNG/TXT as applicable, page range and destination.
- Use downsampled previews, bounded adjacent-page caches keyed by ID and revision, background processing and no redundant full-resolution work. Record baseline and after timings on available physical devices in release mode. Targets with four 12 MP photos, OCR off: preview under 1 s, warm crop tick under 250 ms, filter under 200 ms, Save through first viewer frame under 4 s. Report median and worst of five runs, memory and any missing hardware checks. Separate desktop and simulator results.

## 5. Acceptance and delivery

- Test split 7 pages into 3/3/1, invalid ranges and failed writes. Reorder A/B/C to C/A/B and verify reopened PDF text, links, rotation and rendered order. Watermark only pages 1 and 3, reimport without app state, remove only page 1, verify page 3 remains and source hashes are unchanged. Test flattened marks, unrelated repeated logos, encrypted and signed fixtures.
- Test four distinct crops, swipe back, rotate, filter, Done with and without edits, re-enter, reorder, delete/undo, add/cancel, save, viewer, Back, reopen. Test OCR cancellation, lock isolation, denied camera and fast double taps.
- Run analysis, full Flutter tests and diff check. Check light/dark, RTL, 200% text and 320/390/600 widths. Inspect readable runtime screenshots on iOS Simulator with sample documents. Use real fonts for goldens and inspect before accepting differences.
- Build and verify signed Android ARM64 and universal releases using existing signing in /Volumes/MacProjects/Releases/Scantra/V2-Milestone-2/. Verify iOS release compilation. Do not overwrite previous builds. Report actual paths, hashes, results and unsupported cases once. No paid APIs, unrelated Office conversions or generative AI work in M2.
