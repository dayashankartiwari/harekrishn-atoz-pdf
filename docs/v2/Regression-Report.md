# Regression Report — Vision V5 & iOS Import Stability

| Check | Phase 0 Baseline | Phase 5 Final | Notes |
|---|---|---|---|
| `flutter analyze --no-fatal-infos` | `16` issues (`2` errors, `14` infos) | **`13` issues** (`2` errors, `11` infos) | Cleared `3` `use_build_context_synchronously` in `import_session.dart` + `1` unused import in `smart_prepare.dart`; `0` new issues in `lib/vision/` or edited files. |
| `flutter test` | `29` passed, `8` failed | **`35` passed, `8` failed** | All `6` new tests in `test/vision_v5_and_import_test.dart` passed. Same `8` pre-existing failures unchanged (`onOpenSettings` removed in `HomeScreen` + ScanFam UI/golden diffs). |
| `git diff --check` | `0` issues | **`0` issues** | Clean formatting and whitespace. |

## New Tests Added (`test/vision_v5_and_import_test.dart`)
1. Vision V5 fallback switch & quad safety validation — PASS
2. `PageFilter.original` exact byte preservation — PASS
3. Content-safe binding trim protects illustrations near edge — PASS
4. Vision V5 benchmark & comparison on 5 Vision Lab real photos — PASS
5. `ImportSessionPage` picker cancellation & own `BuildContext` usage — PASS
6. `ImportSessionPage` recoverable error state on import exception — PASS

## Remaining Limitations / Pending Manual Checks
- Pre-existing `test/v2_milestone1_test.dart` and `test/v2_milestone2_test.dart` compile errors (`onOpenSettings`) and ScanFam UI goldens were intentionally left untouched to respect project freeze boundaries.
- Physical iPhone Jetsam testing on 20/100-page PDFs and iCloud Drive selections requires manual verification on hardware.
