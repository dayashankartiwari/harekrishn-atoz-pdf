# ScanFam fix list (started 2026-12-26)

Rule: sample image first, Android and iPhone both, one build at the end. Sample image: ~/scanfam-previews/PDF-tools-and-Camera-sample-5.jpg (sections 1 to 4). Videos: ~/scanfam-previews/Video-*.mp4 (back to camera, ID Card flow, camera after screen on).

| No | Item | Sample | Status |
|---|---|---|---|
| 1 | PDF Tools (Merge, Split, Reorder, Edit, Compress): sources Files and My Files only | Section 1 | Built in v1.2.38, waiting phone test |
| 2 | To Image: sources Files, My Files, Type text (no Camera, Gallery) | Section 1 | Built in v1.2.38, waiting phone test |
| 3 | Camera look: picture fills screen, controls float, no grey bars or pills, keep the blue document box, last photo thumbnail bottom left (Gallery on Android, Photos on iPhone) | Section 2 | Built in v1.2.38, waiting phone test |
| 4 | Camera after screen off and on: no spinner, app background and buttons at once | Section 2 | Built in v1.2.38, waiting phone test |
| 5 | Camera opens fast, no loading: prepare the camera list when app opens | Section 2 | Built in v1.2.38, waiting phone test |
| 6 | Photo takes 2 to 3 seconds (seen on iPhone video): add step timers, find slow step, shutter reacts at once | None needed | v1.2.38 logs the time of each step and gives tap feedback at once. Needs one timed run on phone |
| 7 | Back from Crop or next screen returns to the camera (photos kept), in all 7 places that open the camera | Section 3 | Built in v1.2.38, waiting phone test |
| 8 | ID Card back side: when Scan back is chosen, go straight to the camera, do not show Camera, Gallery, Files again | Section 4 and video | Built in v1.2.38, waiting phone test |
| 9 | ID Card: 10 to 12 seconds blank wait on Tools page after the back photo, then Edit page. Show progress at once and make it faster | Section 4 and video | Built in v1.2.38, waiting phone test |
| 10 | Check the same wait and source sheet in other features | Done in code, see below | Open |

## Item 10 findings (code reading, not timed on a phone)

- ID Card tile asks the source sheet (Camera, Gallery, Files) for the front and again for the back. Same sheet is used by QR and Photos tiles.
- ID Card builds the page with two picture jobs (normalise, then compose at JPEG quality 100) and shows nothing while it works. This is the likely cause of item 9.
- Document, Smart Scan and Passport go camera, then the crop screen directly, so no long blank wait seen in the video.
- Back returning to Home (item 7) affects every flow that opens the camera.
