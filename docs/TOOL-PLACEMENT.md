# ScanFam tool placement rules

One rule: no tool goes on any screen without a written reason. Nothing is placed because there was space, or because it looked nice there.

## How a tool gets its place

1. Find the job the tool does for the user. Use the main verb: scan, convert, arrange, mark, protect, print.
2. The job decides the group. A tool lives in exactly one group.
3. The group decides which screens show the tool.
4. The order inside the group follows the order a person works (see "Order inside a group").
5. Write the reason in the table at the bottom of this file in the same change that adds or moves the tool.

If a tool does not fit one group, stop and ask. Do not put it in the closest one.

## Groups

| Group | The job | Test question |
|---|---|---|
| Scan and read | Bring in or read something from the real world | Does it use the camera to read paper, a card, a code or a problem? |
| Convert | Change one format into another | Does the output have a different file type than the input? |
| PDF tools | Change the pages or size of a PDF: arrange, trim, shrink, number, add or remove a watermark | Does it change the PDF file itself and keep it a PDF? |
| Markup | Put your own marks on a page: sign, type, draw, highlight | Does the person add something that was not there? |
| Protect | Control who can see the content: lock, unlock, hide, unhide | Does it change who can open or read the content? |
| Output | Get the document out of the app | Does it send the file to a printer or another person? |

Organise and Edit are one group, PDF tools. Add watermark and Remove watermark belong to PDF tools too, because they change the PDF itself.

## Where each screen shows tools

| Screen | Shows | Reason |
|---|---|---|
| Home | Four shortcuts the user chose (defaults: Import file, Merge, Compress, Edit PDF) and the Scan button | The most repeated actions need one tap. The user decides which ones. |
| Scan options sheet | Camera, Gallery (iPhone: Photos), Files | These are the three places pages can come from. Nothing else belongs here. |
| Tools screen | Every tool, in group order | One place to find everything. Groups follow the journey: get it in, change format, fix pages, mark, protect, send. |
| My Files document menu | Only tools that need a document: PDF tools, Markup, Protect, Output | A tool that needs a document is shown where a document is already chosen. |
| Editor panel | Tools that work on the page being edited: Crop, Filter, Text, Sign, Rotate, Erase | The page is already open, so only page-level actions fit. |
| Search | Every tool, by name and alias | Searching must find any tool. |

## Order inside a group

1. Opposite actions sit next to each other: Add watermark and Remove watermark, Lock PDF and Unlock PDF, Mask details and Unmask.
2. Otherwise follow the work: structure first (Merge, Split, Re-order, Delete pages), then page changes (Rotate, Crop), then finishing (Compress, Page numbers, watermark).
3. New tools go at the end of their group until someone gives a reason to move them.

## Icons and names

1. The icon shows what the tool does. Examples: water drop for watermark, open padlock for unlock, two pages joining for merge.
2. Two tools never share an icon.
3. Names start with the action: "Merge PDF", "Lock PDF". The same word is used on every screen.
4. Pictures source: iPhone says Photos, Android says Gallery. Both say Files.

## Adding a new tool

Fill this row in the table below in the same change:

| Field | What to write |
|---|---|
| Tool | Name as the user sees it |
| Job | The main verb |
| Group | One of the six groups |
| Screens | Where it shows, from the screen table |
| Reason | One sentence: why it is in this group and these screens |

A change that adds or moves a tool without this row is not ready for review.

## Code

The registry in `lib/tools/tool_registry.dart` follows these groups: `scanAndRead`, `convert`, `pdfTools`, `markup`, `protect`, `output`. The Tools screen shows them in that order. A tool with `inToolsGrid: false` (Import file, Write by hand, Solve math) is not shown on the Tools screen.

## Current tools

The Screens column is the target placement under these rules. The app may differ today until the code is changed.

| Tool | Job | Group | Screens | Reason |
|---|---|---|---|---|
| Scan | scan | Scan and read | Home, Tools, Search | Reads paper with the camera |
| ID card | scan | Scan and read | Tools, Search | Reads a card with the camera |
| QR scan | scan | Scan and read | Tools, Search | Reads a code with the camera |
| Solve math | scan | Scan and read | Search | Reads a written problem with the camera. Not in the Tools grid today. |
| Photos to PDF | convert | Convert | Tools, Search, Scan sheet (as Gallery or Photos) | Pictures in, PDF out |
| PDF to images | convert | Convert | Tools, My Files menu, Search | PDF in, pictures out |
| Extract text | convert | Convert | Tools, My Files menu, Search | Document in, text out |
| Import file | convert | Convert | Home shortcut, Scan sheet (as Files), Search | Brings a file in. Not in the Tools grid today. |
| Image to Docs | convert | Convert | Tools, Search | Picture in, Word file out |
| PDF to Docs | convert | Convert | Tools, Search | PDF in, Word file out |
| Docs to PDF | convert | Convert | Tools, Search | Word file in, PDF out |
| Docs to Image | convert | Convert | Tools, Search | Word file in, pictures out |
| Merge PDF | arrange | PDF tools | Home shortcut, Tools, My Files menu, Search | Joins PDFs into one |
| Split PDF | arrange | PDF tools | Tools, My Files menu, Search | Cuts one PDF into parts |
| Re-order pages | arrange | PDF tools | Tools, My Files menu, Search | Changes page order |
| Edit PDF | arrange | PDF tools | Home shortcut, Tools, My Files menu, Search | Opens the page editor |
| Compress | shrink | PDF tools | Home shortcut, Tools, My Files menu, Search | Makes the file smaller |
| Add watermark | change | PDF tools | Tools, My Files menu, Search | Puts a mark on every page |
| Remove watermark | change | PDF tools | Tools, My Files menu, Search | Takes that mark off |
| Sign | mark | Markup | Tools, My Files menu, Editor, Search | The person adds their signature |
| Add text | mark | Markup | Tools, My Files menu, Editor, Search | The person types on the page |
| Stamp | mark | Markup | Tools, My Files menu, Editor, Search | The person adds a ready-made mark (Paid, Approved, Draft) |
| Doodle | mark | Markup | Tools, My Files menu, Editor, Search | The person draws on the page |
| Highlight | mark | Markup | Tools, My Files menu, Editor, Search | The person marks text |
| Write by hand | mark | Markup | Search | The person writes with a finger. Not in the Tools grid today. |
| Lock PDF | protect | Protect | Tools, My Files menu, Search | Needs a password to open |
| Unlock PDF | protect | Protect | Tools, My Files menu, Search | Removes that password |
| Mask details | protect | Protect | Tools, My Files menu, Search | Hides private parts |
| Unmask | protect | Protect | Tools, My Files menu, Search | Shows hidden parts again |
| Print | output | Output | Tools, My Files menu, Search | Sends the document to a printer |
