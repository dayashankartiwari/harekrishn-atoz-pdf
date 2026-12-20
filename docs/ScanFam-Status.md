# ScanFam: work done and current features

Status on 21 Dec 2026, app version 1.2.13 (build 32). Everything below comes from reading the code in this repository.

## Summary

ScanFam is an offline document scanner and PDF app for Android and iOS, built in Flutter with one shared code base. It scans pages, cleans them, edits them, saves them as PDF and organises them. The Android app builds and is signed. The iOS project is in the repository but has never been built, because it needs a Mac.

## What has been done

| Date | Who | Work |
|---|---|---|
| 16 Dec | Dayashankar | First version "Harekrishn AtoZ PDF" for Android, then the iOS project added so one repository builds both |
| 16-17 Dec | Alok | UI revisions 02 and 03: redesigned editor, import flow, tool guides, adaptive export, OCR and speed fixes |
| 18 Dec | Alok | Revisions 04 and 05, then the AtoZ PDF v2 audit |
| 18 Dec | Alok | Scantra V2 milestones 1 and 2 (new design system, PDF tools) and 2.1 (branding, start screen, fixes). The name was Scantra |
| 19 Dec | Dayashankar | Renamed to ScanFam. Home tab, PDF defaults, tools audit and fixes, source choice (My Files or device) for every tool, smart scanner, search bar and Settings tab, plus-button menu |
| 19 Dec | Dayashankar | Start animation, welcome tour, type and sign directly on the page, shadow and crease flattening |
| 19-21 Dec | Dayashankar | Royal navy and champagne theme for Dark and Light, theme-aware logo, new start animation, new app icon, header sizes |

The last push to GitHub before this document was v1.2.6. Versions 1.2.7 to 1.2.13 are included in the push made with this document.

## Features in the app now

### Capture and import

| Feature | Detail |
|---|---|
| Camera | Live preview, document edge outline, auto capture when the page is steady, manual shutter, tap to focus, flash (off, auto, torch) |
| Photos | Pick from gallery, take with the camera, or open from files |
| Files | Import PDF and image files from the phone |
| Plus button | Opens Camera, Photos and Import Files |
| Smart scan | After capture it checks blur and warns, warns about a duplicate page, straightens a tilted page, guesses the type (ID card, receipt, whiteboard, page), removes fingers at the edge, and suggests a file name |

### Page clean-up and filters

Filters: Original, Magic, Grayscale, Black and white, Clean and Auto. Auto stretches contrast, sharpens and flattens shadows and creases. Filters are shown on small previews and applied at full size when saving.

### Editor

| Feature | Detail |
|---|---|
| Crop and rotate | Crop with corner handles, rotate left and right |
| Edit text | Tap a recognised line on the page and type over it in place |
| Sign | Draw a signature with the finger straight on the page, then move and resize it |
| Add text, highlight, doodle | Typed labels, highlighter and free drawing |
| Watermark | Text or logo stamp |
| Mask | Cover words or areas with the smart mask and word picker |
| Pages | Add more pages, delete a page, review all pages, undo |

### Saving and export

| Feature | Detail |
|---|---|
| Formats | PDF, small PDF, JPG, PNG and plain text |
| Searchable PDF | A switch adds an invisible text layer from OCR |
| Password | Lock the exported PDF with a password |
| Defaults | PDF page size (fit page or A4) and margins (none or standard) set in Settings |
| Folder | Choose the folder when saving |

### PDF tools (25 in the registry)

| Group | Tools |
|---|---|
| Organise | Import, Merge, Split, Reorder |
| PDF tools | Edit, Compress, Sign |
| Watermarks | Add, Remove |
| Convert | Photos to PDF, PDF to JPG, PDF to Text |
| Markup | Add text, Doodle, Highlight |
| Protect | Mask, Unmask, Lock, Unlock |
| Scan | Smart Scan, ID Card (both sides on one page), QR and barcode |
| Other | Print PDF (opens the phone's share sheet with the PDF, it does not print directly), Handwriting to text, Math solver |

Every tool that works on a document asks whether to use a file from My Files or one from the device.

### Text, language and extras

- OCR screen: read text from a scan, copy it, save it as text, pick the script.
- Translate the recognised text (on-device ML Kit).
- Handwriting recognition and a math solver for expressions and equations in x.
- QR and barcode reader with share.

### Organising and finding files

| Feature | Detail |
|---|---|
| My Files | Folders, new folder, favourites, tags, rename, move, delete |
| Home | Recent documents, list or grid view |
| Sorting | By date, name or size |
| Safe folder | Locked documents need the phone's fingerprint, face or PIN, and stay out of search and Recent |
| Search | By document name and by text inside documents, plus a tool search |
| Viewer | Share, save to device, split, edit, OCR and organise from one document |

### Security and privacy

- App lock with fingerprint, face or PIN.
- Per-document lock.
- PDF password lock and unlock.
- Mask and unmask copies. Masks can be reversed, so they are not permanent redaction.
- Permissions used: internet and biometric.

### Look and feel

- Theme: System, Light or Dark, with royal navy and champagne in Dark and ivory and navy in Light.
- Logo that follows the theme, a start animation (printer pops in, page slides out, ScanFam rolls into the label, green light blinks) and a navy and champagne app icon.
- Welcome tour of four pages, which can be shown again from Settings.
- Bottom bar: Home, My Files, plus button, Tools, Settings.
- Reduced effects switch for blur and motion.
- 16 languages: English, Hindi, Marathi, Gujarati, Bengali, Tamil, Telugu, Spanish, French, German, Portuguese, Arabic, Indonesian, Russian, Chinese and Japanese. Newer texts (welcome tour, smart scan messages and some labels) are English only and fall back to English in the other 15.

### Build and tests

- Signed Android release builds. iOS needs a Mac and is not built.
- The `test` folder holds 12 test files, covering the store, layout, languages and earlier milestones. They do not run on the Linux laptop used for development.
- All image processing is written in Dart. OpenCV is not used.

## Not done yet (against the Scantra V2 roadmap)

| Milestone | Missing |
|---|---|
| M3 Intelligent capture | Live scoring for blur and glare with one cue at a time, OpenCV and Apple Vision comparison |
| M4 Image enhancement | OpenCV, Receipt and Vivid filters, book flattening, Original selected until the user picks a filter |
| M5 Searchable documents | A real search index (search is a plain text scan today), background page-by-page OCR with cancel, folder suggestions |
| M6 PDF editing | Comments, page insertion, page numbers, form filling, editing existing PDF text, a warning before editing a signed file |
| M7 Office conversion | Not started |
| M8 AI assistant | Not started (only on-device translate and language detection) |
| M9 Scan modes | Book, Receipt, Batch, Whiteboard and Business Card as camera modes |
| M10 Backup and sync | Not started |
| M11 Privacy and security | Permanent redaction, key storage review, account deletion |
| M12 Subscriptions | Not started |
| M13 Production release | Automatic checks on each push, speed measurements, accessibility review, translations of new texts, privacy policy, store images and listing |
