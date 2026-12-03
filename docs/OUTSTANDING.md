# Outstanding ledger

Items waiting for an APK rebuild. Nothing here has run on a device yet; the
compile check (lint, unit tests, Kotlin compile) is green on `main`.

## Queued (not started)

| ID | Item | Why it waits | Gate |
|----|------|--------------|------|
| 3.6 | Move export heavy work off the UI thread: background isolate with a progress callback; image decode, filter, crop, rotate, composite and encode move there. Stamp and watermark text drawing must stay on the UI thread (dart:ui). | High risk, touches the same export code as 3.1 and 3.4, cannot be proven by unit tests alone. Do after the APK is rebuilt and 3.1 to 3.5 are checked on a phone. | Export a 20-page document: the spinner keeps moving and the app does not freeze. |

## Done in code, needs a phone check after the next APK

| ID | Check |
|----|-------|
| 1.1 | Ad-free buyer stays ad-free after a cold start. |
| 2.1 | OCR a Chinese/Japanese/Korean page; import a multi-page PDF and search its text. |
| 2.2 | PDF import pages are not stretched. |
| 2.3 | Filter strength slider changes the exported result; highlighter is yellow and wide. |
| 2.4 | Notifications toggle asks permission; share and review prompts appear (share after 5 return visits, review after 4 exports). |
| 2.5 | Print shows edits; wide scans print landscape; Save on Android 9 asks for storage. |
| 3.1 | Rotate a page 90 degrees, add a stamp in a corner, export: stamp in the same corner. |
| 3.2 | Stamp page 2, move it to page 1: stamp stays with the page. Page tile menu: duplicate, rotate, extract. |
| 3.3 | Crop, filter and revert show immediately without leaving the editor. |
| 3.4 | Crop a page, erase a word, export: the word is gone. |
| 3.5 | Copy a watermark to 5 pages: all 5 keep it. Dragging a signature feels smooth. |
| 4.2 | Android phone set to an EEA region (or with a test device ID): the consent form appears before any ad; Settings shows "Privacy settings". Outside the EEA: ads still load. iOS: tracking prompt, then ads. |
| 5.2 | Settings > Device Migration: make a backup with a password, delete the app data (or use a second phone), import it: documents, annotations, saved signature and snippets return. Also import a backup made by the OLD app version. A wrong password shows the import error. |
| 5.3 | Export a document as CSV and open it in a spreadsheet: one row per line. Export Arabic text as Word: right-to-left. |
| 5.4 | Type in the home search box: results appear after a short pause. Search for "a_b". |
| 4.4 | Android 13+ phone: gallery import (image and PDF) and Save to Downloads still work; no photo-access permission prompt appears. |
| 4.3 | Privacy manifest builds in Xcode/Codemagic without warnings (iOS). |

## Batch F and database v2 (done in code, compile check green, needs a phone check)
- Licences page lists Noto Sans, Noto Sans Arabic and Plus Jakarta Sans (SIL OFL). Check: Settings > Open source licences.
- Privacy wording: ticker "YOUR DOCUMENTS STAY ON YOUR DEVICE", onboarding title "Private by design" in all 26 languages (my translations, native review advised).
- Edit tray buttons have a 48 px touch area (compact tray too).
- Unused storagePath setting removed; stale phosphoricons entry removed from pubspec.lock.
- Database version 2: tags are searchable; old search index is rebuilt on upgrade. Check: add a tag, search for it. Undo rollback on a failed save NOT done on purpose: when the database is unavailable every save reports failure, so a rollback would undo every edit on screen.

## Batch G: CJK and Hindi text in generated PDFs (done in code, compile check green, needs a phone check)
- Chinese/Japanese/Korean: fonts live in `website/fonts/cjk/` (served at https://katharscan.helpfavourv1.workers.dev/fonts/cjk/, repo copy on GitHub raw as a spare) (SC 10.6 MB, JP 5.8 MB, KR 6.2 MB). The app downloads the one it needs the first time a PDF has that text, checks its SHA-256, keeps it in the app's private folder. Offline: PDF is made without it (boxes) and the download is not retried for 5 minutes. Needs the website deploy to include `fonts/cjk/`; open the URL above in a browser after deploying to confirm the file downloads.
- Hindi, other Indic scripts, Hebrew, Thai: those lines are drawn as pictures with the phone's own fonts (TXT, DOCX, CSV to PDF). Text is not selectable there. The hidden text layer of searchable PDFs is unchanged.
- Check: convert a TXT with Chinese, Korean and Japanese lines to PDF with data on (first time downloads, shows the text), then offline (cached, still works). Convert a TXT with Hindi, Hebrew and Thai lines: all readable. CSV with Hindi cells: table shows them.

## OCR for Chinese, Japanese, Korean, Hindi (done in code, compile check green incl. Kotlin, needs a phone check)
- Cause of "never works": the packs come from Google Play services and the app never asked for them; the scan flow only ever ran the Latin recognizer; a "not ready" result was remembered for the whole session so scans skipped those scripts.
- Now: Android asks Play services to download the pack (`ocr_models` channel), the scan flow tries Latin then Chinese/Japanese/Korean/Devanagari, "still downloading" is retried (only hard failures are remembered), Devanagari (Hindi, Marathi) added to Settings > OCR Languages.
- Check (phone online, Google Play services present): Settings > OCR Languages, tap the download icon on Chinese, Korean, Japanese and Hindi; wait a minute, tap refresh until the status clears. Then scan a Chinese page: text is found and searchable.
- Arabic, Russian, Ukrainian, Greek, Hebrew, Thai, Bengali: done with Tesseract (Android only; iOS shows Unsupported). Language files live in `website/tessdata/` and download on first use (website first, GitHub raw as spare), SHA-256 checked. Scans use only packs already installed. Compiles and packages in CI (debug APK job green); recognition quality still needs a phone test. After deploying the website, confirm https://katharscan.helpfavourv1.workers.dev/tessdata/tha.traineddata opens.

## Phase 5 status

Done in code: 5.2 backups, 5.3 CSV/DOCX text fixes, 5.4 debounce and wildcard escape, 5.5 dead code removal and README.
Left: nothing in code. 5.1 (undo/database hardening) and 3.6 wait for the phone test. Bundled fonts, tags in search, bigger tap targets and the unused-setting cleanup are done (see Batches F and G).

## Known gaps left on purpose

- Dark-mode background of the drawing canvas (needed white for exported ink).
- No new OCR-language setting (would need strings in 26 languages).
- If a save fails the change stays on screen with an error (no rollback).
- `ITSAppUsesNonExemptEncryption` is a legal declaration for the owner to make.
- Share and review prompts default ON for new installs only.
- Ads now start after the tracking prompt is answered, even if the answer is "Ask app not to track" (non-personalised ads). Before, a "no" blocked ads entirely.

## Waiting on the owner (Phase 4)

- Real AdMob ad unit IDs (4 of them) and App ID.
- Apple Team ID: replace `[YOUR_TEAM_ID]` in `app/ios/ExportOptions.plist` and `codemagic.yaml`.
- Codemagic: connect the App Store Connect API key (Issuer ID, Key ID, private key) in the `app_store_credentials` group, then run the iOS workflow by hand (I cannot trigger Codemagic from here).

## 5.3 Bundled PDF fonts (phone check)
- Noto Sans + Noto Sans Arabic (SIL OFL, from notofonts GitHub) bundled in `app/assets/fonts/`, used by TXT/CSV/DOCX-to-PDF, the searchable-PDF text layer and the empty-doc page.
- Check: convert a TXT with Cyrillic, Greek and Arabic lines to PDF; no empty boxes.
- Not covered: Chinese/Japanese/Korean (fonts are 8-16 MB each) and Hindi (the pdf package cannot shape Devanagari joins). The OFL licence texts (Noto Sans, Noto Sans Arabic, Noto CJK, Plus Jakarta Sans, Dancing Script, Caveat) are registered in `main.dart` and show on the Licences page (phone check owed).

## AdMob console: everything still to do (owner)
App IDs already in the build: Android `ca-app-pub-2731774500195310~5515913454` (AndroidManifest), iOS `ca-app-pub-2731774500195310~7132336744` (Info.plist). Check both exist in AdMob under Apps and match.
1. Create 4 real ad units: Android banner, Android interstitial, iOS banner, iOS interstitial. Send me the 4 IDs; I replace the Google test IDs in `banner_ad_widget.dart`, `conditional_banner.dart` (same banner unit) and `interstitial_ad_service.dart`. Until then the app only shows test ads.
2. Privacy & messaging, European regulations: create and PUBLISH the consent message (covers EEA, UK, Switzerland), tick both apps. Without it, no consent form appears for those users.
3. Privacy & messaging, US states regulations message (optional but advised) and the iOS "IDFA explainer" (optional, the app already shows Apple's prompt).
4. After each app is live in its store, link it in AdMob (Apps > App settings > App store details) so ads serve and app-ads.txt can be verified.
5. app-ads.txt: the file is in `website/app-ads.txt` (served at the site root after deploy; publisher ID from the app ID). Put the website address in the store listing as the developer website, then check it in AdMob (Apps > View app-ads.txt status).
6. Account: payment profile, tax info, address PIN, payee name. Payments do not start without them.
7. Blocking controls: choose blocked ad categories / sensitive categories to suit a document scanner (kids, gambling etc.).
8. Not child-directed: leave "tagForChildDirectedTreatment" unset in the app and answer "not designed for children" in the store forms.
9. Test devices: if you add your phone as a test device for the EEA form test, remove it before launch.
10. Store forms must match: Play Data safety (ads, advertising ID, AD_ID permission is in the manifest) and Apple privacy labels (ads, tracking). `pubspec.yaml` description no longer says "no ads"; make sure the store listing text does not either.

## R8 shrinking: decided NOT to use
Owner measured only about 2 MB saved, not worth the release-only crash risk. `minifyEnabled` and `shrinkResources` are false again. `proguard-rules.pro` (full keep rules for every plugin, verified to pass an R8 run in CI) and `res/raw/keep.xml` stay in the repo, unused, in case shrinking is wanted later. To enable later: set both flags true and add `proguardFiles getDefaultProguardFile('proguard-android.txt'), 'proguard-rules.pro'` to the release block, then run the full phone check (OCR all scripts, PDF import/export, notifications with icon, ads and consent, subscriptions, crop, backup).

## Launch crash "Something went wrong" (fixed in code, confirm on phone)
- Cause: the share/review prompt listener (mounted around the whole app in Phase 2) read `EngagementService.instance` before the service existed, so the first frame threw "Null check operator used on a null value". Fixed by creating the service in `main.dart` before `runApp`.
- Also fixed: two `async initState` methods and a translated-text read in `initState` on the home screen (debug-only assertions).
- New test `app_boot_test.dart` starts the real app (home and onboarding) and fails with the call trace if anything throws. Both pass.
- Phone check: install the next APK; the app must open to onboarding (fresh install) or home.

## Stress review of the 21 tray tools: resolved
The 22 findings from the code review were fixed in Batches A to E (see `docs/FIX_PLAN.md`) and are waiting for the phone check above. Review of `layer_control_panel.dart`, `signature_editor_bar.dart` and the search-index upgrade is done (2026-10-19):
- Signature: one placement per signer per page by design (keyed by signer and page), so the old "same signature twice" finding does not apply.
- Search-index upgrade (database v1 to v2): drops and rebuilds the index inside one transaction from the stored rows; covered by `db_upgrade_test.dart`. A rebuild error is logged and swallowed (search is then empty until documents are saved again, documents are never touched).
- CLOSED: watermarks, annotation pictures and signature copies each have their own id. The same watermark text, the same picture or the same signature can be placed several times on one page and each copy is moved, resized and removed on its own (unit-tested; older saved layers load with a derived id). Signature: tapping Sign / Place here again on a page that already has that signature adds a second copy 15% lower.

## Tray stress test (2026-10-18)
`app/test/tray_flow_stress_test.dart` (runs in CI) fires 150 quick mixed edits, undo/redo, page delete/reorder/extract, delete-while-saving, and exports a heavily edited document in every format. Defects it found and that are fixed: double tap opened a tool twice (700 ms tap gap in the tray); a delete during queued edits let the document come back; undo restored a whole old copy of the document (undid renames, tags and deleted pages); text export of a document with no text wrote an empty file. Not tested here (needs a phone): memory use of very large pages (the resize limit is 40 megapixels), real gesture feel of the sheets, ads and share/print hand-off.

## Emulator test results (GitHub Actions, `android-emulator-tests` job)
Run from the compile-check workflow (Run workflow; optional filter box: a regex like `S4|S6`, or `monkey`).
- Suite 1 (`app/integration_test/emulator_suite_test.dart`): font downloads, PDF text drawing for 12 scripts, OCR (Latin + 7 Tesseract languages), stamp/watermark/rotate on device, export formats, compression, page ops/search, every tray tool opens/closes. All pass. ML Kit Chinese/Japanese/Korean/Hindi packs cannot install on a CI emulator: those 4 OCR checks are SKIPPED (phone test), CJK PDF glyph shapes only checked by ink.
- Suite 2 (`emulator_stress_test.dart`): 26 languages x 2 text sizes x light/dark x 3 screens = 312 combinations (pass after fixes); 100-page export PDF 27 s / JPG 16 s; 12 MP and 24 MP edited pages export, 48 MP edited page refuses cleanly ("Could not render page"); 400 rapid edits + undo/redo + delete-while-saving (database equals memory); 360 rapid tray taps with 6 background/resume cycles (no errors); adb monkey 2,300 random events (no app crash/ANR).
- Found and fixed from these runs: Arabic PDF text reversed/unjoined; auto OCR missing Cyrillic when a pack is installed; tray label overflow (large text/tall scripts); settings accent-row overflow; page-row overflow; duplicate tray keys when two labels match.
- Closed after these runs: 48 MP edited pages now export (decoded at reduced size; 12/24/48 MP in 20/43/59 s on the emulator); PDF export builds and saves on a background isolate (longest screen freeze on a 20-page edited export 894 ms -> 117 ms in a debug build); watermark edit/copy/clear are single saves with a single undo step; failed saves retry 3 times then show a red "could not save" banner with Try again (new string `saveFailedBanner` in all 26 languages, translations need native review).
- iOS: Arabic, Russian, Ukrainian and Thai now read with Apple Vision (iOS simulator: 100%, 98%, 98%, 100%). Greek, Hebrew and Bengali are not supported by Apple Vision on iOS; the app shows them as unsupported there.
- iOS build blockers found by the new iOS simulator job and fixed: deployment target raised to 15.5 (google_mlkit_commons), and `google_mobile_ads` 9.1.0 does not compile for iOS; `pubspec.yaml` now pins the upstream commit with the fix. Switch back to a normal `google_mobile_ads: ^9.2.0` line once 9.2.0 is on pub.dev.
- Not fixable: Greek/Hebrew/Bengali OCR on iOS (Apple limitation); ML Kit CJK/Hindi packs and camera/Print/Email/ads/purchase cannot be tested on CI.

## Play Store emulator attempt for ML Kit (2026-10-23)
- Tried `google_apis_playstore` (new `emu_target` input on compile-check) with the pack download: Chinese, Japanese, Korean and Devanagari still SKIP (Play services delivered nothing, no error text). Chinese/Japanese/Korean/Hindi OCR therefore remains a phone check; it cannot be proven on CI.
- Found by the full emulator run: the 100-page PDF export ran out of memory after other tests had used the app (passed alone). Fixed: pages are staged on disk as JPEG (quality 95 at the original tier) and read one at a time instead of all held as PNG and unpacked to raw pixels. `ExportFailedException` now keeps the underlying cause for diagnostics.
- Stress tests now run one scenario per app process (S1, S3, S3b, S4, S5, S6). Run all together in one process, the app eventually hit a Java heap OutOfMemoryError (first seen in the ads SDK thread, even with a 512 MB heap). The cause of that build-up across ~15 minutes of back-to-back tests is NOT found; each scenario passes on its own. `android:largeHeap="true"` was added as a mitigation, not proven needed. Worth a look with a real-device memory profile if users report crashes after long sessions.
- Latest full run (all five jobs green): 100-page export PDF 151 s / JPG 18 s / DOCX 19 s (debug build); 12/24/48 MP 45/79/126 s; 400 rapid edits consistent; 360 tray taps + 6 background cycles clean; 312 language/size/theme screens clean.


## Editing UX overhaul, steps 1 to 5 (2026-10-24/25)
Verified in CI (dart-check = analyzer plus unit/widget tests on pixels; emulator suite):
1. **Share/Save/Export at the top; banner reserved.** Measured on the emulator: 58 dp banner space always reserved, scan-detail Share/Export under the tab bar, export-screen Share/Save at the top. Banner is hidden only while the keyboard is up.
2. **Editing controls merged into two rows** (step buttons in one row, Edit/Copy all/Remove/Clear all/Done in the second). `overlay_controls_layout_test.dart`: at most 96 dp tall, no overflow, English/German/Russian at 360 and 411 dp. (The Clear buttons were reworked afterwards: see "Clear scopes" below.)
3. **Fill = type on the page.** Tap the page, type in the bar above the keyboard (live on the page), Date/tick/cross/saved phrases, size, width, bold, align, font, colour, Done. Double tap placed text, or Edit, reopens it. Tray hidden only while typing. `fill_v2_test.dart`: model JSON (legacy vs new), exported pixels (text lands at its place, wraps inside its box), typing bar. The old inline modal for Fill is gone.
4. **Filters rebuilt, one engine** (`filter_service.dart`): Shadow removal divides out the estimated paper colour (flattens a 50 percent shadow, tested), Black and white is adaptive (only pure 0/255, paper white on the shadowed side, writing black), Grayscale uses luminance weights, Colour enhance stretches levels. Size-independent so preview equals export (tested on small vs large, and exported pixels equal the filter output exactly, for PNG/JPG; PDF decodes). Strength slider monotonic (tested). Export screen: a filter picked there replaces the page filter; "Original" keeps each page's own filter, and the preview now shows exactly that (before, it ignored page filters).
5. **Compress sheet.** Tray Compress opens a sheet first (PDF/JPG, Small/Medium/Original with real size and percent saving measured on the edited first page, scaled by page count), then the export screen opens preselected. Estimates match the real JPG export within 10 percent (tested). PDF "Original" estimate was 0 before; now real.
- Emulator screen-measurement run: the emulator dropped off adb after the watermark step in three runs (cause unknown, not reproduced by the stress suite), so editor heights were verified with widget tests instead. Phone check still needed: Fill typing with the real keyboard, filters on a real photo of a shadowed page, Compress sheet.
- New strings to review natively: `editLabel`, `fillTapHint`, `fillTypeHint` (all 26 locales). The compress sheet reuses existing strings.

## Clear scopes (2026-10-25)
Every layer kind now has the same three buttons: **Clear this** (the selected item), **Clear page** (every item of that kind on the page you are viewing), **Clear all pages** (every item of that kind on every page). "Remove" no longer exists as a word. Stamps are per subtype (Text, Note, Date, Checkbox, Seal, Fill). Each clear shows "Cleared N" with Undo; the message disappears if another edit is made, so Undo never undoes something else. Deleting a saved signature moved to a delete button in the signature picker (undoable); "Clear all pages" on signatures takes placements off but keeps saved signatures.
- Unit tests (CI): `tray_flow_stress_test.dart` group "clear scopes" (page, all, per kind, undo/redo, nothing-matched adds no undo step, exported pixels, signature clears, Undo fills only empty spots). Layout test: six buttons fit at 360 and 411 dp in English, German and Russian.
- Emulator feature test (`emulator_features_test.dart`, workflow input `emu_features`): clear scopes with Undo through the real buttons, Fill typing/placing/double-tap re-edit/export, saved signature delete and Undo, Compress sheet, all four filters on a 12 MP shadowed page (about 15 s per page in the debug build; release is faster). All passing on the emulator.
- Previous note about the screen-measuring run that lost the emulator still stands; those numbers come from widget tests.
- Native review: new strings `clearPage`, `clearAllPages`, `clearedCount` (26 locales).

## Import / convert hardening (verified on emulator, Oct 2026)
- ID card output: real-size A4 default (85.6 mm cards, 300 dpi), Full width as an option in the result sheet.
- Conversion workspace: per-job scratch folder, always deleted; startup sweeper; no intermediates left for any source/target pair (emulator `clean-*` checks).
- Streaming PDF render: one page at a time, native PNG encode, direct JPG, 3000 px longest-side cap. Peak memory 2.6 GB -> ~0.85 GB; 100-page PDF->JPG 75 s -> 20 s.
- PDF text: real text read via pdfrx (instant), OCR only for scanned pages; page-range dialog (>20 pages); progress with ETA; checkpoints and resume.
- PDF import: 100 pages in ~40 s (was ~4 min), searchable immediately for text PDFs, background OCR only for scans; cancel leaves nothing behind.
- Dependency changes: added `pdfrx ^2.6.5`; `archive` 3.6 -> ^4.5.0 (DOCX export + device backup rely on it: phone-check a backup/restore round trip).
- Open: new strings need native review (pagesToReadTitle, pagesToReadHint, pageFromLabel, pageToLabel, readingPageProgress, readingPageEta, idLayoutRealSize, idLayoutFullWidth). Reading runs while the app is open (no background service); document appears after the render pass, not after page 1.

## Custom seal upgrade (verified in CI, Oct 2026)
- Fixed: size slider was dead above ~36; long text overflowed; Arabic/Hindi arc text broke; export was a 480 px picture enlarged; no preview; no saved seals; no tests.
- Now: auto-fitted lettering, working text-size (50-100 %), shapes oval/round/box, clean/classic font, separate text colour, worn-stamp look (deterministic), live preview, saved seals (12, long-press deletes), 256 px circular logos with optional transparent white, export drawn at output resolution (480-2048 px). Arabic/Hebrew set straight; Indic letters grouped by cluster (approximate shaping).
- Tests: test/seal_test.dart (25). Old seals keep their look (new fields default).
- Open: logo is still stored per seal layer (Copy all repeats it; now ~4x smaller); new strings need native review (sealShapeRound, sealFontSans, sealFontSerif, sealInkLook, sealSaveToLibrary, sealSavedHeading, sealTextColorLabel, sealTextColorSame, sealTextSizePercent, sealRemoveWhite, sealSavedMessage); not yet looked at on a real phone.

## Signature / Annotate / Watermark upgrade (Oct 2026)
- Signature pad: smoothed, speed-based (pen-like) width, 4 ink colours, 3 widths, undo, 240 px pad, cut to the ink on export (it was the whole pad, so it printed small), Type tab with two bundled script fonts (Dancing Script, Caveat; Latin letters only, others fall back to the normal font; about 0.5 MB), up to 6 saved signatures (an older single saved one joins once). Lines start where the finger lands (they started ~18 px late before; same fix in Annotate).
- Annotate: draws over the real page (crop and resize respected; rotation applies afterwards as before); the result is cut to the ink and placed by computed pctX/pctY/scale so it lands exactly where drawn; marks are items (select/move/recolour/resize/delete, eraser, undo/redo across all of it); highlighter is one even band at 40 % (no beads); shapes unchanged. Stored form is still a PNG layer (not vector), so very large enlargement still softens it.
- Watermark: Single / Diagonal / Tiled layouts, text or logo image (stored as PNG <= 1024 px in watermark_logos), page choice when adding (this page / all / typed range). Tiled draws with the same code in preview and export; the tiled preview ignores touches (chosen from the tool bar). A missing logo stops the export (never ships an unmarked page).
- Housekeeping: drawings and logos no document uses are removed at start-up once older than a day (Undo needs them for a while).
- Tests: test/signature_pad_test.dart, annotate_test.dart, watermark_test.dart, overlay_files_test.dart.
- Open: 23 new strings need native review; not yet looked at on a real phone (typing/drawing feel, tiled preview speed on big pages); watermark text single-line preview vs export size still approximate; typed signatures are Latin-only; signature colour is fixed per saved picture.

## Crop / Rotate / Filter / Resize upgrade (Oct 2026)

Done and checked by CI unit/widget tests (dart-check green); emulator run pending at time of writing:
- Smooth resizing everywhere (area average when shrinking, cubic when enlarging, soft-edged rotation) — `smooth_resize.dart`.
- Crop: four corners with perspective straightening, auto-detect, magnifier, A4/Letter/ID/Square shapes, "Crop" wording, header-only size read — `perspective.dart`, `perspective_crop_sheet.dart`. Layers placed before a skewed crop are only approximately kept in place; layers added after are exact.
- Rotate: ±45° straighten slider with grid (page keeps its size, edges trimmed); "all pages" is one undo step. Flip was NOT built: flipped pages would not match signatures/marks already placed.
- Filter: Magic colour, brightness/contrast, preview built from the cropped/tilted page, last slider value always shown, apply to all pages (one undo). `FilterType` gets new values at the END only.
- Resize: A4/A5/Letter + 150/300 dpi presets, size estimate from a real JPEG encode of a sample, enlarge warning.
- Bug found and fixed on the way: pages edited only by tilt or brightness/contrast were skipped on export.

Still owed: native review of the new strings (cropAuto, cropAspectFree/Id/Square, cropNoPageFound, straightenLabel, filterMagicColor, filterBrightnessLabel, filterContrastLabel, resizeUpscaleWarning); phone checks (dragging crop corners with a real finger, straighten feel, Magic colour on a real photo); the editor Crop overlaps the scanner's own edge detection at capture — decide whether to keep both.

## Eraser / Pages upgrade (Oct 2026)

Checked by CI unit/widget tests (dart-check green); emulator run pending at time of writing:
- Eraser: zoom/move mode (pinch), strokes start at the touch-down point, "auto colour" paints with the median colour of the page around the mark (`eraser_fill.dart`), brush down to 4 px, toolbar split so it fits a phone.
- Pages: thumbnails show the page as edited (crop, tilt, filter), multi-select delete with confirmation (one page always stays; deletions apply on Save, Cancel discards).
- Not built: content-aware (texture) fill — auto colour only suits plain paper; the eraser still shows the whole uncropped photo; deletions cannot be undone after Save.
- New strings needing native review: eraserAutoColorTooltip, eraserZoomTooltip, pagesSelectTooltip, pagesDeleteCount, pagesDeleteConfirm.
- Phone check owed: pinch-zoom + erase feel, auto colour on a coloured page, thumbnails of edited pages on a long document (speed).

## Placed items / Text-Note-Date-Fill upgrade (Oct 2026)

Checked by CI unit/widget tests (dart-check green); emulator run pending at time of writing:
- Every placed item (signature, mark, watermark, text, note, date, checkbox, seal, Fill) uses one gesture (`PlacedItemGesture`): drag starts at touch-down, pinch resizes, two-finger twist rotates, rotation snaps to 0/90/180 within 3°. Flowing Fill text (set box width) drags/rotates but does not pinch-resize.
- New text/note/date/checkbox items land at the middle of the visible (zoomed) part of the page; with no zoom, page centre. Not applied on quarter-turned pages (page centre there). Fill still places at the tap.
- Handwriting fonts (DancingScript, Caveat) offered in Text/Note/Fill.
- Written-out dates (long/medium) in the app language, via intl. Fill gets a custom colour picker.
- Strings: reuses existing ones, no new l10n keys.
- Phone checks owed: pinch/twist feel on a real page, snap feel, placement while zoomed, written date in a non-English language, handwriting font in exported PDF.

## OCR / Compress upgrade (Oct 2026)

Quick checks green; emulator pending at time of writing:
- OCR runs once at scan time on the original photo (not re-run after crop/edit). New: pages that read almost empty (<40 visible chars) get a second try on a cleaned copy (shadow flatten + levels, same geometry) and the clearly better result is kept. Region OCR now reads from the page as currently edited (crop/tilt/resize, no filter/marks) and uses the corner-handle picker with magnifier (and perspective straightening of the chosen box).
- Not done: re-running OCR for the whole page after a crop; stored OCR word boxes (searchable PDF) still refer to the original photo's geometry, so after a crop they may not line up.
- Compress: max-size choice (No limit / 1 / 2 / 5 MB) — PDF: whole file (budget split equally per page, lower JPEG quality first, then smaller pictures down to 40%); JPG: each picture. Black-and-white switch. Size estimates now sample first/middle/last page.
- New strings (native review): compressTargetLabel, compressNoLimit.
- Phone checks owed: OCR on a shadowed photo, region box with the magnifier, a real PDF squeezed to 1 MB, B&W text page legibility.

## Print / Email upgrade (Oct 2026)
- Email now sends ONE PDF of the whole document (with edits), with an optional size limit (No limit / 1 / 2 / 5 MB) using the Compress target search. If the limit cannot be met, the smallest version is sent and a note says so. The body is an editable message (empty by default) instead of raw OCR text.
- Print: page choice accepts "1, 3, 5-7" (same parser as watermark pages); paper A4 / A5 / Letter / Legal; margin None / Narrow / Normal; Fit page / Fill sheet (fill trims edges); 1, 2 or 4 pages per sheet (2 = sideways sheet, 4 = 2x2). Old From/To fields and the Letter switch were replaced.
- Tested in CI: layout engine (page counts, paper sizes in the PDF, every margin/fit/per-sheet combination) and both option dialogs. NOT testable in CI: the system print screen and share sheet; phone check owed (print preview of A5/Legal, 2 and 4 per sheet; email attaches one PDF; size limit result).
- Known limits: the old email body (OCR text) is gone; mailto fallback carries no attachment (unchanged). New strings (printPaperLabel, printMargin*, printFit*, printPerSheetLabel, emailMessageLabel/Hint, emailLimitMissed) need native review.

## Detail / Full-screen / Export screens upgrade (Oct 2026)
- Page carries: the three screens open on the page last viewed (in memory, `ScanProvider.viewedPage`) and show it again on return (`openRoute` + `returnedFromRoute` in the tools mixin).
- Signatures: each screen re-reads the saved signature state when it comes back from another screen, so it no longer shows an old copy or writes it back over newer work.
- Export preview now shows the edited page (crop, tilt, resize, eraser, filter, brightness/contrast, rotation) with the same renderer as the other screens; compare slider uses the same page without the filter. Reloads after returning from the editor.
- Swipe between pages on detail and full screen (off while an editor is open or a fill text is being typed; a zoomed-in page keeps drags for panning). Tab swiping stays off. Arrow buttons remain.
- Share = one tap, whole document as a PDF straight to the share sheet; Export = the options screen. Undo/redo added on the detail screen (history starts fresh on opening a document, as in full screen).
- Full-screen header: page counter moved to its own row; Share/Export icons have tooltips; tray tools close an open editor first (as on detail). Detail: rename hint icon, dark-mode folder sheet.
- Tested: widget tests for swipe on/off/zoomed; emulator flow test (integration_test/screens_flow_test.dart, run with emu_screens) drives real screens.
- Not tested in CI: Android share sheet from the new Share button; phone check owed. Not done: export paper sizes A5/Legal (Print has them, Export still A4/Letter), thumbnail strip, OCR text editing.

## Language variants (Oct 2026)
- App now has 29 languages. Both forms exist for: Chinese (Simplified `zh`, Traditional `zh_Hant`), Portuguese (Brazil `pt`, Portugal `pt_PT`), Norwegian (Bokmål `no`, Nynorsk `nn`). Picker shows native names (简体中文, 繁體中文, Português (Brasil), Português (Portugal), Norsk bokmål, Norsk nynorsk).
- Phone language picks the variant on first run: zh-Hant / TW / HK / MO -> Traditional; pt-PT and Portuguese-speaking countries other than Brazil -> European; Android `nb` -> Bokmål (was falling to English before); `nn` -> Nynorsk.
- European Portuguese holds only the strings that differ (156); the rest comes from Brazilian Portuguese. Traditional Chinese was machine-converted (Taiwan wording) then hand-corrected; Nynorsk written from the Bokmål text.
- Fixed on the way: Brazilian file had European words mixed in and an English leftover; Bengali "what's new" said 2 languages.
- Tested in CI: file completeness, placeholders, script/word checks per variant, locale mapping, date fallbacks.
- OWED: native review of zh_Hant, pt_PT, nn (and all earlier new strings). Users who already saved pt/zh/no keep that choice. Hong Kong Traditional wording differs from Taiwan wording; not separate. iOS Info.plist lists no localizations, so iOS may not offer the variants to the system.
- Still missing from the 41-language list: Urdu, Persian, Tamil, Telugu, Marathi, Gujarati, Swahili, Romanian, Greek, Czech, Hungarian, Slovak, Bulgarian, Catalan, Filipino.

## System language / first install (Oct 2026)
- Bug found and fixed: a fresh install always started in English. The phone-language default only applied to old saved settings that lacked a language; with nothing saved the app used the fixed default `en`. Now `LocalStorageService.firstRunSettings()` picks the phone's language (via `AppLocales.fromDevice`) and the settings provider starts from it.
- Emulator test `integration_test/locale_system_test.dart` (workflow input `emu_locale`): sets the emulator language (zh-TW, zh-CN, zh-HK, pt-PT, pt-BR, nb-NO, nn-NO, fr-FR, ar-EG, ja-JP, sw-KE), then checks fresh-install language, manual override, and that the stored choice is read back. A real process restart is not simulated; storage read-back stands in for it.
- Back-translation screen: `.github/workflows/back-translation.yml` (manual) runs NLLB-200 on CPU, translates every string back to English and scores it against the original. Low score = look at it; not a verdict. Covers all 28 non-English files incl. the three variants (NLLB has zho_Hant and nno_Latn). Still needs native speakers for naturalness.
- Not decided: `ITSAppUsesNonExemptEncryption` (owner decision; backups are password-encrypted).
- Result of the first back-translation run (reports in `docs/back_translation/`): 14,313 string pairs, 494 scored low, and all that I read were correct translations (single-word labels such as Eraser, Violet, Tiled, Diagonal score low in any engine; NLLB invents sentences for one- and two-word inputs, worst for zh_Hant and nn). No confirmed wrong string. The screen finds little in short UI labels; native speakers remain the only real check of wording.
- Emulator system-language run: every locale tried passed (fresh install in phone language, manual override, stored choice read back) except zh-TW, which returned no result row (zh-HK -> Traditional passed; zh-TW mapping is unit-tested only).

## Full translation review (Nov 2026)
Every string in all 27 non-English languages was read against English and fixed where definitely wrong (about 1,000 edits).
Main fixes: "capture"/"region" wording, leftover English in tickerLanguages, removeAdsTitle "Forever", Norwegian/Nynorsk extract and scan terms, Arabic plurals (=2/few/many), Russian/Ukrainian `one` plural forms, German Sie register, Taiwan wording for zh_Hant, 15 pt_PT overrides.
Not applied (style choices, need a native speaker): Hindi पाठ/टेक्स्ट, Japanese Export/Import terms, Ukrainian favourites/ID-card consistency, Italian "Ancora nessun…" order, Spanish Agregar/Añadir, pagesDeleteConfirm plural edge cases, paywallFallbackPrice wording, Russian paywallLegalText, minor Hebrew/Polish phrasing.
Caveat: the review was done by Claude, so it shares Claude's blind spots. Native review is still needed.
zh-TW is not proven on the emulator (unit-tested only).

- Back-translation Step B (done, 28 files, commit 38ee7c8): blind back-translations in `docs/back_translation/blind/` were compared to the English by me directly (no subagents), reading every row whose back-translation differed from the English after normalisation. Identical rows were not listed. 150 DEFINITE fixes applied by script (placeholders checked); UNSURE items are in each `{L}_issues.txt` for native speakers. Limit: one reader, so shared blind spots; pt_PT only covers its 171 override keys.

## Open items as of 2026-11-09 (owner to come back to these)
Owner decisions / supplies:
- `ITSAppUsesNonExemptEncryption` value (backups use their own AES, so not automatically "false"; check Apple export-compliance).
- Real AdMob unit IDs (4) and console setup (consent message, app-ads.txt, payment/tax, blocked categories).
- Apple Team ID and the Codemagic App Store Connect key.
- Store forms: Play Data safety + Ads declaration, Apple App Privacy; listing text must not say "no ads".
Verification still owed:
- zh-TW (Taiwan) on the emulator: only unit-tested; Hong Kong -> Traditional passed.
- Owner will verify on a phone: back-translation wording, EEA consent, review/share prompts, banner and interstitial ads.
- Native-speaker review of translations, including the new `clearedKindCount` strings.
Storage hygiene gaps found when audited (not yet built):
- No Settings row showing temporary-file size with a Clear button.
- Deleted/replaced page files from the Pages manager are not swept (only overlay images and conversion scratch are).
- Export temp files rely on delete-after-share/save plus the OS clearing the cache folder.

## Ads, consent, review, language, toolchain (Nov 2026)
- Interstitial pacing: one ad at most every 7 minutes (measured from the last ad shown, also across sessions). No daily/hourly/session cap. Triggers: every finished scan, every 2nd export, every 2nd convert, every 2nd signature. The return-to-app idle ad was deleted (it never worked). Startup race fixed (`start()` awaits initialize before reset).
- Consent: Google decides (`canRequestAds`). Pure `consentOutcome` with tests; re-checked on return to the app; privacy-options form re-reads the answer; withdrawing consent switches ads off; banner space collapses when ads are blocked/unknown. Not verifiable without an EEA device: the real Google form and a real decline.
- Review prompt: Google in-app review after the 10th successful action over at least 3 distinct days, never at the same moment as an interstitial (shared gate), paid users included. Settings has a "Rate" row that opens the store listing. OWNER: the iOS App Store ID in constants is the placeholder `id000000000`, so the Rate row cannot work on iOS until the real ID is supplied.
- Language: "System default" option (default for new installs), saved as automatic or manual; automatic follows later phone changes (didChangeLocales). Emulator (11 phone locales) proved: first install follows the phone, manual choice overrides and is read back from storage. NOT proven: a real force-stop+relaunch (flutter test reinstalls and wipes data); the storage round-trip is covered by unit tests. zh-TW still not returned by the emulator (zh-HK Traditional passes).
- Privacy page: consent section added, "forever" removed. Support page: "removed for good".
- Storage hygiene: four gaps closed (test fixed, folders dated by newest file).
- Toolchain: Flutter stable now needs Gradle 9.3.1, AGP 9.1.1, Kotlin 2.4.10; project files bumped. `build_and_deploy.yml` was NOT touched; its APK build uses stable too, so watch its first run.
- New strings needing native review: clearedKindCount, rateAppLabel, languageSystemDefault (plus earlier ones).
- Back-translation full read (Phase 5): progress per language is logged below as each is finished.
- de: all 560 rows read directly (incl. unflagged). 1 fix: signatureTabType 'Tippen' (means tap) -> 'Eingeben'.
- fr: all 560 rows read. 3 fixes: cameraSource (Caméra→Appareil photo), commonSkip (Ignorer→Passer), drawNewSignature (now says draw).
- es: all 560 rows read. 0 definite errors. Style note for native review: Añadir/Agregar are mixed.
- it: all 560 rows read. 1 fix: watermarkDefaultText RISERVATO→CONFIDENZIALE.
- pt: all 560 rows read. 0 definite errors (earlier 'o digitalização' gender slip was already fixed in the earlier review).
- pt_PT: all 169 override rows read vs en and pt. 2 added overrides (storageAppUsedLabel, storageTempFilesLabel had Brazilian wording). Non-overridden rows inherit pt.
- NOTE: 8 keys newer than the blind snapshot (clearedKindCount, storage*, lowStorageMessage, rateAppLabel, languageSystemDefault) are read for every language in one pass at the end.
- Phase 5 nl: all 560 rows read; 1 fix (pagesToReadHint elliptical sentence completed). Native review: redoTooltip/ticker 'Opnieuw' for Redo.
- Phase 5 ar: all 560 rows read; 5 fixes (annotateTitle, hueLabel, count-agreement in pagesDeleteConfirm/pagesToReadHint/watermarkPagesInvalid). Native review: mixed OCR/التعرف الضوئي wording, proBadge 'برو'.
- Phase 5 bn: all 560 rows read; 9 fixes (extract wording 'নিষ্কাশন'→'বের করা', docxWarning grammar, paywallLegal non-consumable phrasing, exportNoTextError term, seal spelling). Native review: 'সাফ করুন' for Clear, 'গাঢ়' dark.
- Phase 5 da: all 560 rows read; 2 fixes (saveFailedPrefix, ocrStatusDownloading).
- Phase 5 fi: all 560 rows read; 3 fixes (annotateTitle, docxWarning grammar, placementsCount noun). Native review: 'Rasti/Rastattu' tick wording, 'Kyll' saturation abbreviation.
- Phase 5 he: all 560 rows read; ~30 fixes (mixed masculine-singular imperatives made plural/nominal for consistency, ticker/privacy wording). Native review: register consistency, Devanagari transliteration.
- Phase 5 hi: all 560 rows read; 7 fixes (docxWarning, Draw tab label, पेज→पृष्ठ consistency). Native review: loanword vs Sanskritized register mix.
- Phase 5 id: all 560 rows read; 5 fixes (ads 'Hapus'→'Hilangkan' consistency, removeFromFolder). Native review: Bersihkan for Clear.
- Phase 5 ja: all 560 rows read; 2 fixes (PNG lossless wording, watermark layout 'Single'). Native review: 書類/ドキュメント/文書 and 書き出す/エクスポート term mix.
- Phase 5 ko: all 560 rows read; 5 fixes (From/To page labels were bare postpositions, annotate title, docxWarning, onboarding sign subtitle verb).
- Phase 5 ms: all 560 rows read; 2 fixes (progressEncodingPage daripada, onboardingOcrSubtitle). Native review: sealInkLook, sealRemoveWhite, satLabel.
- Phase 5 no: all 560 rows read; 5 fixes (Marg→Marger, page-range label, valLabel, ticker). Native review: sealFontSans, satLabel.
- Phase 5 nn: all 560 rows read; 5 fixes (progressReading, ticked, ticker, tiled, signer). Native review: sealInkLook, satLabel Metn.
- Phase 5 pl: all 560 rows read; 6 fixes (Niestandardowy→Własny across custom/seal/colour/ticker, zoom tooltip). Native review: onboarding capitalised Twoje, satLabel Nasyc.
- Phase 5 ru: all 560 rows read; 3 fixes (exporting status, docx warning quoting, sealFontSans). Native review: satLabel Нас, valLabel Ярк, filterMagicColor.
- Phase 5 sv: all 560 rows read; 3 fixes (ticker, highlighter name, Latin script label). Native review: satLabel Mättn., valLabel Ljus.
- Phase 5 th: all 560 rows read; 2 fixes (eyedropper tooltip, docx warning). Native review: sealInkLook, accent wording.
- Phase 5 tr: all 560 rows read; 3 fixes (non-destructive wording x2, ticker). Native review: textUnderline 'A', accentIndigo Çivit.
- Phase 5 uk: all 560 rows read; 3 fixes (exporting status, remove-from-folder wording, docx warning quoting). Native review: satLabel/valLabel abbreviations.
- Phase 5 vi: all 560 rows read; 7 fixes (seal labels, clear page scope, tiled, email message, ticker). Native review: opacity 'Độ mờ', sealFontSerif.
- Phase 5 zh: all 560 rows read; 3 fixes (revert title, reverted toast, ALL CAPS). Native review: 你/您 mix (emptyStateDefaultMessage uses 你).
- Phase 5 zh_Hant: all 560 rows read; 5 fixes (revert title/toast, ALL CAPS, tap-to-type ticker, Email label). Native review: Taiwan vs Hong Kong wording.
- Phase 5 newer keys (clearedKindCount, storage*, lowStorageMessage, rateAppLabel, languageSystemDefault): read in all languages; no definite errors.


## Interstitial ads: one tally, pending ad (2026-11-21)
- One tally of counted actions for the whole app. At 9, an ad becomes pending and the tally stops.
- Pending ad shows on the first counted action once 9 minutes have passed since the last ad. Tally resets only when an ad shows. Failed attempt retries after 60 s. Tally, pending flag and times are saved across restarts.
- Counted (owner-marked list): scan/import/crop-save (4 sites), ID card as document, ID card share PDF and save, export Share and Save (fires after the share sheet closes / the save finishes), convert (save as document, save to Downloads, share), signature placed (fires when the editor closes), detail/full-screen/home Share, Pages manager Save, Region OCR copy/save, crop, filter, rotate, resize, eraser, annotate, watermark (add), text/note/date/checkbox/seal/Fill placed, rename, move to folder, tags, delete, create/rename/delete folder, remove from folder, reorder, seal saved to library, saved signature deleted, user-facing settings changes.
- NOT counted (not marked): Print, Email, backup export, backup import, purchase restore, extract page, clear page / clear all pages / revert, favourite toggle, internal settings saves.
- Never on app open or return. Never for ad-free users.
- Phone checks: ad timing across 9 actions and the 9-minute gap; Share ad appears after the share sheet closes.

### Update 2026-11-22
- Rule changed to 7 counted actions and a 7-minute gap (was 9 and 9). Failed-attempt retry stays 60 s.
- Now also counted: Clear page, Clear all pages (annotate, watermark, text/note/date/checkbox/seal/Fill stamps, signatures) and Revert. "Clear this" is still not counted.
- Also counted now: Clear this (all kinds) and deleting a saved Fill phrase. Annotation/watermark/stamp Clear this/page/all pages are counted in clearWithUndo (the earlier count in the mixin clear functions never ran: those callbacks do not reach the buttons).

## Ads: current rules (2026-11-30, supersedes the 9/7-action notes above)
Interstitials
- Tally is 1: any counted touch makes an ad pending. Gap between ads is 5 minutes. A fresh install also waits 5 minutes from its first launch (saved as `ad_pacing.first_launch`); once an ad has shown, the gap counts from that ad. Failed attempt retries after 60 s. No daily cap.
- Everything counts except: onboarding, paywall (open/purchase/restore), camera/gallery/file pickers opening, language picker, licences, backup screen taps (explicit completions still count), debug logs, reward interactions, consent, notifications, loading, auto-save. Gestures count once at the end; typing counts once on commit or blur. Implemented by `AdTouchCounter` (global pointer-up), `AdTypingCounter`, and screen-open counts; `AdExempt` marks reward UI.
- An ad fires about 1 s after the last touch, never mid-gesture, never with the keyboard open, over a progress dialog or over a reward offer, and only in the foreground. Never for ad-free users or during a reward.
Rewarded
- 2 finished videos start 1 hour ad-free, counting down (banners and interstitials off). A first video is kept 30 minutes, then forgotten. Nothing more can be earned while the hour runs, so there is no daily cap and no expiry rule beyond the countdown. After video 1 the offer sheet reopens showing "1 of 2".
- Home card and chip: only if ads allowed and not removed, a rewarded ad loaded, an interstitial has been shown, and no hour is running. Chip shows 4 s after every interstitial closes, for 12 s. Card X hides card and chip for 2 more interstitials. Chip close hides the chip until 2 more interstitials. Chip Watch button is bold.
- Open: phone check that tapping Watch/chip does not itself trigger an ad (relies on the reward buttons marking the touch exempt before the global counter sees it); two real videos in a row; native review of the reward wording (27 languages); real ad unit IDs (still Google test IDs).
- Economics (benchmarks from Playwire/Playio, games not utility apps): break-even is roughly 15-25 active minutes inside the free hour; real numbers needed after launch (videos started vs hours granted, interstitials per active user, effect on ad-removal purchases).

## Ads and signer picker follow-up (2026-12-01)
- Reward/ad saved state now has a version number (`reward.schema`, 2). Old hiding windows longer than 2 interstitials are capped at startup. Add a step to `RewardService.migrate` whenever a saved value changes meaning.
- Debug Logs (tag `ads`): action counted, ad fired/skipped with reason, interstitial closed, chip shown or the exact condition that blocked it, rewarded load success/failure.
- Rewarded video load retries after 60 s, 2 min ... (5 tries) and on app resume.
- Signer picker: thumbnail per signature, copies grouped as one entry with a placement count, choosing a signer selects its placement on the current page, delete removes the signer and all its copies (one Undo).
- Not verified on a phone. Needs a check at 360/411 dp width with 3+ signers.

## Ads: rules as of 2026-12-02 (supersedes the 2026-11-30 section above)
- Interstitial: 1 counted action, 3-minute gap, fresh install waits 3 minutes, retry after a failed attempt 30 s, no daily cap.
- Rewarded: 2 finished videos = half an hour ad-free, counting down; first video remembered 15 minutes; nothing more earned while it runs.
- Card X hides the card only, until 1 more interstitial. The chip shows after every interstitial (4 s after close, 12 s) and nothing hides it, not the card X and not its own close button.
- Rewarded video load: retry every 30 s, up to 10 tries, and on app resume.
- Saved state schema 3: caps card window to 1, clears the chip window, cuts a running 1-hour reward to half an hour, drops a first video older than 15 minutes.
- "1 hour" wording replaced with half an hour in all 28 locale files (rewardCardTitle, rewardWatchButton, rewardSheetBody, rewardPrompt). Needs native-speaker review.


## Ad-free extension (2026-12-03)
- While a reward runs, each finished video adds 15 minutes (never shown in text). Up to 4 per rolling hour; total ad-free time ahead capped at 24 hours (the last video adds only what fits).
- Chip every 7 minutes while ad-free (foreground, nothing blocking, video loaded): "Ad-free until <time> / Extend and stay ad-free longer [Watch]". Closing it hides nothing; it returns at the next 7-minute mark.
- After a video: sheet shows the new time, button "Watch more"; at 4 in the hour: "That's all for this hour. More videos are available at <time>"; at the cap: "You're ad-free until tomorrow <time>. That's the most you can add".
- Home card and Settings tile use the same two lines while ad-free.
- 5 new strings x 27 languages need native review: rewardAdFreeUntil, rewardExtendPrompt, rewardWatchMore, rewardHourDone, rewardAtMax. pt_PT inherits from pt.
- Not verified on a phone. Test IDs only.
