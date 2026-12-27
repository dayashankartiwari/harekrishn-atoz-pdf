# Scan quality test set

Purpose: make scan quality the best part of ScanFam, and measure every change instead of guessing.

## How it works
1. Pages live in `test_assets/scan_quality/` (PNG or JPG).
2. The test `test/scan_quality_test.dart` runs every page through every filter and prints one table.
3. The table shows four numbers per page and filter:

| Number | Meaning | Better is |
|---|---|---|
| sharp | How crisp the edges are | Higher |
| range | Difference between darkest and lightest parts | Higher |
| paper | How white the paper is (0 to 255) | Higher |
| flat | How even the paper is | Lower |

4. CI prints the table in the log of "Analyze and unit tests". Compare it before and after a change.

## The pages
The first nine are drawn by `tool/scan_quality/make_samples.py` (clean, shadow, dim light, blur, noise, tilted on a desk, receipt, colour with stamp, finger on the page). They are always the same, so numbers can be compared over time.

## Adding real photos
Put real scans in `test_assets/scan_quality/` (crumpled pages, dim rooms, books, receipts, ID cards). The repository is private, but do not add photos of documents that hold personal details. Cover or blur those first.
