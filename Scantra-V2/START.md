# Scantra V2 | Antigravity handoff

## Run this instruction first

Work in the existing Harekrishn AtoZ PDF Flutter project. Read this file and inspect the relevant boards once. Implement only milestone 1 now, including its tests. Do not regenerate mockups or request another design review. Report the diff, test results, screenshots and any blocked checks in one short response. No commits, pushes, purchases, external document uploads or signing changes.

## Preflight

Check git status, branch, local Revision 05.1 checkpoint and docs/v2/architecture-audit.md. The checkpoint and feature/atoz-pdf-v2 branch were proposed, not verified. If the branch or checkpoint is absent, give the exact state and a safe setup plan before editing. Preserve local edits. If only the audit is missing, inspect relevant files directly. Keep existing app identifiers, store paths, biometric protections, 16 locales and documents. Treat Scantra as configurable working copy. Do not rename store listings or ship new branding yet.

## Visual contract

00 is the approved brand and Files layout. 01 is a regenerated secondary reference for palette, Tools and AI only. Ignore its changed Files ordering, PDF badges and empty camera circle. 02 and 03 show the approved capture and save direction. 04–06 are proposed extensions. Written behaviour takes precedence over illustrative labels, sample data and generated imperfections. No mockup images in runtime UI.

Proposed starting tokens: pearl #FAFAFD, white surfaces, ink #151522, accent #4338E0, lavender #EFEEFF, charcoal #16171C, dark surfaces #25262E, dark accent #B9B4FF. Use semantic theme roles and check actual contrast. Reserve gradients for brand and primary camera. Use one geometric sans with script fallbacks, titles 28–32, section headings 20–22, body 16, supporting text 13–14 logical pixels. Use 16–20 side padding, 8 spacing increments, 14–18 radius, 48 minimum touch targets. Respect insets, text scaling, RTL and reduced motion. Use a single outline icon family. Keep top-level navigation off task screens.

## Milestone 1 | Working library with the existing engine

- Record baseline tests and device timings if available. Reuse existing Flutter services and routes. Introduce shared theme, header, shortcut, document row, primary action, sheet and bottom bar components. Avoid a second database or generic rewrite.
- Match native launch background to first Flutter frame. Centre mark without artificial waits. Preserve lock before rendering any document names or previews. Default to My files.
- Follow 00 exactly for hierarchy. Brand, Search and Settings. My files. Import / Merge / Compress above Recent. Use real first-page previews, filename, size, date, overflow. Recent selector opens Favourites and Folders. Separate remembered list/grid toggle. Empty state offers Import. Include loading, retry and no results. Keep existing files accessible.
- Files and Tools are destinations. A filled central camera button launches capture and returns to the same tab on cancel. Connect existing working tools and editor paths. Use one tool registry. Preserve access to existing capabilities. No standalone Crop, Rotate or Filters. No dead buttons, sign-in gate or cloud requirements.
- Run analyzer, full tests and diff check. Test upgrade with seeded V1 data, locked cold start, search exclusion, import cancel, tab restoration and immediate recent refresh. Render Files and Tools at 320/390/600 dp, light/dark, 200% type and RTL. Inspect before updating goldens. Stop here for first build comparison.

## Milestone 2 | Capture through save

- Board 02. Camera and gallery enter one draft. Stable page IDs own original source, crop, rotation, filter, adjustments and markup. Render image and handles together. Ignore late detection after a manual change. Tick stores crop then advances exactly once. Swipe back restores it. Skip all preserves confirmed pages. Final tick opens Filters with Original selected. Never change colour automatically.
- Done works even untouched. Return to one Review instance. Tap to edit, hold anywhere to reorder, include accessible move actions. Trash deletes with exact Undo. Handle last page safely. Adding then cancelling keeps draft.
- Board 03. Save sheet has editable name, single extension, collapsed options and pinned Save. Dismiss keyboard on option taps. Keep Fit/A4, margins, quality, password and optional OCR. Persist base PDF before OCR, preserving password protection. On failure keep draft or already saved document. Success creates one entry and replaces draft stack with Viewer. Back returns to originating library. Share directly. Export a copy for alternate formats.
- Test four distinct images, crop each, rotate one, filter another, reorder, delete/undo, save and reopen. Verify rendered pixels, order and page count. Test double taps, interrupted saves, OCR cancellation and Back after save.

## Milestone 3 | Utility and privacy screens

- 04 handles appearance, language, help, folders, favourites and privacy. Use app authentication for Safe. Password protection writes a separate encrypted copy. Verify opening in an independent reader. Removing protection requires the valid password. Reversible masking must never be called permanent redaction.
- 05 handles compression, conversion, merge and split. Show estimated vs measured size, disclose missed custom targets. Validate ranges and merge order. Never overwrite inputs. Keep Office conversion deferred until an engine passes fidelity and privacy review.
- 06 captures both ID sides on ONE output page. Allow retaking either side. Use synthetic test cards. Optional shadow correction and sharpening require preview, reset and explicit Apply. Preserve original content. Keep unsupported Book mode hidden.

## Milestone 4 | Optional intelligence

Open Ask from Viewer. Answer from selected document with tappable page evidence or say evidence is missing. Summarise and translate selected text. Cloud off by default. Explain the exact content sent and provider before consent. Exclude locked files, keep secrets server-side and avoid document logs. No AI dependency for capture, editing or save. No paid integration until separately authorised.

## Performance and release evidence

Use bounded adjacent preview caches keyed by page ID and edit revision. Profile decode, processing, PDF write and first viewer paint separately. Offload measured bottlenecks. Test release builds on Motorola Edge 60 Stylus and paired iPhone. Five runs per device with four 12 MP photos, OCR off, then test OCR separately. Report median, worst, peak memory and failures. Target first preview under 1 s, warm tick under 250 ms, filters under 200 ms, save through viewer under 4 s. Mark unavailable measurements unverified. Never substitute desktop timings. Before distribution verify signed Android release and physical iOS install, migration, lock, camera, share and offline workflows.
