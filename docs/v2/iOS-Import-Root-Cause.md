# iOS Import Crash — Root Cause Analysis & Fixes

## Confirmed Code-Level Root Causes

1. **Unbounded 300-DPI PDF Rasterisation & In-Memory Accumulation (`lib/pickers.dart`)**
   - `pdfToPages` rendered every PDF page at `300 / 72` (`4.167x`), creating ~`34.8 MB` BGRA native buffers per A4 page (and much larger buffers on oversized scans).
   - `img.encodeJpg(im, quality: 95)` ran synchronously on the main UI isolate and stored every encoded page JPEG inside `List<Uint8List>` in RAM.
   - `r.dispose()` was not guarded by `finally`, risking native PDFium buffer leaks on exceptions.
2. **Smart Scan + 4× MLKit OCR Executed on Imported PDF Pages (`lib/screens/import_session.dart`)**
   - `freshLook.value` defaults to `true`, so `_handoffToFiltersOrReview()` ran `normalizeForSmart()`, `smartPrepare()` (finger removal, skew, border trim, full-res JPEG encode), and up to 4× `recognizeWordLines()` MLKit OCR calls on **every already-flat imported PDF page**, compounding peak RAM and triggering iOS Jetsam termination immediately after picking a PDF.
3. **Stale/Buried `BuildContext` Passed Into `pickFilesAsPages` (`lib/library_page.dart`)**
   - `_fromFiles()` captured `LibraryPage`'s `BuildContext` (which sits underneath `ImportSessionPage`) and passed it into `pdfToPages`. Password dialogs and `Navigator.pop(context)` used the outer context rather than the dialog or active route context.
4. **Controller Disposal & Uncopied Temporary/iCloud Paths (`lib/pickers.dart`)**
   - `passwordProvider` disposed `TextEditingController` immediately after `showDialog` returned without a `StatefulWidget` lifecycle.
   - Picker paths were opened directly without copying to app-controlled temporary storage or validating file existence/non-empty size.

## Corrections Implemented
- **`lib/pickers.dart`**:
  - Added `PickedImportBatch` and `pickFilesAsTempPaths(BuildContext)` copying picked files (device & iCloud) to app-controlled temp storage, validating existence/non-empty size, and writing each rendered PDF page directly to disk.
  - Bounded PDF rendering to ~`200 DPI`, capped at `2200 px` long edge and `4.2 MP` (`~16.8 MB` BGRA max per page).
  - Wrapped `r.dispose()` in `try/catch/finally` and moved BGRA→JPEG encoding off the UI isolate via `compute(_encodeBgraToJpg, ...)`.
  - Replaced inline password dialog with lifecycle-safe `_PdfPasswordDialog` (`State.dispose()`).
- **`lib/screens/import_session.dart`**:
  - Added `loadBatchWithContext` so `ImportSessionPage` passes its own active `BuildContext`.
  - Tracked `_isPdfPage` and skipped `smartPrepare` / `normalizeForSmart` / 4× MLKit OCR on already-flat PDF pages while keeping Smart Scan active for camera/gallery photos.
  - Wrapped `decodeImageFromList` with `try/finally { im.dispose(); }`, guarded async `BuildContext` usage (clearing all 3 analyzer hints), and cleaned up temp directories on `dispose()`.
- **`lib/library_page.dart`**:
  - Updated `_fromFiles()` to call `loadBatchWithContext: pickFilesAsTempPaths` while keeping all UI and navigation destinations unchanged.

## Verification Status
- **Automated widget tests (`test/vision_v5_and_import_test.dart`):** Passed (cancellation pops cleanly, uses session context, corrupt file shows recoverable error state).
- **Physical iPhone runtime Jetsam test:** Pending manual verification on device (no physical iPhone profiling performed per instructions).
