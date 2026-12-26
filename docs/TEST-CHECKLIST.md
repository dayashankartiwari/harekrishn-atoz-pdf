# ScanFam test checklist

How to use: do every row on one Android phone and one iPhone. Write ✓ or ✗ in the two last columns. A row marked Auto is also run by GitHub (see `.github/workflows/test.yml`), but still check it by hand before a release. Keep sample files ready: one 3-page PDF, one 2-page PDF, one Word file (.docx), three pictures, one locked PDF, one QR code on paper.

## 1 Start and basics
| ID | Do | Expected | Auto | Android | iPhone |
|---|---|---|---|---|---|
| 1.1 | Install and open the app first time | Welcome tour shows, then My Files | Auto | | |
| 1.2 | Close and open again | Goes straight to My Files | Auto | | |
| 1.3 | Switch phone to dark mode | Every screen readable, no white blocks | | | |
| 1.4 | Set phone text size to largest | Text does not overflow or overlap | | | |
| 1.5 | Rotate phone (if allowed) | Nothing breaks | | | |

## 2 My Files
| ID | Do | Expected | Auto | Android | iPhone |
|---|---|---|---|---|---|
| 2.1 | Tap + | Chooser shows Camera, Gallery (Android) or Photos (iPhone), Files, My Files | | | |
| 2.2 | Create a folder, rename it, delete it | Each works | | | |
| 2.3 | Search a file name | Matching files show | | | |
| 2.4 | Switch list and grid view | Both draw correctly | | | |
| 2.5 | Open, rename, share, delete a PDF | Each works | | | |
| 2.6 | Long-press to select several files | Selection tools show | | | |
| 2.7 | Home screen eight shortcuts: change, reorder | Saved after restart | | | |

## 3 Camera (needs a real phone)
| ID | Do | Expected | Auto | Android | iPhone |
|---|---|---|---|---|---|
| 3.1 | + then Camera | Camera opens with X, Manual/Auto, flash, grid, 1x, resolution, gallery, shutter and the mode row | | | |
| 3.2 | Modes: Document, ID card, Passport, Signature, Receipt | Each takes a picture and opens the right result | | | |
| 3.3 | Tap 1x, pinch to zoom | Zoom changes | | | |
| 3.4 | Resolution High, Medium, Low | Preview restarts and works | | | |
| 3.5 | Flash, grid | Both work | | | |
| 3.6 | Auto mode on a paper | Takes the picture when the page is steady | | | |
| 3.7 | Camera open: press the lock key, wait 5 s, unlock | Camera comes back, no endless spinner | | | |
| 3.8 | Camera open: switch to another app and back | Camera comes back | | | |
| 3.9 | Deny camera permission | Shows the message and Import button, no crash | | | |
| 3.10 | Open the camera | Picture fills the whole screen, controls float on it (no grey bars or pills), blue box in the middle, last photo of Gallery (Photos on iPhone) bottom left. If photo access is denied it shows a gallery icon | | | |
| 3.11 | Open the camera (cold, then again) | No spinner, buttons show at once, picture fades in | | | |
| 3.12 | Camera open: lock the phone, unlock | App background and buttons at once, no spinner, then the picture | | | |
| 3.13 | Document: take 2 photos, tick, on Crop press Back | Camera shows again with the 2 photos kept. Done on the last screen goes Home. On the camera, X and the Back button close it and go Home, they do not open Crop again | | | |
| 3.14 | Smart Scan, Receipt, Passport: tick, then Back from the next screen | Back returns to the camera | | | |
| 3.15 | ID card tile: take the front | Camera opens in ID card mode with "Front of the card". Question shows over the camera | | | |
| 3.16 | ID card: Scan back | Camera stays, label "Back of the card", no Camera/Gallery/Files sheet. After the back photo a progress screen shows at once, then the Edit page | | | |
| 3.17 | ID card: Front only | Progress screen, then Edit page with one side | | | |
| 3.18 | Edit page of an ID card: press Back | Camera shows again, ready for a new front | | | |
| 3.19 | Take a photo, watch the time (Android and iPhone) | Shutter reacts at once. Note how many seconds until the photo is kept | | | |
| 3.20 | Gallery (Photos on iPhone): pick photos, tick, then Back from the edit screen | The photo picker opens again. Closing the picker without a choice returns to the page you started from | | | |

## 4 QR code and Math (same camera screen, no mode row)
| ID | Do | Expected | Auto | Android | iPhone |
|---|---|---|---|---|---|
| 4.1 | Tools, QR scan, Camera | Same camera screen, no mode row, starts in Auto | | | |
| 4.2 | Point at a QR code in Auto | Result sheet shows with Copy, Share, Open link | | | |
| 4.3 | Switch to Manual, point at QR, press shutter | Result sheet shows | | | |
| 4.4 | Press shutter with no code in view | Message: no code in view | | | |
| 4.5 | QR from Gallery/Photos and from Files | Code in the picture is read | | | |
| 4.6 | Main scanner: tap the QR code chip | Same screen switches mode, no new screen | | | |
| 4.7 | Tools, Solve math, Camera | Same camera screen, no mode row; photo of a sum gives the answer | | | |
| 4.8 | Math: type 12 x 4 + 3, 2x + 3 = 11, (2+3)*4 | 51, x = 4, 20 | Auto | | |
| 4.9 | Math: Write, Gallery/Photos, Files | Each fills the box | | | |

## 5 Tools (open each from Tools, run on a sample file)
| ID | Tool | Expected | Android | iPhone |
|---|---|---|---|---|
| 5.1 | Merge PDFs (2 PDFs, also a Word file) | One PDF, pages in order | | |
| 5.2 | Split PDF | Pieces saved | | |
| 5.3 | Reorder PDF | New order saved | | |
| 5.4 | Edit PDF | Opens and saves | | |
| 5.5 | Compress PDF | Smaller file, still opens | | |
| 5.6 | Sign PDF | Signature placed and saved | | |
| 5.7 | Add and remove watermark | Both work | | |
| 5.8 | Import photos, Images to PDF | PDF of the pictures | | |
| 5.9 | PDF to images | Pictures saved | | |
| 5.10 | Extract text (OCR), every script you use | Text read | | |
| 5.11 | Add text, Doodle, Highlight | Marks saved | | |
| 5.12 | Lock PDF, then Unlock PDF | Password asked, then removed | | |
| 5.13 | Mask details, then Unmask | Details hidden, then shown | | |
| 5.14 | Print PDF | Print screen opens | | |
| 5.15 | Write by hand | Writing saved | | |

## 6 Convert (one sheet per tile: Camera, Gallery/Photos, Files, My Files, Type text)
| ID | Do | Expected | Android | iPhone |
|---|---|---|---|---|
| 6.0 | Tools, tap To PDF, To Word, To Image, To Text in turn | To PDF, To Word, To Text: Camera, Gallery (Photos on iPhone), Files, My Files. To Image: Files, My Files only. Type text on To PDF, To Word, To Image | | |
| 6.1 | To PDF: Camera, Gallery, Files (picture, Word, .txt), My Files, Type text | PDF made each time, My Files gives a PDF copy | | |
| 6.2 | To Word: Camera, Gallery, Files (PDF, picture, .txt), My Files, Type text | .docx made, opens in Word. A Word file in Files shows "Pick a PDF, picture or text file" | | |
| 6.3 | To Image: Files (PDF, Word, picture, .txt), My Files, Type text | JPG or PNG choice, pictures made | | |
| 6.4 | To Text: Camera, Gallery, Files (PDF, picture, Word), My Files | Text screen or .txt made. A .txt file in Files shows "Pick a PDF, picture or Word file" | | |
| 6.5 | Text to PDF with Hindi, Tamil, Arabic, Chinese lines | All lines show, not boxes | | |
| 6.6 | Word file with a picture and a table | Layout acceptable | | |

## 7 Open and share into ScanFam
| ID | Do | Expected | Android | iPhone |
|---|---|---|---|---|
| 7.1 | In another app, Open with ScanFam on a PDF | ScanFam opens the file | | |
| 7.2 | Same with a Word file | Converted and opened | | |
| 7.3 | Same with a JPG and a PNG | Import screen opens | | |
| 7.4 | Share several pictures to ScanFam | All imported | | |
| 7.5 | Open with while ScanFam is already open | File opens, no crash | | |
| 7.6 | Open with an unsupported file (zip) | Ignored, no crash | | |

## 8 Settings, language, lock
| ID | Do | Expected | Android | iPhone |
|---|---|---|---|---|
| 8.1 | Settings opens, version shows v1.2.xx | Yes | | |
| 8.2 | Change language to each of the 16 | All screens translate, no key names shown | | |
| 8.3 | Recognition Script row | Title and value shown | | |
| 8.4 | Recommended PDF size and margin | Saved | | |
| 8.5 | App lock on, close, reopen | Fingerprint, Face ID or code asked | | |
| 8.6 | Reduced effects switch | Screens still readable | | |

## 9 Every screen look
| ID | Check | Android | iPhone |
|---|---|---|---|
| 9.1 | Back button looks the same on every screen | | |
| 9.2 | Same icons and glass look on every screen, no grey blocks | | |
| 9.3 | Gallery on Android, Photos on iPhone, in every list | | |

## 10 Before a release
| ID | Do | Result |
|---|---|---|
| 10.1 | GitHub Tests show green on main | |
| 10.2 | Run the iPhone simulator tests by hand (Actions, Tests, Run workflow, tick ios) | |
| 10.3 | Whole checklist done on both phones | |
