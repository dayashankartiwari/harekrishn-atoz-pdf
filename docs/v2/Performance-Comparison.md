# Performance & Quality Comparison (Vision Lab 5 Real Photos)

Measured in `flutter test test/vision_v5_and_import_test.dart` (desktop Dart VM, `900 px` working width) on all 5 real evaluation photographs from `/Volumes/MacProjects/Projects/Antigravity/ScanFam-Vision-Lab/input/`. Side-by-side comparison strips (`Original | Existing autoEnhance | Mobile Vision V5`) are saved in `docs/v2/vision-v5-comparisons/`.

| Image | Working Size | Legacy `autoEnhance` | Mobile Vision V5 | Luma (Orig → Leg → V5) | Right Binding Trim Safety |
|---|---:|---:|---:|---|---|
| `01_printed.jpeg` | `900×1137` | `203 ms` | `209 ms` | `164.3 → 226.2 → 223.0` | Rejected (`34,249` hits) |
| `02_perspective.jpeg` | `900×1200` | `177 ms` | `196 ms` | `152.3 → 223.7 → 216.2` | Rejected (`57,052` hits) |
| `03_shadow.jpeg` | `900×1152` | `172 ms` | `205 ms` | `151.2 → 227.6 → 227.1` | Rejected (`10,898` hits) |
| `04_complete_page.jpeg` | `900×1200` | `185 ms` | `209 ms` | `134.0 → 203.1 → 199.2` | Rejected (`24,885` hits) |
| `05_complete_angled.jpeg` | `900×1200` | `189 ms` | `212 ms` | `123.3 → 195.5 → 188.7` | Rejected (`54,674` hits) |

## Qualitative Inspection
- **`01_printed.jpeg`:** Mobile Vision V5 visibly preserves faint blue printed lines, table borders, solid blue category headers, and bottom illustrations without the blown-out strokes seen in legacy `autoEnhance`.
- **`03_shadow.jpeg`:** Stronger shadow lifting around the dark cast shadow while maintaining crisp handwriting legibility.
- **`05_complete_angled.jpeg`:** Content-safe binding check rejected aggressive right-edge trimming, keeping 100% of the comic illustrations, top-right smiley, and spiral binding intact with richer blue fidelity.
- **Latency overhead:** `+6 to +33 ms` over legacy `autoEnhance` at `900 px` width (~`196–212 ms` total off the UI thread).
- **Python V5 reference:** Per `V5-Model-and-Quality-Report.md`, Python V5 (ONNX DocAligner + OpenCV) ran at `499–797 ms` median on Apple Silicon; Mobile V5 achieves comparable restoration quality in pure Dart with `0 MB` of added native model weights.
