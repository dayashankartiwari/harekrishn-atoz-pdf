# Scantra V2 — Milestone 2.1 Phase 6 Acceptance Report

- **Branch**: `feature/scantra-m2-1` (branched from `origin/develop` `3281047`)
- **Scope**: Phases 1–5 + Phase 6 Acceptance Testing & Corrections (Phases 7 / release / commit excluded)

## 1. Requirements Compliance Classification (6A)
- **PDF Quality & Original Preservation (§1A)**: **Implemented and verified** — `Store.save` (`sourceKind: 'pdf'`, `rawPdfBytes`) preserves exact PDF bytes/SHA-256 without re-encoding; no-op `EditPage` saves keep original `doc.pdf` intact; raster edits save a separate `(edited)` copy; missing thumbnails remain absent without shifting later pages.
- **Atomic Saving & Batch Split Recovery (§1B)**: **Implemented and verified** — `Store.saveBatchPdfCopies` + `savePdfBatchToStore` stage all split parts, verify reopen via `pdfrx`, write a durable `.batch_manifest_*.json`, and roll back cleanly on part 2/3 failure or startup recovery.
- **PDF Engine & Watermarks (§2)**: **Implemented and verified** — `buildSubsetPdf` resolves inherited `/MediaBox`, `/CropBox`, `/Rotate`, `/Resources` on nested `/Pages` trees and remaps refs outside string/hex/comment literals; `_addXObjectToPage`/`_removeXObjectRefFromPage` clone-on-write shared `/Resources`; `AddWatermarkScreen` and `RemoveWatermarkScreen` expose `All` / `Current` / `Selected` 1-based page scopes.
- **Unified Scanner & Editor (§3)**: **Implemented and verified (UI/unit)** / **Implemented but unverified on physical camera hardware** — Removed `CunningDocumentScanner` from `_scan()` and `_scanOne()`; `CameraPage` now handles live preview, `Auto`/`Manual` capture with throttled `detectDocument` boundary overlay, stable-frame trigger + duplicate cooldown, tap-to-focus, flash, gallery fallback, and `maxShots: 1` for ID card. `EditPage` adds text color/font/bold controls, double-tap in-place re-edit, and corner drag-resize handle + contextual slider.
- **Theme Sync, Branding & 16-Locale L10n (§4)**: **Implemented and verified** — Unified `_AppWithPrefs` -> `HarekrishnApp`, added `systemOverlayStyle`, added 8 missing 16-locale tool keys (`qrTitle`, `qrSub`, `importFileSub`, `toolSubDoodle`, `solveMath`, `solveMathSub`, `writeByHand`, `idCardSub`, `scanDocSub`, `lockPdfSub`), and replaced legacy `Harekrishn AtoZ PDF` strings in `main.dart`, `lock.dart`, and `settings_screen.dart` with `Scantra` (`appBrandWorkingName`).
- **Performance & Isolate Offloading (§5)**: **Implemented and verified** — Added `Store.loadPagesAsync` and isolate-offloaded `inspectPdfAsync`, `splitPdfAsync`, `reorderPdfAsync`, `addWatermarkToPdfAsync`, and `removeWatermarkFromPdfAsync`.

## 2. Analyzer Diagnostics Audit (6A)
- Resolved all 10 newly introduced `curly_braces_in_flow_control_structures` informational diagnostics across `lib/edit_page.dart`, `lib/lock.dart`, `lib/pdf_ops/pdf_engine.dart`, `lib/screens/reorder_pdf_screen.dart`, `lib/screens/split_pdf_screen.dart`, and `test/v2_milestone2_1_test.dart`.
- **Result**: `flutter analyze --no-fatal-infos` returned **0 errors, 0 warnings, 10 pre-existing `info` hints** (matching baseline).

## 3. Independent PDF Integrity & Simulator Runtime Verification (6D, 6E, 6F)
- Executed `integration_test/phase6_acceptance_test.dart` on **iPhone 16 iOS Simulator** (`C9C764A7-CE18-4D31-846A-98F789117A70`):
  - **PDFium (`pdfrx`) validation**: Opened and verified page count, `loadText()` content, `loadLinks()` URLs, and rendered pages after `splitPdfAsync` (7 -> 3/3/1), `reorderPdfAsync` (`[2, 0, 1]`), `addWatermarkToPdfAsync` (pages `{0, 2}`), and `removeWatermarkFromPdfAsync` (`{0}`, confirming page 3 retains its watermark and page 1 keeps its body text).
  - **18 Runtime Screenshots captured & visually inspected** in `docs/v2/phase6-runtime-screenshots/`:
    `01_startup.png` through `18_search.png` (unobstructed, crisp light/dark surfaces, no raw l10n keys or layout overflow).
- **Desktop Unit Benchmarks** (`flutter test` on macOS Apple silicon):
  - `1 page`: `inspect=1ms`, `watermark=1ms`, `reorder=1ms`
  - `10 pages`: `inspect=0ms`, `watermark=0ms`, `reorder=1ms`
  - `100 pages`: `inspect=4ms`, `watermark=10ms`, `reorder=10ms`
  - `Store.loadPagesAsync` (4 pages): `2ms`
  - `12MP JPEG` median timings: `dims=0ms`, `normalize=249ms`, `preview=310ms`, `save=4ms`

## 4. Automated Test & Diff Verification (6G)
- `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings** (10 baseline `info` hints)
- `flutter test`: **45/45 passed**
- `git diff --check`: **Passed**

## 5. Remaining Limitations & Manual Hardware Checks
- Physical-device camera stream (`Auto` boundary capture, autofocus, flash, hardware shutter), biometric hardware prompts, and physical-device release performance on **Motorola Edge 60 Stylus** and **paired iPhone** require on-device testing in Phase 7 (`Scantra-Solo-Development.md` §7).
- Password-encrypted external PDFs are detected (`isEncrypted: true`) and blocked safely from structural modification until unlocked.
