# Scantra V2 — Milestone 2.1 Phase 6.1 Acceptance Report

- **Branch**: `feature/scantra-m2-1` (from `origin/develop` `3281047`)
- **Screenshot Archive**: `Scantra-Phase6-1-Screenshots.zip` (18 runtime screenshots from `docs/v2/phase6-1-runtime-screenshots/`)

## 1. Corrections & Refinements Implemented
1. **Page Review (`lib/screens/multi_page_review.dart`)**:
   - Added explicit empty-bytes loading indicator and `errorBuilder` fallback so thumbnails never render as silent blank boxes.
2. **Crop (`lib/crop_page.dart`)**:
   - Verified precision magnifying loupe (`_loupe`), `Skip all`, confirmation tick auto-advancement, horizontal swipe restoration, and `_userEdited` late auto-detection guard.
3. **Editor Redesign (`lib/edit_page.dart`)**:
   - Aligned header with Scantra V2 Board 02: `Back`, centered `1 of N` page counter (removed truncated filename), `Delete`, and `#4338E0` `Done` button.
   - Unified bottom toolbar (`Crop`, `Rotate`, `Filters`, `Mark up`) across normal and filter modes; moved `Adjust` to the scope row alongside `This page only / All pages`.
   - Replaced fallback unfiltered preview on un-warmed filter tiles with a non-spinning placeholder until async filter thumbnails complete.
4. **PDF Viewer (`lib/viewer_page.dart`)**:
   - Removed duplicate `Edit` icon from AppBar; added compact 4-action bottom toolbar (`Edit`, `Sign`, `Organise` via `catOrganise`, `Export` via `exportTitle`) matching Scantra V2 Board 03.
5. **PDF Utilities & Global Polish**:
   - **Reorder PDF** (`lib/screens/reorder_pdf_screen.dart`): Added drag instruction header (`Hold and drag pages to reorder, or tap ···`) and muted disabled styling (`tk.raised` / `tk.textSupporting`) on `Save a copy` when unchanged (`_undo.isEmpty`).
   - **Watermark Removal** (`lib/screens/watermark_screen.dart`): Fixed `_affectedRemoveCount` to intersect pages containing selected removable watermark objects with the chosen page scope (`All` / `Current` / `Selected`).
   - **Compression** (`lib/export_dialog.dart`): Added `Recommended (~55%)`, `High quality (~80%)`, `Small size (~30%)`, and `Custom` presets; showed `Original size`, kept `Custom` input collapsed by default, and filtered out target chips larger than or equal to the original PDF size.
   - **Search** (`lib/screens/search_screen.dart`): Removed duplicate `Search` heading under the AppBar.

## 2. Continuous Realistic Integration Workflow
Executed `integration_test/phase6_1_realistic_workflow_test.dart` on **iPhone 16 iOS Simulator** (`C9C764A7-CE18-4D31-846A-98F789117A70`):
- Imported 4 distinct realistic sample documents (Invoice, Receipt, Coloured Photo/Chart, Contract) into `ImportSessionPage`.
- Cropped all 4 pages sequentially via confirmation ticks -> warmed async filter previews -> applied `Enhance` -> `Done` -> verified all 4 thumbnails in `MultiPageReviewScreen` -> reopened Markup -> `Done` -> expanded `PDF options` in `Save PDF` -> saved -> opened `ViewerPage` (`PDF saved successfully (291 KB)`).
- Independently opened and verified the exported 4-page PDF with `pdfrx` (`PdfDocument.openData`, `pages.length == 4`).
- Captured all 18 unobstructed runtime screenshots in `docs/v2/phase6-1-runtime-screenshots/`.

## 3. Verification Results
- `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings** (12 `info` hints).
- `flutter test`: **45/45 passed**.
- `git diff --check`: **Passed**.

## 4. Remaining Physical-Device Requirements
- On-device camera stream (`Auto` boundary detection, tap-to-focus, flash), hardware biometric prompts, and release-mode timings on **Motorola Edge 60 Stylus** and **paired iPhone** remain for Phase 7 manual verification.
