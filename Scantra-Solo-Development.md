# Scantra V2 | Solo development master brief

**Developer and decision-maker** Alok Tiwari  
**Coding assistant** Antigravity  
**Immediate scope** Milestone 2.1 · Correctness, scanner, editor and performance  
**Project** Flutter for Android and iOS · macOS on Apple silicon

## Start here

Give Antigravity this file and the following instruction.

> Implement Milestone 2.1 from this brief in the current Scantra checkout. Start with the Git preflight and PDF integrity tests, then work through all remaining fixes in order. I own the whole app. Work autonomously on local source and tests. Preserve my uncommitted work, documents, signing and IDs. Do not stop after a plan. Keep progress concise. I will handle final builds, installs and publication. Finish with evidence and my exact next commands.

This is a standalone working document. Alok owns architecture, UI, Android, iOS, PDF processing, data storage, testing, infrastructure and release decisions. Keep existing repository access, history and documents intact.

The product should let a person capture or import a document, edit it once, save a reliable PDF and share it offline. Protect original quality and saved data before polishing the interface. Keep Scantra as configurable working branding. Preserve existing users, all 16 locales, Safe, biometric protection, existing supported workflows and app identifiers.

## 0 · Safe local setup

Project directory on Alok’s Mac

```bash
cd /Volumes/MacProjects/Projects/Antigravity/harekrishn-atoz-pdf
git status -sb
git remote -v
git fetch origin
git --no-pager branch -avv
git --no-pager log -5 --oneline --decorate
git diff --stat
git diff --cached --stat
flutter --version
flutter devices
```

- Confirm the intended checkout. The historical baseline is [3281047](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/commit/3281047ae6f6ce4c72a188c1b16edddb69a42777). Inspect the live branch before applying findings. Do not reset to that hash.
- Use one local task branch, `feature/scantra-m2-1`. Continue there if already present. For a clean, fresh start where the branch does not exist locally or remotely, run `git switch --no-track -c feature/scantra-m2-1 origin/develop` in one command.
- If active work is already on a suitable local feature branch, continue there. Never lose changes to switch branches. Inspect local Xcode overrides separately. Avoid reset, clean, automatic stashing, history rewrites and blind staging. Keep work local. No commits, pushes, PRs, builds for distribution, installations or purchases during this task.
- Read relevant existing code and tests. Use Scantra-V2 boards 00, 02 and 03 for brand, capture and viewer if present. The written four-shortcut requirement below supersedes old mockups. Do not generate new mockups or repeat the full audit.
- Run `flutter pub get`, `flutter analyze --no-fatal-infos` and `flutter test` for a baseline. Record existing failures and lockfile drift. Earlier reports of 38 tests passing describe an older build. Avoid unrelated upgrades.
- Treat each section as a small local change. Reproduce the risk with a synthetic fixture, implement, run focused tests, inspect the diff and move on. If one part is blocked, continue independent work and record the exact blocker.

## 1 · Protect PDF quality and make saves reliable

### 1A · Separate the source PDF from previews

Audit path at the baseline

- [pdf_save_helper.dart L50–101](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/pdf_ops/pdf_save_helper.dart#L50-L101) renders previews at up to 420 pixels, passes them to Store.save and replaces doc.pdf later.
- [store.dart L290–313](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/store.dart#L290-L313) loads stored page images. [edit_page.dart L223](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/edit_page.dart#L223) consumes them and [L1013–1022](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/edit_page.dart#L1013-L1022) saves again. Verify the resave risk before claiming a reproduced failure.

Keep the original PDF bytes, scan originals, edit metadata and disposable thumbnails distinct. Distinguish PDF-backed documents from scan-backed drafts. Introduce an explicit PDF import/save path integrated with the existing store. Preserve native text, vectors, page boxes, rotations, links and annotations on supported edits. Keep page edits as operations tied to stable page IDs. A missing thumbnail must stay associated with its page and never shift later previews.

For older records with a valid doc.pdf but only low-resolution previews, retain doc.pdf as the authoritative source. Make any schema change additive and backward compatible. Test upgrades using copies of legacy fixtures. Do not silently regenerate documents on launch. Offer an explicit separate flattened copy only when requested. If safe editing is unavailable, retain viewing and sharing, explain the limitation and leave the document intact.

**Exit test** Import a selectable-text PDF with vector lines, a link and a high-resolution image. Reorder, save, close, reopen, add a mark and save twice. Independently reopen each output. Check text selection, clickable links, sharpness at high zoom, page order and unchanged original hash. A no-op save must avoid re-encoding.

### 1B · Publish once, recover cleanly

Inspect [Store.save](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/store.dart#L173-L284) and [split output loop](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/screens/split_pdf_screen.dart#L168-L193). Stage final PDF bytes, page metadata and optional previews before exposing a document. Validate reopen and page count. Release documents and render resources in finally blocks. Publish only after the final bytes are in place, then refresh the library once.

For batch splits, reserve collision-free names, stage every part and keep incomplete batches invisible. Use a transaction or a durable batch manifest with recovery after interruption. Avoid assuming several file renames form a single atomic operation. Clean only files created by that operation. On cancel or retry, preserve existing files and avoid duplicates. Maintain protection for Safe and password-protected data. Never log document text, passwords or private paths.

**Exit test** Split seven pages into 3/3/1. Inject failed writes on parts two and three, cancel, simulate restart during publication and retry. Verify zero partial entries after recovery, then exactly three valid parts after retry. Also test low storage, duplicate names and a failed replacement of an existing file.

## 2 · Harden the PDF engine and watermark tools

Inspect [pdf_engine.dart L674–714](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/pdf_ops/pdf_engine.dart#L674-L714). The current subset writer remaps references with a regular expression and constructs a minimal catalogue. Treat these as compatibility risks. Verify before replacing the engine.

- Test nested page trees, inherited Resources, MediaBox, CropBox and Rotate, object streams, cross-reference streams, rotated pages, mixed dimensions, bookmarks, internal links and forms. Ensure literal text resembling a reference stays intact. Split outputs must exclude omitted page content, including through indirect references. Retain valid destinations and handle removed destinations explicitly.
- For unsupported structures, return a clear error before writing anything. Compare a maintained PDF-aware engine only if existing code cannot meet the fixtures. Document iOS/Android support, licence, size and sample fidelity before introducing a dependency.
- Require valid authorisation for protected PDFs. Preserve existing encryption or stop safely. Warn before invalidating digital signatures. A drawn signature is a visual annotation. Distinguish reversible masking from permanent redaction. Do not label a feature permanent unless underlying content removal has been validated.
- Keep Split PDF, Reorder PDF, Add Watermark and Remove Watermark directly discoverable. Validate page ranges, invalid and repeated indices, omitted pages, single-page inputs and empty groups. Reordering must retain each page exactly once. Share the Review interaction for drag, move-to-page, Undo, Redo and Reset.
- [Watermark removal UI](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/screens/watermark_screen.dart#L334-L349) omits the [engine page selection](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/pdf_ops/pdf_engine.dart#L263-L277). Provide Current, All and Selected pages for both add and remove. Use one-based labels, map to zero-based indices once and require explicit selection. Preview the affected page count. Preserve shared resources on untargeted pages. Save a copy.
- For authorised documents, remove only independently identified marks. Never guess from repeated graphics or cover a mark with a rectangle. Explain flattened or inseparable marks. Test text and transparent PNG marks on pages 1 and 3, fresh import, remove only page 1 and confirm page 3 and unrelated logos remain.

Expand [v2_milestone2_test.dart](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/test/v2_milestone2_test.dart#L82-L111). Verify output with an independent reader such as the existing pdfrx renderer, plus text extraction and link checks where supported. Byte substring checks alone cannot establish PDF fidelity.

## 3 · Use one scanner and one editor

Trace [library_page.dart L235–276](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/library_page.dart#L235-L276), camera_page.dart, import_session.dart, crop_page.dart, edit_page.dart and multi_page_review.dart. The Android recording shows a scanner review, loading spinner and another editor between 00:19 and 00:27. Confirm which routes own each transition on both platforms.

1. Central camera opens live Document mode directly. Keep manual shutter, stable automatic capture with duplicate protection, flash, gallery, edge guides and denied-permission fallback. Use a supported capture-only path or adapt the existing camera implementation if the plugin forces a second editor. Preserve ID front/back on one output page. Avoid nonfunctional modes.
2. Gallery and camera pass original paths or handles into one session. Avoid waiting for every image to normalise. Display the first preview, prefetch adjacent pages and discard stale detection or render results. Never show crop handles before the image, an empty editor or a flash of Files.
3. Keep one draft with stable page IDs, source orientation, crop quadrilateral, rotation, filter, adjustments and overlays. The prominent tick commits exactly once and advances. The final tick opens Filters. Swipe back restores handles. Skip all preserves confirmed crops and leaves remaining pages full frame. Later detections cannot overwrite manual input.
4. Default every new page to Original. Show real previews for Original, Enhance, Grayscale, B&W and Clean. Keep per-page changes unless Apply to all is explicit. Provide a before/after hold, reset and undo. Crop, Rotate, Filters and Mark up belong inside the editor.
5. For text and marks, tap to select, double-tap to edit, drag to move, resize with handles or pinch. Provide accessible alternatives and contextual font, size, contrast, colour and delete controls. Avoid simultaneous rows of Bigger, Smaller, Taller and Shorter. Check exported placement after rotation, scaling and cropping. Never silently remove existing marks.
6. Done must work for untouched pages. Return to exactly one Review. For existing saved documents return to the viewer. Hold anywhere on thumbnails to reorder. Support accessible moves, direct delete with Undo and a last-page safeguard. Cancelling Add page preserves the draft.
7. Keep Save PDF compact with editable name, one .pdf suffix, destination and collapsed options. Preserve Fit/A4, margins, quality presets, custom size, password and optional OCR. Dismiss keyboard on option changes. Warn if actual size misses a target. Guard double taps.
8. Persist the protected base PDF before optional OCR. OCR defaults off, runs sequentially and allows cancel or retry without losing the base. Use one library record. Keep the draft on failure. Success opens Viewer. Back goes directly to the originating library. Keep confirmation above navigation and dismiss it on route exit. Provide Share and Export a copy.

**Exit test** Capture one unedited photo. Then import A/B/C/D, set different crops, rotate B, filter C, move C first, delete and undo A, cancel Add page and reopen the editor twice. Save and verify C/A/B/D, correct filters and placement, one library record and no stale editor on Back. Repeat with OCR cancellation, camera permission denied and app background/resume.

## 4 · Restore consistency across the app

- Reproduce Light selected in Settings followed by dark Files at 00:53–00:59. Check [theme binding](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/main.dart#L30-L47), Settings, persisted preferences, shell and nested routes. The cause remains unverified. Test System, Light and Dark across Files, Search, Tools, dialogs, sheets, returning from camera and cold restart. Keep a graphite editing canvas for document contrast.
- [QR registry](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/tools/tool_registry.dart#L388-L396) requests qrTitle and qrSub. Check [localisation](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/l10n.dart#L55), reuse appropriate existing keys and fill missing labels. Add a registry-wide check for title and subtitle resolution in all 16 locales. Prevent duplicate keys, raw IDs and stale instructions.
- Audit native launcher, launch screen, scanner permission explanation, About and header. Use the configurable Scantra brand consistently on app-controlled surfaces. Preserve legal attribution. Report any system-controlled wording separately. Keep startup centred with no artificial delay or locked-file exposure.
- Use Files, central Camera and Tools. Keep Import, Merge, Compress and Edit PDF as defaults. Respect saved customisation. Wrap to 2×2 at narrow widths or large text. Maintain the M1 palette, coherent outline icons, consistent spacing, 48 logical pixel hit targets and legible labels. Show actual document thumbnails and avoid redundant actions.
- Keep Settings coherent, preserve existing features and make every tool reachable. Route Add text, Doodle and Highlight to Mark up. Check bottom safe areas, last-row access, empty state and errors. Test 320/390/600 widths, both themes, 200% text and RTL. Inspect actual runtime screens when available. Load real fonts in golden tests and review diffs before updating snapshots.

## 5 · Profile, then optimise

[Store.loadPages](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/store.dart#L290-L313) reads page data synchronously. [Split](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/screens/split_pdf_screen.dart#L169), [Reorder](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/screens/reorder_pdf_screen.dart#L102) and [Watermark](https://github.com/dayashankartiwari/harekrishn-atoz-pdf/blob/3281047/lib/screens/watermark_screen.dart#L103) invoke synchronous processing. Measure their impact rather than inferring timings from code.

- Instrument load, decode, preview, transform, serialisation, store commit and viewer first paint. Use synthetic 1/10/100-page files. Capture before and after, peak memory, worst frame stalls and cancellation behaviour.
- Use lazy asynchronous reads, bounded revision-aware caches and small previews. Move measured CPU-heavy work off the UI isolate where supported. Avoid copying full documents repeatedly or sending UI objects to workers. Keep plugin calls on supported threads. Throttle progress, honour cancellation and release memory on exit.
- Alok will measure release builds on Motorola Edge 60 Stylus and an available paired iPhone. Five runs per device with four 12 MP photos, OCR off, then test OCR separately. Report median and worst. Targets are under 1 s from picker return to usable preview, 250 ms for a warmed crop tick, 200 ms for a filter preview and 4 s from Save to usable Viewer. These are goals, not verified results.

## 6 · Antigravity completion checklist

- Format only touched Dart files. Run focused regression cases, the full suite, analysis and whitespace checks. Include new files in the final review.
- Report each issue as fixed and tested, implemented but unverified, blocked or deferred. State the cause, changed files and evidence. List baseline failures separately. Report unsupported PDF cases honestly.
- Provide one short summary with remaining risks and manual checks. Leave local changes available for Alok to inspect. Do not publish, sign, install, start paid services or alter credentials.

```bash
flutter analyze --no-fatal-infos
flutter test
git diff --check
git diff --cached --check
git status --short
```

## 7 · Alok’s manual build and release checklist

Only Alok runs these steps after reviewing changes. Use a current backup of valuable test documents. Test with synthetic files first.

**Preview on Mac** Boot an available iPhone in Xcode Device Hub. Use the simulator ID returned by Flutter. In the interactive terminal, press r for reload, R for restart and q to quit.

```bash
cd /Volumes/MacProjects/Projects/Antigravity/harekrishn-atoz-pdf
flutter devices
flutter run -d SIMULATOR_ID
```

**Android** Build a separate ARM64 APK and universal APK without overwriting earlier archived builds. Confirm existing release signing is configured before distribution. Compare certificate fingerprints with the previous trusted release.

```bash
(
set -e
OUT="/Volumes/MacProjects/Releases/Scantra/M2.1-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
flutter build apk --release --target-platform android-arm64 --split-per-abi
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "$OUT/Scantra-M2.1-ARM64.apk"
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk "$OUT/Scantra-M2.1-Universal.apk"
for apk in "$OUT"/*.apk; do
  "$ANDROID_HOME/build-tools/36.0.0/apksigner" verify --verbose --print-certs "$apk"
  shasum -a 256 "$apk"
done
open "$OUT"
)
```

Use the installed build-tools version if it differs. The ARM64 build is for the Motorola. Confirm release mode and test upgrading from the previous build without removing saved documents.

**iPhone** The first command checks compilation only. For a signed device installation, replace PHYSICAL_IPHONE_ID with the intended paired device from flutter devices and use existing development signing.

```bash
flutter build ios --release --no-codesign
flutter devices
flutter run --release --no-resident -d PHYSICAL_IPHONE_ID --device-timeout 60
```

**Git** Inspect code, new files, assets and test fixtures. Stage explicit intended paths only. Exclude personal Xcode overrides, keys, local configuration, build outputs and private files. Review the staged diff and checks. When ready, commit locally and push only the task branch. Use develop as the PR base. Promote a tested develop snapshot to main separately. Follow actual repository rules.

## Later roadmap · Alok owns every stage

1. M3 · File indexing, draft recovery, trash and restore, storage migration and privacy tests.
2. M4 · Optional document assistant with consent, page citations, server-side secrets and usage limits. Preserve offline scanning.
3. M5 · Advanced capture and Office conversion after evaluating fidelity, licence, size and cost.
4. M6 · Cross-platform accessibility, CI, package size, performance and distribution.

Keep future work outside this correction pass. No purchase or server is required to start the audit fixes.
