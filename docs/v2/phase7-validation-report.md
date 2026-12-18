# Scantra V2 — Milestone 2.1 Phase 7 Validation Report

- **Branch:** `feature/scantra-m2-1`
- **Date:** 2026-12-18

---

## 1. Section A — Outstanding UI & Functional Corrections

| # | Issue | Root Cause & Fix | Verification |
| --- | --- | --- | --- |
| 1 | `07_crop.png` blank document under handles | `lib/crop_page.dart` decoded `ui.Image` only to dispose it and re-decode asynchronously via `Image.memory` after `_ready = true`. Retained `ui.Image? _decodedImg`, rendered via `RawImage(image: _decodedImg, fit: BoxFit.fill)`, and added `_loadError` + `Retry`. | Verified in `docs/v2/phase7-runtime-screenshots/07_crop.png` (document pixels + crop handles visible) and `flutter test` (`46/46`). |
| 2 | `09_markup.png` showed Filters instead of Markup | Updated `integration_test/phase6_1_realistic_workflow_test.dart` to open `Mark up` -> `Add text` -> `"Approved"` -> `Add` before capturing `09_markup.png`, and verified `"Approved"` survives save into `12_pdf_viewer.png`. | Verified in `docs/v2/phase7-runtime-screenshots/09_markup.png` and `12_pdf_viewer.png`. |
| 3 | Duplicate page counter in `EditPage` & `B&W` erasing faint text | Removed floating `< 1/4 >` pill in `lib/edit_page.dart`; kept single `< 1 of N >` `FittedBox` counter in `AppBar.title` and delayed `tc.dispose()` by 350ms on dialog close. Replaced global luminance threshold in `lib/imaging.dart` (`PageFilter.blackWhite`) with O(N) integral-image `_adaptiveBlackWhite`. | Verified in `docs/v2/phase7-runtime-screenshots/08_filters.png` (`1 of 4` header, crisp `B&W` lines) and `flutter test` (`46/46`). |
| 4 | Dark-mode contrast in `Save PDF` | Added `chipTheme` (`selectedColor: tk.primary`, `checkmarkColor: tk.onPrimary`) and `segmentedButtonTheme` (`tk.primary` / `tk.onPrimary` selected state) in `lib/main.dart`. | Verified in `docs/v2/phase7-runtime-screenshots/11_save_pdf.png`. |
| 5 | Compression labels & target clarity | Simplified labels in `lib/export_dialog.dart` to `Balanced`, `High quality`, `Maximum compression`, `Custom size`, and added `Estimated target: ~X KB` label. | Verified in `docs/v2/phase7-runtime-screenshots/17_compression.png`. |
| 6 | Navigation & Back across PDF utilities | Verified `Split`, `Reorder`, `Add Watermark`, `Remove Watermark`, and `Compression` flows in `integration_test/phase6_1_realistic_workflow_test.dart` on iPhone 16 simulator. | `flutter drive` passed ("All tests passed."). |
| 7 | Analyzer & lifecycle cleanup | Fixed `curly_braces_in_flow_control_structures` info hints in `lib/export_dialog.dart` and `lib/screens/multi_page_review.dart`, and replaced the `350ms` `TextEditingController` disposal delay in `lib/edit_page.dart` with lifecycle-safe `_AddTextDialog` (`State.dispose()`). | `flutter analyze --no-fatal-infos`: 10 baseline `info` hints, 0 errors, 0 warnings; `flutter test`: `46/46` passed. |

---

## 2. Section B — Hardware & Simulator Coverage

- **Connected (`flutter devices` / `adb devices` / `xcrun devicectl`):** `iPhone 16` simulator, `macOS`, `Chrome`, and wireless `Riyans Nitya Chaitany Sachidanand Damodar` (`00008140-001A00E80AFB001C`). `Motorola Edge 60 Stylus` (`ZA222XNYZZ`) was not attached via USB.
- **iOS Deployment Check:** Signed release `Runner.app` (`170.1 MB`, team `NSM9XYA2RN`, `com.aloktiwari.harekrishnatozpdf`) installed in-place on `Riyans Nitya Chaitany Sachidanand Damodar` without clearing existing app data and launched via `xcrun devicectl`.
- **Physical-Device Testing Status:** **Pending manual verification** on both Android (`Motorola Edge 60 Stylus`) and iOS (`Riyans' iPhone`) per [phase7-manual-checklist.md](file:///Volumes/MacProjects/Projects/Antigravity/harekrishn-atoz-pdf/docs/v2/phase7-manual-checklist.md).

---

## 3. Section C & D — Automated Verification & Final Release Builds

- **`flutter analyze --no-fatal-infos`:** Passed (`10` baseline `info` issues, `0` errors, `0` warnings).
- **`flutter test`:** Passed (`46/46` tests, including Phase 7 1/3/5/10/20-photo + 12MP benchmarks).
- **`git diff --check`:** Passed (exit code `0`).
- **iOS Simulator Integration Workflow (`flutter drive` on `iPhone 16`):** Passed ("All tests passed."), captured screenshots in `docs/v2/phase7-runtime-screenshots/` and packaged into `Scantra-Phase7-Screenshots.zip` (`3.3 MB`).
- **iOS Release Build (`flutter build ios --release --no-codesign`):** Passed (`build/ios/iphoneos/Runner.app`, `168.5 MB`).
- **ARM64 APK Size Reduction (`155.6 MB` → `83.6 MB`):** Earlier M2 ARM64 build lacked `--split-per-abi`, so Gradle still bundled `armeabi-v7a` and `x86_64` `.so` libraries alongside `arm64-v8a`. `--split-per-abi` stripped non-ARM64 ABIs while preserving every required `arm64-v8a` library (`libflutter.so`, `libapp.so`, `libmlkit_google_ocr_pipeline.so`, `libpdfium.so`, `libpdfrx_pdfium_gate.so`, `libtranslate_jni.so`, `libdigitalink.so`, `libbarhopper_v3.so`, `liblanguage_id_l2c_jni.so`, `libimage_processing_util_jni.so`).
- **Signed Android Release APKs (`/Volumes/MacProjects/Releases/Scantra/V2-Milestone-2.1-Final/`):**
  - `Scantra-V2-M2.1-ARM64.apk` (`83.6 MB` Flutter / `80M` on disk)
    - SHA-256: `f8d33cde22fc964618ca6a1967a25a6914c47221a86f2e2ec9da7b28ef4bd592`
  - `Scantra-V2-M2.1-Universal.apk` (`214.6 MB` Flutter / `205M` on disk)
    - SHA-256: `889a064f9c39a826e05b934e45ef5f0c4b0325d4c2ccaa8eae7c8712fbd4f06f`
  - **Application Identity (`aapt2 dump badging`):** `com.harekrishn.atozpdf`, `versionName='1.0.12'`, `versionCode='2014'`, `minSdkVersion='24'`, `targetSdkVersion='36'`, `debuggable: false`.
  - **`apksigner verify --verbose --print-certs`:** Both APKs **Verified** (APK Signature Scheme v2, 1 signer: `CN=Harekrishn AtoZ PDF, OU=Mobile, O=Harekrishn, L=Bengaluru, ST=KA, C=IN`, cert SHA-256 `089063d87d20d163a5b59861baa5118ad443e1c74293d1b5edc397d337a65db2`).
