# Scantra V2 — Milestone 2.1 Phase 7 Manual Physical-Device Checklist

> **Status:** Physical target devices (`Motorola Edge 60 Stylus` and paired `iPhone`) were not attached during Phase 7 execution (`flutter devices` listed only `iPhone 16` simulator, `macOS`, `Chrome`, and two unrelated wireless iPhones which were intentionally skipped).
> **APK to install on Motorola Edge 60 Stylus:** `/Volumes/MacProjects/Releases/Scantra/V2-Milestone-2.1/Scantra-V2-M2.1-ARM64.apk`

## 1. Startup & Lifecycle
- [ ] Cold startup launches into the pearl-white (`#F8F9FC`) / charcoal (`#12161E`) Scantra screen with no white flash or duplicate splash screen.
- [ ] Warm startup / background-to-foreground restoration preserves the open screen and does not replay the startup animation.
- [ ] Android double-back exit confirmation works on root tabs (`Files`, `Tools`).
- [ ] Light / Dark / System theme switches synchronize across all screens and persist across restarts.

## 2. Camera & Scanner Hardware
- [ ] Camera permission prompt, denial recovery ("Open Settings"), and re-entry work cleanly.
- [ ] Live camera preview renders smoothly with flash toggle and tap-to-focus.
- [ ] Automatic document boundary detection highlights document corners without jitter.
- [ ] Auto-capture triggers on a stable frame and prevents duplicate captures.
- [ ] Manual capture button captures full-resolution photos cleanly.
- [ ] Multi-page scanning and ID card front/back capture work end-to-end.

## 3. Gallery Import, Crop, Filters & Markup
- [ ] Gallery import of 1, 5, 10, and 20 photos (including 12MP camera photos) shows document pixels in `Crop` before handles enable (no blank black canvas).
- [ ] Precision magnifying loupe tracks corner dragging; `Skip all` preserves confirmed crops and leaves remaining pages uncropped.
- [ ] Confirmation tick advances cleanly through pages and transitions to `Filters` with `Original` selected by default.
- [ ] `B&W` filter preserves faint printed text on real low-contrast paper/receipts.
- [ ] `Mark up` (Text, Signature, Highlight, Draw) allows moving, resizing, recolouring, deleting, and survives saving and reopening.
- [ ] Page deletion in Review + `Undo` restores exact page, crop, filter, rotation, and overlays; long-press drag reorder updates PDF output order.

## 4. PDF Creation, OCR, Viewer & Utilities
- [ ] `Save PDF` works in both Light and Dark mode with clear selected-chip contrast, keyboard closed by default, and opens the saved PDF in `Viewer`.
- [ ] OCR disabled by default produces fast saves with original colour preservation; OCR enabled embeds selectable/searchable text.
- [ ] `Split PDF`, `Reorder PDF`, `Add Watermark`, `Remove Watermark`, and `Compress` (`Balanced`, `High quality`, `Maximum compression`, `Custom size`) complete cleanly and navigate back reliably.
- [ ] Native share sheet, Save to device / Files, biometric lock/unlock, and existing V1/V2 saved documents open without regression.

## 5. Physical-Device Performance Targets (Measure on Motorola Edge 60 Stylus & Paired iPhone)
- [ ] First usable preview < 1 s (12MP photo)
- [ ] Filter switching < 200 ms after preparation
- [ ] Editor to Review < 300 ms
- [ ] Three-photo PDF creation < 3 s
- [ ] First PDF page rendering < 1 s
- [ ] Smooth scrolling in `My Files` and `Page Review` with zero visible frame drops
