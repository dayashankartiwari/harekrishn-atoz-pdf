# Scantra V2 — Milestone 2.1 Phase 7 Performance Report

## Environment Separation

| Environment | Hardware / Runtime | Measured? | Notes |
| --- | --- | --- | --- |
| Desktop Dart VM (`flutter test`) | macOS host CPU | **Yes** | Measures isolate/PDF/image encoding throughput (`lib/imaging.dart`, `lib/pdf_builder.dart`, `lib/pdf_ops/pdf_engine.dart`, `lib/store.dart`). |
| iOS Simulator (`iPhone 16`) | CoreSimulator (`C9C764A7-CE18-4D31-846A-98F789117A70`) | **Yes** | End-to-end UI workflow (`integration_test/phase6_1_realistic_workflow_test.dart` completed in 59s total including Xcode build & 16 screenshots). |
| Physical Android (`Motorola Edge 60 Stylus`) | Snapdragon 6 Gen 3 / Adreno | **No (Not Attached)** | Pending manual hardware profiling using `Scantra-V2-M2.1-ARM64.apk`. |
| Physical iPhone (paired) | Apple Silicon iOS | **No (Not Attached)** | Pending manual hardware profiling. |

> Per Phase 7 rules, desktop and simulator measurements are reported separately and are **not** claimed as physical-device results.

---

## 1. Image Processing & PDF Creation Benchmarks (Desktop `flutter test`)

Measured in `test/revision_03_1_test.dart` and `test/v2_milestone2_1_test.dart` using synthetic 12MP (`4000x3000`) JPEGs and `1200x1600` standard document JPEGs:

### Single 12MP Image Pipeline
- `readImageDimensions`: `0 ms` (median)
- `normalizeImage`: `212 ms` (median)
- `makePreview` (1100–1280 px): `283 ms` median (`355 ms` single run)
- `applyFilter(..., PageFilter.magic)` on preview: `63 ms`
- `applyFilter(..., PageFilter.blackWhite)` (integral-image adaptive threshold): `111 ms`
- `Store.save` (atomic staging + metadata write): `3 ms` (median)

### Multi-Photo `buildPdf` (1, 3, 5, 10, 20 Photos, Including 1x 12MP Photo)
| Workload | `buildPdf` Time | Output PDF Size |
| --- | --- | --- |
| 1 photo (1x 12MP) | `7 ms` | `337 KB` |
| 3 photos (1x 12MP + 2x 1200x1600) | `1 ms` | `451 KB` |
| 5 photos (1x 12MP + 4x 1200x1600) | `1 ms` | `564 KB` |
| 10 photos (1x 12MP + 9x 1200x1600) | `2 ms` | `849 KB` |
| 20 photos (1x 12MP + 19x 1200x1600) | `5 ms` | `1418 KB` |

*Note: `buildPdf` embeds existing JPEG byte streams directly into the PDF without re-decoding or re-compressing original pixels, keeping both latency and image quality loss minimal.*

---

## 2. PDF Engine & Store Async Benchmarks (Desktop `flutter test`)

Measured in `test/v2_milestone2_1_test.dart` on 1, 10, and 100-page selectable PDFs:

| Pages | `inspectPdfAsync` | `addWatermarkToPdfAsync` | `reorderPdfAsync` |
| --- | --- | --- | --- |
| 1 page | `0 ms` | `0 ms` | `0 ms` |
| 10 pages | `0 ms` | `0 ms` | `1 ms` |
| 100 pages | `4 ms` | `4 ms` | `11 ms` |

- `Store.loadPagesAsync` (4 pages): `1 ms`

---

## 3. UI-Thread & Rendering Optimizations Verified in Phase 7

1. **Zero Duplicate Crop Image Decode (`lib/crop_page.dart`)**: Replaced double-decode (`decodeImageFromList` followed by `Image.memory`) with a single `ui.Image` retained in `_decodedImg` and rendered via `RawImage(image: _decodedImg, fit: BoxFit.fill)`. Eliminates blank-frame race and cuts crop screen decode memory in half.
2. **O(N) Adaptive B&W Filter (`lib/imaging.dart`)**: Implemented `_adaptiveBlackWhite` using a single-pass integral image (`Int32List`) so local adaptive thresholding runs in linear time (`111 ms` on preview) instead of per-pixel neighbourhood loops.
3. **Bounded Thumbnail & Isolate Work**: Filter previews, PDF inspection, watermarking, and reordering remain offloaded from the main UI isolate.

---

## 4. Remaining Physical-Device Profiling Targets

On `Motorola Edge 60 Stylus` and paired `iPhone`, verify in profile/release mode:
- First usable preview `< 1 s`
- Filter switching `< 200 ms` after preparation
- Editor to Review `< 300 ms`
- Three-photo PDF creation `< 3 s`
- First PDF page rendering `< 1 s`
- Peak RSS memory and frame raster time during 20-photo import and 100-page PDF scrolling
