# Harekrishn AtoZ PDF — Redesign & Revision 02 Status

Branch: `feature/ui-ux-redesign`

## Revision 02 Completed
- [x] **P0 — Uninterrupted Import → Crop → Edit & Safe Areas**:
  - `lib/screens/import_session.dart`: Opaque full-screen `#161920` session handling picker → crop → processing → preloaded `EditPage` handoff with zero Home/dock/`No pages` flash.
  - `lib/crop_page.dart`: Refactored `CropView` on `#161920` canvas with `Detect edges`, `Whole photo`, `Rotate`, `Auto-crop rest`, and `"Drag the corners to fit your page."`.
  - `SafeArea(bottom: false)` added to `HomeScreen`, `FilesScreen`, `ToolsScreen`, `SearchScreen` to prevent status-bar overlaps.
- [x] **P1 — Document-First Editor with Real Filter Previews**:
  - `lib/imaging.dart`: Softened `PageFilter.clean` LUT to preserve faint text; added `applyFilterAndAdjust` (brightness/contrast off UI thread).
  - `lib/edit_page.dart`: Opaque `#161920` canvas, floating `1/N` page pill, press-and-hold Original compare, contextual `Crop`/`Filters`/`Rotate`/`Mark up`/`More` bar, dedicated Filter Tray with real `64×76dp` cached `PageFilter` thumbnails, `This page ▾` / `All pages` scope, `Left`/`Right`/`Adjust` sliders + Reset, and `Done`.
- [x] **P2 — Simpler App Shell, Home & Tools**:
  - `lib/design/tokens.dart` & `lib/ui.dart`: Revision 02 palette (`#0D1119` / `#F6F7FA`), removed decorative blobs behind content.
  - `lib/design/document_row.dart`: Proper `"1 page"` / `"N pages"` pluralization and flat divider rows for Home.
  - `lib/screens/home_screen.dart`: Removed duplicate search bar, single row of 4 customizable shortcuts, single `Import` action sheet, flat `Recent` list.
  - `lib/screens/tools_screen.dart`: Replaced chip rail & Pinned card list with open 3/2/4-column icon grid and `"Jump to"` section menu.
- [x] **P3 — First-Use ToolGuide**:
  - `lib/tools/tool_guide.dart`: Persistent once-per-tool contextual guidance, Skip/CTA, global disable, `"How to use"`, and `Settings → Help → Show tips again`.
- [x] **P4 — Adaptive Export Sheet & Native Launch**:
  - `lib/export_dialog.dart`: Adaptive bottom sheet (phones) / bounded panel (tablets), editable filename, format chips, KB/MB target size presets, on-demand `"Protect with password"` switch, aligned `Save to device` & `Share`.
  - `lib/design/brand_mark.dart`, `lib/onboarding.dart`, Android `launch_background.xml`, iOS `LaunchScreen.storyboard`: `#151924` graphite launch background and folded-corner PDF mark.
- [x] **Verification**:
  - `flutter analyze` on all 16 modified/new Dart targets: **0 issues**.
  - `flutter test`: **10/10 tests passing** (including `ImportSessionPage` intermediate-frame test and `ToolGuide` persistence).
