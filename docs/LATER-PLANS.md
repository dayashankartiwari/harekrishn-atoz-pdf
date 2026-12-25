# Plans kept for later

## Open .pptx and .xlsx files and convert them to PDF (decided 2026-12-26: later)
Job 2 of the Excel and PowerPoint request. Job 1 (scan or PDF into Excel or PowerPoint) is built first.

Why it is not done now: a .pptx or .xlsx holds drawing instructions, not a page picture. Showing it correctly needs a full office rendering engine (themes, fonts, shapes, charts, SmartArt, formulas, page breaks).

| Way | Result | Cost |
|---|---|---|
| Convert on a server | Full quality | Monthly server cost, files leave the phone, privacy policy and store forms change, no longer fully offline |
| Office engine inside the app | Good quality, offline | Very large download per phone type, no ready Flutter build known |
| Paid conversion SDK | Good quality, offline | Licence fees, Flutter support and price not checked |
| Own renderer (text and pictures only) | Approximate: no charts, shapes or exact look | Several weeks of work, never fully correct |

Decision needed from the owner: accept a server and its cost, or accept the approximate offline version.
