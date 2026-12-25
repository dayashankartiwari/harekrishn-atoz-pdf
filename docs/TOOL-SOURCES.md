# Where tools get their document (v1.2.41)

## Document chooser
Tools open one sheet, "Choose a document". Code: `_askDocSource` in `lib/library_page.dart`.

| Row | What it does |
| --- | --- |
| Camera | Scans new pages, saves them as a document, then the tool runs on it |
| Gallery (Photos on iPhone) | Same, from pictures chosen in the gallery |
| Files | A PDF, Word or picture file from the phone. Word is turned into a PDF first |
| My Files | A document already in ScanFam |

These tools show only Files and My Files, because they start from a PDF or a document: Merge, Split, Reorder, Edit, Compress, PDF to images, JPG export, PNG export, Save as text and Print. Unlock PDF and Unmask PDF also show only Files and My Files, with locked-file wording.

All other tools show the four rows: Add and Remove Watermark, Sign, Add text, Doodle, Highlight, Lock, Mask, Crop, Rotate, Enhance, Extract pages, Extract text, Translate, Rebuild.

Merge: Files picks two or more PDF or Word files and merges them. My Files opens the folder so the files can be picked.

## ID Card
The ID Card tile opens the sheet Camera, Gallery (Photos on iPhone), Files. Camera opens a camera locked to ID card (no mode row). Gallery and Files pick the front, then ask about the back and pick it from the same place. The Scan screen camera still has the ID card mode in its mode row.

## Picking Word files
- Android greys out .docx files whose type it does not know. The pickers show every file and check the name after picking (`FileType.any`).
- A file that is not PDF, Word or a picture gives the message "Pick a PDF, Word or picture file".
- `docxToTempPdf` in `lib/convert/convert_tools.dart` turns a Word file into a temporary PDF.
- The Add sheet (+) Files row uses `pickFilesAsTempPaths` in `lib/pickers.dart` and accepts the same files.

## Convert (Tools screen)
Each tile opens one sheet. Code: `_runConvert` in `lib/library_page.dart`.

| Row | To PDF | To Word | To Image | To Text |
| --- | --- | --- | --- | --- |
| Camera | Scan, save as PDF | Scan, read words, make .docx | Not shown | Scan, read words |
| Gallery (Photos on iPhone) | Same, from pictures | Same | Not shown | Same |
| Files | Picture, Word or .txt | PDF, picture or .txt | PDF, Word, picture or .txt | PDF, picture or Word |
| My Files | Save a PDF copy | PDF to .docx | JPG or PNG pages | Read the words |
| Type text | Yes | Yes | Yes | No |

To Image starts from a document, so its sheet shows Files, My Files and Type text only.

- Files looks at the file type. A file type a tile cannot use shows "Pick a ..." and nothing runs.
- A picked PDF or picture is first saved as a document in My Files, then converted.
- A .txt file is read and goes the same way as typed text.
- Search results still run the older single tools (From photos, From Word and so on).
- From text opens a box to type or paste text. The text is written as a Word file, laid out as a PDF, and then saved or drawn as JPG or PNG pages.
- Word to Text reads the words of a .docx and saves a .txt file. Tables become tab-separated lines.
- Code: `convertTextToPdf`, `convertTextToDocx`, `convertTextToImages`, `convertDocxToText` in `lib/convert/convert_tools.dart`. Tool ids are in `lib/tools/tool_registry.dart`.

## Scripts and fonts
- Lines with letters outside Latin, Greek and Cyrillic are drawn as a picture with the phone's text engine (`lib/convert/raster_text.dart`), so Hindi, Arabic and similar scripts are shaped correctly.
- Bundled fonts (in `assets/fonts`, registered in `pubspec.yaml`): Noto Sans Devanagari, Bengali, Gujarati, Tamil, Telugu, Arabic and Noto Sans SC (Chinese and Japanese).
- Marathi uses the Devanagari font. Japanese kanji are drawn in the Chinese style.
- The Chinese font adds about 17 MB to the app.

## Translations
- New labels exist in 16 languages. They are not checked by native speakers.

## Not tested on a phone
- All screens, the camera and QR layout, Word conversion, Text to Image and the bundled fonts on real phones. Checked on the laptop: the solver, text to PDF, Word to text, and the shaping of each script.
