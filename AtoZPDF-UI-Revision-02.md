# Harekrishn AtoZ PDF • UI revision 02
## Paste or attach this entire brief to the coding agent

Implement this revision in the CURRENT Flutter app for Android and iOS. The user has tested the first redesign and rejected its repetitive cards, crowded editor and awkward transitions. This brief supersedes conflicting visual and navigation directions in the earlier redesign prompt, particularly its duplicated search, four large Quick tools cards, Pinned section in Tools and persistent editor controls. Keep working features and the existing product identity. Do not start over from an old ZIP.

Work on the current feature branch. Inspect git status, preserve local edits, signing and SDK paths, and record baseline analysis and test results. Do not commit, push, publish, reset the repository, erase data or change app IDs. Use synthetic documents for all screenshots, recordings and tests. The receipt in the reference contains personal information. Never include it in code, assets, test fixtures or documentation.

**Priority order** — Fix the crop transition and system-bar overlaps first. Then implement the editor, navigation, Home, Tools, first-use help, export and startup. Continue to working code and verification. A plan alone is insufficient. If a native build or device is unavailable, finish independent work and report the exact missing verification.

## Evidence and design direction

Read the eight screenshots by content. The first six show problems. The final two are references for interactions and composition. Use original artwork and app-specific text.

| Screenshot | Change required |
|---|---|
| 18.56.32 • Save to phone or share | Replace the sparse modal, dropdown, permanent password fields and staggered buttons with a focused export sheet. |
| 18.58.21 • Home | Fix header under status icons, duplicate search, repeated boxed controls and “1 pages”. |
| 18.58.30 • Tools | Stop filters sliding under the clock, remove the duplicate pinned group and replace long rows of repeated descriptions. |
| 18.58.39 • Crop | Fix the blank rectangle at top left, stark white theme change, technical warning and weak action hierarchy. |
| 18.58.49 • Home visible behind editor | Highest priority. Eliminate every intermediate Home frame, double header, floating dock and false “No pages” state. |
| 19.03.39 • Circled controls | Replace three stacked strips of text controls with visual presets and a contextual toolbar. The nearly white page also warrants a filter-quality check. |
| 19.05.53 • Editor reference | Use the actual page as each filter preview, clear selection, compact labelled rotate/adjust icons and a prominent Done button. |
| 19.07.10 • Launch reference | Use a restrained dark launch canvas, one centred original PDF mark and compact branding near the bottom. |

## P0 — Make import, crop and edit one uninterrupted journey

**Reproduce before editing.** Import one image, then two, then ten. Confirm each crop. Inspect both first and last transitions in slow playback. Trace the active implementation from the image picker to the first painted editor page, including native scanner returns, adding pages to an existing document and all loading overlays. Inspect current equivalents of lib/crop_flow.dart, crop_page.dart, library_page.dart, edit_page.dart and any new screens or router.

In the earlier source, cropFlow awaits Navigator.push, then runs cropToQuad after the crop route returns. The caller opens the editor later. Check if that pattern still exists. It can expose the parent during async work. Also check transparent Scaffold backgrounds, non-opaque routes, global GlassBackground, uninitialised editor state and simultaneous parent and editor overlays. Diagnose the live code before choosing the fix.

- Create one opaque full-screen import session above the navigation shell. Use a single route with a state controller or a nested navigator. Keep an opaque canvas mounted for selection, cropping, processing and editor handoff. Hide the dock throughout. Preserve the originating Home/Files/Tools screen for intentional exit only.
- Enter the session before launching the native picker where feasible. Treat picker cancellation, crop cancellation, keep whole image and crop confirmation as distinct results. A null result must not silently accept every page. On Back revisit the previous page with its crop intact. On first-page cancellation return to the source once. Preserve edits when adding a page is cancelled.
- On confirm, disable repeated taps and show immediate pressed feedback. Keep the current crop visible until the next page or editor is ready. Run expensive work away from the UI thread where safe. If slow, show “Preparing page 2 of 4…” on that same surface. Avoid artificial sleeps and blank intermediary routes. Cancel or ignore stale async completions after exit. Release unused image buffers.
- Initialise the editor with a valid first page and preview. Keep the session background opaque during transition. A simple replacement after popping to Home still fails. For multi-page crops transition directly to the next crop. Use a brief crossfade only between ready states, preserving an opaque background even with reduced motion. On failure retain the selected image and offer Retry or Cancel.
- **Proof:** add a test with a deliberately delayed crop/render future. Pump intermediate frames before, during and after route changes. Assert no visible Home title, Quick tools, dock, duplicate app bar or “No pages”. Include double tap, Back, failed decode and cancellation. Record the actual flow on a phone or simulator and inspect frame by frame. Never mark visual verification complete from a static final screenshot.

**Safe areas.** Audit global SafeArea, edge-to-edge layout, sliver headers, status-bar icon brightness, keyboard and gesture insets. Give each inset one owner. Background may extend behind system bars, interactive content must stay clear. Keep the Tools header and chips below the status bar even when collapsed. Last item scrolls fully above the measured dock plus 16dp. Check the Android three-button navigation bar and iPhone home indicator.

## P1 — Editor with real filter previews

The document must dominate. Use an opaque graphite editing canvas in both themes with high-contrast controls. No background Home content. Fit the complete page on entry without stretching. Preserve pan/zoom. If an original scan is too bright, let the user compare it with the processed image. Check whether automatic enhancement is clipping faint text. Never overwrite original pixels.

**Normal editing view**

1. Top bar: Back, editable filename with rename affordance, Undo, Redo and Save. Move less important actions to overflow on small screens. Save is visually distinct from accepting a crop or filter.
2. Large page viewport with a small “2 of 4” indicator. Tap the page count to open the reorder/add/remove page tray. Keep a visible add-page action. The tray is distinct from filter samples.
3. A single contextual action bar with visible labels: Crop, Filters, Rotate, Mark up, More. Keep Sign, Add text, Highlight, Mask, Watermark, OCR, Reorder, Protect and other existing functions reachable. Move OCR language and the switch into Text recognition settings or export. Keep OCR defaults and language preference intact.

**When Filters is tapped, replace the normal lower controls with a dedicated filter tray.**

- Render the current cropped page through the actual PageFilter implementations. Suggested mapping: original → Original, magic → Enhance, grayscale → Grayscale, blackWhite → B&W, clean → Clean. Check the live enum. Never invent filters by giving identical previews different names.
- Use a single scrollable filmstrip with approximately 64×76dp portrait preview areas, 10–12dp gaps and a short caption beneath each. Fit four full items and a hint of the next on a typical phone. Preserve aspect ratio and display enough detail to judge the effect. A selected preview has a 2dp blue outline, check symbol, bold caption and selected semantics. Bring the selection into view.
- Below the filmstrip use a simple row: counterclockwise arrow “Left”, clockwise arrow “Right”, sliders “Adjust”, filled blue “Done”. Controls are aligned, at least 48dp tappable and never clipped. Adjust opens live brightness and contrast sliders with Reset. Implement actual rendering and saved output, including undo. Do not ship a decorative Adjust icon.
- Replace the large scope segmented control with a compact “This page ▾” menu in the tray header. Offer “All 4 pages” for multipage documents only. Default edits to this page. An explicit all-pages choice applies as one undoable edit. Cancel restores the exact prior state. Done accepts changes and returns to normal editing. Hold the large preview to compare with Original and provide an accessible alternative.
- Offer at most one relevant hint, e.g. “Try B&W for printed text” or “Use Original to keep faint details.” Do not claim automatic image analysis unless implemented. Never auto-apply a suggestion.
- Generate previews from a small cached working image, keyed by document/page revision, crop, rotation, adjustment and filter. Bound memory and discard outdated results. Render the selected preview promptly. Apply full fidelity on commit/export. Keep masks and annotations aligned and rebuild text after pixel changes. Include tests for faint pencil, faded receipt, colour photo, landscape and multi-page documents.

**Crop screen.** Use the same canvas as the editor. Back arrow, “Crop · 2 of 4” and “Next” or “Done”. High-contrast handles, subdued outside mask, magnified corner detail while dragging. Lower controls: Detect edges, Full image, Rotate. When detection fails use “Drag the corners to fit your page.” Do not leave a missing-icon box. Preserve full image, previous page and batch crop actions.

## P2 — A simpler app shell

Use one navigation scheme: **Home · Files · Scan · Tools · Search**. Scan is an action. Keep the bottom Search destination as the only global search entry. Delete the Home search bar. Open Search focused, with Files, Text and Tools results. Within Tools use category navigation and route tool queries through the same Search destination with its Tools filter. No duplicate global search icons. Preserve scroll positions when returning, while closing and concealing Safe on exit.

**Home** — Show the original mark, a readable app title and Settings with status bar clearance. Use a single clean row of four customisable shortcuts with 26dp icons above labels: Extract text, Compress, Sign, Merge. Remove the four heavy rectangles and redundant labels. Use a two-column arrangement if the translations need room. Edit shortcuts through a single overflow action. Replace the isolated Photos and Files buttons with one “Import” action opening “Choose photos” and “Open a file”. Keep Files for navigating the library.

Place Recent immediately below. Show real, uncropped portrait previews, a readable name, a restrained metadata line and one overflow menu for favourite, rename, move, share and delete. Use alignment and dividers rather than a new rounded box per row. Example: “1 page · 167 KB · 6:54 PM”. Use proper locale-aware plurals. New files can default to “Scan · 16 Dec, 6:54 PM” or the source filename. Preserve existing names, provide inline rename and avoid ambiguous duplicates. For no documents show one short helpful message and a first action. Do not pad an empty library with fake content.

**Tools** — Replace the tall catalogue with a compact sectioned icon grid, inspired by a well-organised utility drawer. One page heading “Tools” and a compact “Jump to” menu linking to section anchors. Remove the top chip rail and Pinned block. Each action appears once in the catalogue. Pinning changes the four Home shortcuts only. Tools must be useful without remembering a feature's category.

| Section | Order and suggested labels |
|---|---|
| Create | Scan document, Take photo, Photos to PDF, ID card, Open file, QR scanner |
| Organise | Merge PDFs, Extract pages, Reorder, Compress |
| Edit | Crop, Rotate, Enhance, Add text, Edit text, Highlight, Sign, Watermark |
| Read and convert | Extract text, Translate, Rebuild layout, Export JPG, Export PNG, Save text, Write by hand, Solve maths |
| Protect | Add password, Mask details, Find sensitive text, Safe, App lock |

Reconcile this inventory with the actual registry before coding. Consolidate synonyms only when the underlying operations are identical. Keep existing features absent from this table. No fake premium symbols. Place a one-line section heading above a quiet open grid. Three columns on standard phones, two for narrow or large-text layouts, four or more on tablets when labels fit. Minimum cell width about 98dp, section gap 24dp, row gap 16dp, consistent 48dp icon area and aligned two-line label region. Grow rows for long translations. Avoid enclosing each cell in a card. Tools open with one tap, long press or an accessible menu allows Pin to Home and How to use. Descriptions belong in first-use guidance, not under every icon.

**Icon brief** — Create a single semantic icon map shared by Home, Tools, Search and editor. Use one coherent family of 24dp outlines with consistent stroke and optical size. Custom vector compositions are fine if needed. Pair visual meaning with a short caption:

| Action | Visual metaphor |
|---|---|
| Scan / Take photo / QR | Page in viewfinder / camera body / QR modules |
| Extract text / Add text / Edit text | T inside scan corners / T with plus / text lines with pencil |
| Compress / Merge / Extract pages | Inward arrows / two sheets joining / single sheet leaving a stack |
| Sign / Write by hand | Nib over a signature line / handwritten stroke beside typed letters |
| Rotate / Reorder | Curved arrow around a page / stacked pages with drag handles |
| Filter / Adjust | Overlapping toned circles / horizontal sliders |
| Mask / Password / Safe | Page with blacked-out lines / padlock on PDF / safe door |
| Import / Share | Arrow entering a tray / platform share glyph |

Check each icon at actual size and in both themes. Add pressed tint, optional light haptic on completed actions, accessible label, disabled state, visible keyboard focus and correct RTL behavior. Never mirror rotation direction or document content.

## P3 — Teach each tool once, at the point of use

Implement shared ToolGuide metadata keyed by stable tool ID and guide version. Cover every user-facing tool, including editor-only tools. Reuse the same guide across different entry points. On first invocation show a compact contextual tip or bottom sheet anchored to the relevant control. Include its icon, action title, one sentence explaining the result, two or three concise steps and a meaningful CTA. For direct controls such as Rotate use a small inline hint instead of a modal. Avoid blocking the camera or stacking tips and permission prompts. One guide at a time.

- “Got it” or the relevant CTA acknowledges the guide and continues the requested action exactly once. Provide Skip per guide, a global choice to disable tips, a persistent “?” entry inside each tool and Settings → Help → Show tips again. Persist on acknowledgement or explicit skip, not while building a widget. Back or accidental dismissal preserves the previous screen and work. Version only materially changed instructions.
- Store guide state locally. Preserve preferences across app updates and language changes. Localise every guide. Test fresh install, second use, app restart, screen reader, reset, cancellation, and invoking the same tool from two routes.
- Write specific, short instructions. Never claim an irreversible action for an editable mask.

| Tool | Sample guidance | CTA |
|---|---|---|
| Extract text | Choose a clear page. Select the writing system, then review the words before copying. | Choose a page |
| Merge PDFs | Select at least two files. Drag them into order, then save a new PDF. | Select files |
| Compress | Choose a size limit. Check the preview before saving a smaller copy. | Choose a PDF |
| Crop | Drag the corners around the page. Tap Done to apply the crop. | Got it |
| Filters | Tap a preview to change the page. Press and hold the image to compare. | Try filters |
| Sign | Draw your signature, then drag it into place. Use the handles to resize it. | Draw signature |
| Mask details | Cover private text. Review the exported copy before sharing. | Select a page |

## P4 — Export and first impression

**Export.** Replace the awkward centre dialog with an adaptive bottom sheet on phones and a bounded panel on tablets. Show “Export”, a small preview, editable filename, page count and size. Use an icon and value row for Format, Size and Text recognition. Reveal language when OCR is enabled. Offer PDF, JPG, PNG and TXT only where supported. Hide irrelevant options for non-PDF output. Show “Protect with password” off for a new unprotected file. Reveal password and confirmation only when switched on. Never silently remove existing protection. Preserve masking, watermark choices and all size presets. Keep content scrollable above keyboard and system bars. Provide aligned bottom actions “Save to device” and “Share” with distinct icons. No giant blank gaps, staircase of buttons or third Cancel button in the middle. Provide close, drag dismiss and Back. Report actual progress, cancellation, failed export and real measured size when a target cannot be met.

**Native launch and onboarding.** Match the last reference's simplicity. Use a solid deep graphite background #151924 and one centred original folded-page PDF mark (roughly 80–92 logical pixels). Use the existing app mark where appropriate or draw an original folded-corner mark with a small PDF label and a restrained brand accent. Do not copy the reference logo, rename the product or replace the launcher icon. Follow Android system splash constraints including icon masks and the iOS static launch storyboard. Match the first Flutter frame to the system background and mark so there is no duplicate splash or white flash. Keep the native launch screen static. Only if real initialisation takes long enough, show a small indeterminate line and “Harekrishn AtoZ PDF” near the bottom of the Flutter loading view. No fake progress, mandatory delay or marketing slogan. Respect reduced motion, lock gate, existing completion flags and startup recovery.

For a new user, follow with one simple welcome view using an original document illustration, “Scan your first page”, “Scan a document”, “Import a file” and a low-emphasis “Explore tools” link. Offer language in a compact selector. Existing users proceed to the gated Home without replaying onboarding. No looping launch animations.

## Visual rules throughout

Preserve subtle glassmorphism on the dock and active sheets only. Use solid reading and editing surfaces, no background blobs behind content, no nested glass cards, heavy outlines, emoji, decorative gradients or repeated pills. Use one primary blue action colour and limited teal for completion, red for destructive actions. Dark canvas #0D1119, controls #19212D, primary text #F4F6FA, supporting #B6C0CE, accent #86B5FF on #10213A. Light canvas #F6F7FA, controls #FFFFFF, text #141C29, supporting #49586D, accent #1857BA. Maintain readable contrast over composited glass. Use native system fonts, heading 26/32 semibold, section 18/24, body 16/22, labels 13/18 medium, responsive scaling. Use 16–20dp page margins, an 8dp spacing rhythm and a 48dp minimum hit area. Consistent wording, locale-aware dates and pluralisation in all 16 supported languages. Respect screen readers, reduced motion, increased contrast, system back and RTL.

## Verification and handoff

- Run flutter analyze, flutter test and git diff --check. Build Android debug and iOS simulator where available. Preserve the existing release signing setup. Test actual Android and iOS views, including dark/light, 320/360/390/430dp, tablet, landscape, keyboard, 100/130/200% font scaling, English, Hindi, Marathi and Arabic. Report the actual subset tested.
- Add regression tests for crop handoff, stale previews, multi-page scope, Undo, cancellation, guide persistence, unique tool IDs, lock isolation, password visibility, plural labels, dock clearance and reachable final actions. Verify that a one-page item says “1 page”, the header clears the clock and 500 KB export respects the actual byte limit or explains a miss. Test existing saved documents with synthetic fixtures, OCR, signature and safe-file access.
- Provide before/after images of Home, Tools, Crop, Filters, Export, launch and one guide. Include a slowed crop-to-editor recording or an intermediate-frame test if recording is unavailable. Inspect screenshots and fix any clipped or repeated controls. Show the Apple and Android outcomes separately. Do not claim a device check you did not perform.
- Finish with root cause and fix, files changed, test results, build outputs and remaining limitations. No hidden changes to signing, no automatic commits. Start the live repository audit and implementation now.
