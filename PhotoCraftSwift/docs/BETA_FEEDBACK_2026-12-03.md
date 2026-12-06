# December 3, 2026 beta feedback

Baseline is published build 1015, commit `fa199c6defd6411dea59bdc2b179d58c4fe27de9`. The comparison uses owned synthetic documents. In the focused UI tests, Photato creates native AppKit windows around its real editor controls.

## 1. Identify the build

**Issue.** Finder displayed 0.3.0 and an old bundle date, which made successive previews hard to tell apart.

**Cause.** Several source checkpoints shared a marketing version. About Photato omitted the bundle build number.

**Solution.** About Photato displays and lets users copy both the version and the exact build number from the current bundle. The build number determines update ordering, including when consecutive builds share the same marketing version.

**Proof.** `testVersionAndUpdatesUseBuildNumberAndValidateTheFeed` checks the visible identity string, a higher build with the same version, an equal build with a higher marketing version, and malformed version and feed data. The live GitHub feed returned version 0.3.0 and build 1015.

## 2. Check for updates and refresh the website diary

**Issue.** Finding a newer build required manually checking the diary. The live website was on step 565.

**Cause.** The preview had no build comparison. The website generator only recognized three-digit step IDs and defaulted to an old source snapshot.

**Solution.** About Photato provides Check for Updates. Settings → General allows automatic checks at launch. The preview checks the published build over HTTPS and presents a link to the Universal ZIP when a higher build exists. The Mac App Store configuration routes manual checks to the store. The updated website generator accepts four-digit and later checkpoints and reads the relocated checkout by default.

**Proof.** The update parser tests cover equal, newer and malformed manifests. A range read of the live website returned provenance for step 565 and 565 entries. The live diary now contains 1,015 entries, the step 1015 anchor, and bundled styles and scripts. All 20 local and HTTPS files match byte for byte, including the index, both diary formats, asset files and license copies. All three navigation links labeled Photato in the live diary resolve to the product page. Its Universal ZIP points to the exact build 1015 commit. [Live diary](https://forensicintelligence.ca/photato/diary.html#latest) [Mac App Store update rules](https://developer.apple.com/app-store/review/guidelines/)

**December 4 website update.** The standalone diary now has a visible Back to Photato link. The three Photato navigation links and the credits link use the live product URL. The same link works in the offline file when a connection is available. The four-digit entry links now open the selected record automatically. Tested steps 1, 1014 and 1015 in the browser and found no missing in-page anchors. The 22 deployed source and site files match on both hostnames, the three capture hashes match their provenance records, and the linked Universal ZIP matches the published build 1015 SHA-256. [Photato](https://forensicintelligence.ca/photato/) [Step 1015](https://forensicintelligence.ca/photato/diary.html#dev-step-1015)

## 3. Keep floating artwork visible and retain the last displayed frame

**Issue.** Choosing a tool, expanding layer effects, or reordering layers could hide the floating document behind the workspace. Clicking the visibility eye could flicker.

**Cause.** The application frame could claim AppKit’s main-window role, and its order could change after the original mouse-down callback. Visibility edits also entered the ordinary compositor path every time.

**Solution.** The image remains the main document window while shared controls receive keyboard focus as needed. The frame checks window order after both sides of a click and once after AppKit finishes dispatching the event. For eligible raster toggles the renderer recomposites the affected rectangle, and small documents can reuse an exact cached frame when the user returns to the previous visibility state.

**Proof.** The native window suite raises the shared controls, selects and aligns two layers, then verifies the floating canvas is still above the controls and remains the active document. A separate native test confirms that the shared frame cannot become the main window while the floating image is active. The visibility tests compare the hidden and visible results, verify a reused frame is exact and test that an isolated raster’s changed rectangle renders to the same bytes as a full composition.

**Visibility follow-up.** A whole-canvas change now takes the full redraw path. When an off-canvas layer changes which compositor is used, the editor refreshes the affected canvas instead of reusing stale samples. Partial changes still reuse pixels outside their footprint when the compositing rules agree. The 36 fixed cases and 768 generated cases at RGB8, RGB16 and RGB32 matched full renders on Apple Silicon and under Rosetta. The native edit, authenticated `layer.visibility` edit, and Undo also matched the full composite.

## 4. Use F for fullscreen

**Issue.** Pressing F had no screen-mode action.

**Cause.** The menu inventory listed the screen modes with no native handlers.

**Solution.** F and Shift-F cycle screen modes. Escape restores the standard window, view scale, and pan. The three View menu commands use the same state. The shortcut yields to text fields and active modal editing.

**Proof.** The window test sends F, Shift-F and Escape to the real AppKit window, checks the two fullscreen presentations and screen bounds, and verifies restoration of the original frame and zoom. [Adobe screen mode behavior](https://helpx.adobe.com/photoshop/desktop/get-started/learn-the-basics/navigate-and-pan-images.html)

## 5. Improve drag and visibility responsiveness

**Issue.** Dragging a copied layer and changing its visibility felt hesitant.

**Cause.** Moving an eligible raster still submitted a composite and display conversion for each completed preview. Complex arrangements use the actual composition pipeline and therefore cost more.

**Solution.** A plain top raster is drawn over a prepared backdrop while the pointer moves. The canvas updates its position without another composite. More complex whole-layer moves use a smaller working preview when the regional renderer is unavailable. Release still applies the existing edit and Undo transaction. Visibility reuses the preceding exact composition when possible.

**Proof.** The drag test draws different offsets into a bitmap and verifies the final layer offsets through the native command. The optimized ARM run measured a median of 1.16 ms and a 95th percentile of 1.24 ms across 240 draws of a 960 × 640 prepared frame. The measurement starts after snapshot preparation and ends before display presentation. Sustained 60 fps on a physical display remains unverified.

A separate optimized visibility test used nine repeats of the same 960 × 640 document. A plain layer took a median of 13.76 ms for a full render and 3.07 ms for the localized change. The first styled change used the full compositor, at about 111 ms. Returning to an already rendered state reused the exact snapshot in under 0.01 ms for both cases. These are render preparation timings. Display conversion and presentation follow.

## 6. Expand preview dialogs vertically

**Issue.** Live preview windows grew briefly and hit an early ceiling when dragged.

**Cause.** The hosting controller derived the window’s maximum dimensions from the SwiftUI content’s bounds. Layer Style and Reduce Noise also used fixed-height views.

**Solution.** AppKit owns the minimum and maximum window dimensions. Layer Style’s scrollable controls and the Smart Sharpen/Reduce Noise preview accept the available height.

**Proof.** The hosted Layer Style test enlarges the child panel by 80 points, verifies its content area grows and closes it without changing the original document. [Apple hosting size options](https://developer.apple.com/documentation/swiftui/nshostingcontroller/sizingoptions)

## 7. Resize floating frames with the image

**Issue.** Zooming changed the artwork size inside a fixed floating window.

**Cause.** The floating window measured the art only when it opened.

**Solution.** Explicit zoom changes resize a floating frame to the image and its scrollbars, bounded by the current screen. Pan resets on axes where the whole image fits. Docked and fullscreen canvases retain their viewport layout.

**Proof.** The native document test changes zoom from 50% to 100%, verifies that the floating frame grows and checks that entering and leaving fullscreen returns to that frame and magnification.

## 8. Flatten small shadowed images faster

**Issue.** A two-layer low-resolution image with effects took several seconds to flatten.

**Cause.** Flatten recomposited the image through the paged renderer even when the same compact image was already rendered for display.

**Solution.** Eligible compact RGB8 raster stacks reuse the matching display composite. When there is no snapshot, the compact path uses the existing compositor’s normal preparation. Larger documents and higher-precision stacks keep the paged representation. The native button, authenticated document endpoint and action routes retain the same flattening transaction and white matte.

**Proof.** The shadowed raster test compares the reused snapshot result with the ordinary flatten operation. Seven optimized ARM runs at each size measured the following median preparation times on the same owned two-layer shadow fixture. The benchmark compared each candidate output to the original paged composite byte for byte.

| Canvas | Build 1015 | Candidate without a snapshot | Candidate reusing the displayed snapshot |
| --- | ---: | ---: | ---: |
| 640 × 480 | 220.99 ms | 57.55 ms | 1.79 ms |
| 1100 × 825 | 959.00 ms | 164.07 ms | 5.03 ms |

The grouped RGB16 fixture failed on build 1015 and in the first beta candidate. A separate optimized probe of that exact fixture found zero differing bytes in the stored flattened raster and 723 differing bytes out of 24,576 when the renderer recomposited that raster as the only Background layer. This reproduction pins the discrepancy to the later display/render stage.

**First follow-up.** The initial candidate drew every single visible RGB16 Background directly in full and regional renders. It refreshed the whole canvas when an edit changed whether the document used that path. The later Camera Raw regressions showed that the direct display rule needs a way to identify layers actually produced by Flatten Image.

The optimized check used the same grouped fixture with raster artwork, styled shapes, editable type, a masked Smart Object and an adjustment. All 24,576 bytes matched the source composite after Flatten and reopening the native archive, with zero differences in the regional redraw.

The before and after PNG export files were byte-identical. An independent PNG decoder also recovered all 24,576 expected bytes directly from the exported file. Photato’s own PNG import changed the same 11,890 bytes in both exports, so that discrepancy is in re-import. A 300,000 × 300,000 sparse RGB16 Background also redrew the implicit fill and distant edited pixel exactly using one stored tile.

**Regression.** All 27 focused Flatten and beta cases passed, including native archive reopen, regional redraw, edit-preview updates, the desktop action and the API. The broader 135-case run passed 133 cases. Its two failures reproduced with identical assertions before the RGB16 change. They cover the paged composition fixtures and the rendering update category after a full-canvas visibility change. A later isolated probe showed that the visibility optimization introduced the second failure earlier in this beta candidate. Build 1015 returns a full update, and the beta candidate returns a regional update covering the whole canvas. Both produced bytes identical to their corresponding full composite.


### December 4 RGB16 timing follow-up

The live site was verified separately against build 1015. Every Photato return link leads to the product page. The published provenance manifest now agrees with the 1,015-entry diary, the asset checksums and the build 1015 sources. [Live diary](https://forensicintelligence.ca/photato/diary.html) [Site manifest](https://forensicintelligence.ca/photato/assets/provenance.json)

Issue 8 also affects compact RGB16 documents. Build 1015 repeated the paged shadow composition even when the source preview was ready. The candidate reuses the matching full-resolution render. When no preview matches, it uses the same full-resolution compositor without the repeated paged preparation for an eligible compact stack.

| Two-layer RGB16 Drop Shadow | Build 1015 native | Candidate native | Candidate engine, cold | Candidate engine, cached |
| --- | ---: | ---: | ---: | ---: |
| 640 × 480 | 234.33 ms | 4.41 ms | 57.42 ms | 1.82 ms |
| 1100 × 825 | 987.48 ms | 22.47 ms | 166.53 ms | 5.52 ms |

Nine Apple Silicon runs per size timed the native command through the refreshed snapshot. Each checked the stored raster and Undo. The candidate preserved every displayed RGB16 byte before and after the flatten. Build 1015 stored the right words and changed some of them when showing the new Background. The engine matched the paged result with a matching preview, no preview or a stale preview. The broader comparison also matched all 45 shadow variants and sizes on Apple Silicon and under Rosetta.

The selected suite passed all 104 cases on each architecture. It exercised the compact path, PSD and PSB reopen, Camera Raw, native Undo, authenticated Photato requests and the Adobe-compatible Flatten action. These measurements end at editor snapshot publication. Display presentation and full release regression are separate. The public download remains build 1015. [Detailed development record](DEVLOG.md#december-4-2026--verify-the-live-build-1015-site-and-speed-up-rgb16-flatten)

### December 4 HDR Flatten and homepage follow-up

The RGB32 branch still recomposited small shadowed files through the paged renderer. It now reuses the current full-resolution composite when available. A missing or stale snapshot uses the ordinary full-resolution compositor. Both paths keep Float32 linear samples, including highlights above one and signed values below zero.

| Two-layer RGB32 Drop Shadow | Build 1015 native | Candidate native | Candidate engine, cold | Candidate engine, cached |
| --- | ---: | ---: | ---: | ---: |
| 640 × 480 | 269.45 ms | 26.10 ms | 61.54 ms | 0.035 ms |
| 1100 × 825 | 1,167.98 ms | 89.15 ms | 183.50 ms | 0.048 ms |

Nine Apple Silicon timings per fixture measured the command through the refreshed snapshot and engine preparation separately. Every run checked all stored and displayed samples and Undo. The 20 comparisons on each architecture matched the old paged output across the tested canvas sizes, transparent and opaque backgrounds, offsets, masks, and blend modes. Candidate native medians under Rosetta were 42.29 ms and 142.82 ms. All 107 selected tests passed per architecture. The authenticated Photato command, Undo, Adobe-compatible action replay and all three file reopen formats matched the expected HDR pixels. Evidence is under `artifacts/runs/2026-12-04-photato-1015-site-and-hdr-flatten`.

The diary return links and Step 1015 round trip worked in the browser. The public build, diary and 22 subsite files were consistent on both hostnames. The homepage formerly showed the early workspace while linking to current provenance. The updated page uses the build 1015 screenshot. The download is still the verified build 1015 archive. [Product page](https://forensicintelligence.ca/photato/) [Homepage capture](https://forensicintelligence.ca/#development)

### December 4 default canvas Flatten and website recheck

**Issue.** The smaller-canvas fix still sent a 1200 × 1200 two-layer shadow document through the slow paged render.

**Cause.** The reuse cutoff was one megapixel, below the default document size.

**Solution.** Eligible flat raster stacks now use the existing direct-effect budget, which includes the default canvas and Full HD.

**Proof.** Seven runs per case measured the native RGB32 Flatten command through publication of the refreshed editor snapshot. Each run checked the stored and displayed Float32 words and restored the source layers using Undo. The before measurement uses the previous Flatten implementation in the same optimized editor. Both architectures matched all 45 comparisons against the paged compositor. The authenticated endpoint and Undo, Adobe-compatible action replay, and native, PSD, and PSB reopen preserved the same HDR samples.

| Canvas | Apple Silicon before | Apple Silicon after | Rosetta before | Rosetta after |
| --- | ---: | ---: | ---: | ---: |
| 1200 × 1200 | 2,435.2 ms | 129.7 ms | 4,578.6 ms | 205.6 ms |
| 1920 × 1080 | 3,192.1 ms | 181.6 ms | 5,747.1 ms | 283.7 ms |

The focused run passed 108 of 108 cases on Apple Silicon and 108 of 108 under Rosetta. Build 1015 remains the public download. [Development record](DEVLOG.md#december-4-2026--flatten-at-the-default-canvas-size)

The live diary's four Photato return links resolve to the product page. The browser's Back to Photato link and product page's Step 1015 link completed a round trip. The 20 subsite files match on both hostnames. The homepage capture, diary, provenance manifest and GitHub Universal download identify build 1015. The downloaded ZIP matched its published SHA-256. [Photato product page](https://forensicintelligence.ca/photato/) [Published diary](https://forensicintelligence.ca/photato/diary.html#dev-step-1015)

### December 4 Flatten white matte and website verification

**Issue.** With Flatten's preview already available, preparing a partly transparent two-layer image with Drop Shadow still took time proportional to the stored pixels.

**Cause.** Flatten built a second pixel image to add white, then walked the tiles again to store the final depth.

**Solution.** The native, Photato API and Adobe-compatible command share a single Float32 matte and storage mapping. Coordinate-independent white compositing visits allocated tiles and handles the implicit sample once.

**Proof.** The table shows median editor time through refreshed snapshot publication over seven runs per case. Every case compared its stored and displayed RGBA samples to the previous matte and restored both editable layers through Undo. It also checked that the full-resolution and paged source composites gave the same flattened output.

| Document | Canvas | Apple Silicon before (ms) | Apple Silicon after (ms) | Rosetta before (ms) | Rosetta after (ms) |
| --- | --- | ---: | ---: | ---: | ---: |
| 8-bit | 640 × 480 | 23.0 | 12.6 | 39.8 | 22.0 |
| 8-bit | 1200 × 1200 | 112.5 | 66.3 | 199.0 | 121.2 |
| 8-bit | 1920 × 1080 | 271.9 | 91.7 | 263.9 | 172.0 |
| 16-bit | 640 × 480 | 13.7 | 4.2 | 22.6 | 8.4 |
| 16-bit | 1200 × 1200 | 71.8 | 30.1 | 120.0 | 57.3 |
| 16-bit | 1920 × 1080 | 102.4 | 37.2 | 168.6 | 78.4 |
| 32-bit | 640 × 480 | 36.3 | 25.0 | 59.1 | 45.2 |
| 32-bit | 1200 × 1200 | 188.9 | 137.6 | 300.5 | 238.3 |
| 32-bit | 1920 × 1080 | 262.5 | 180.4 | 416.4 | 332.4 |

The affected suites passed 135 of 136 cases on Apple Silicon and 135 of 136 under Rosetta. Both runs passed the new matte, Flatten and Camera Raw cases. The earlier regional Drop Shadow alpha assertion still fails. The authenticated Photato command and Undo, the Adobe-compatible action replay, and native, PSD and PSB reopen retained all compared HDR samples on both architectures. The optimized Apple Silicon full suite accounted for all 6,575 cases. It recorded 6,456 passes, 103 failures, 15 skips and one interruption. The previous full run recorded 105 failures. See the full case report for the current outcomes and the archived comparison for changes. The six failures absent from the previous full report reproduced on the retained pre-fix and current XCTest bundles. Contact Sheet API cancellation, interrupted during the full run, passed in isolation on both. Build 1015 remains the public download. [Development record](DEVLOG.md#december-4-2026--verify-diary-links-and-speed-up-the-flatten-matte)

The diary's four product links work. Back to Photato and the Step 1015 card made a complete browser round trip. All 20 subsite files matched on each hostname, all 1,047 link and resource targets checked across the two pages resolved, and the archive checksum matched build 1015. [Product page](https://forensicintelligence.ca/photato/) [Step 1015](https://forensicintelligence.ca/photato/diary.html#dev-step-1015)

### December 4, 2026 · Verify issue 8 and build 1015

**Website.** The live standalone diary's four links labeled Photato or Back to Photato open the product page. The product page's Step 1015 card returned to an expanded entry in the browser. The HTML, Markdown, scripts, styles, assets, provenance and license files matched both local copies and both live hostnames, 20 files per host. The Universal ZIP checksum matched the build 1015 publication manifest. The bundle identifies build 1015 and contains arm64 and x86_64 slices. [Photato](https://forensicintelligence.ca/photato/) [Step 1015](https://forensicintelligence.ca/photato/diary.html#dev-step-1015)

**Issue and cause.** After baking an HDR Background, the editor copied the whole linear image once more to produce the refreshed snapshot.

**Solution.** The full-resolution renderer shares the tiles of a single opaque linear RGB32 Background. Regional rendering and explicit paged requests continue through their existing paths.

**Proof.** The table shows the median of seven native command runs per fixture through refreshed snapshot publication. Each had a partly transparent two-layer document and an editable Drop Shadow. The two comparison binaries differ by the Background redraw optimization. Each test checked the stored and published RGBA samples and restored the original layers with Undo.

| 32-bit canvas | Apple Silicon before | Apple Silicon after | Rosetta before | Rosetta after |
| --- | ---: | ---: | ---: | ---: |
| 640 × 480 | 24.3 ms | 10.5 ms | 52.6 ms | 24.9 ms |
| 1200 × 1200 | 125.7 ms | 58.3 ms | 254.5 ms | 136.7 ms |
| 1920 × 1080 | 176.4 ms | 83.5 ms | 359.9 ms | 185.9 ms |

In a separate Apple Silicon comparison using identical opaque-background RGB32 Drop Shadow fixtures, the native command dropped from 274.4 to 4.8 ms at 640 × 480 and from 1191.7 to 24.2 ms at 1100 × 825. Each median covers nine runs through the refreshed snapshot, with exact stored and displayed samples.

Each architecture preserved all 632,448 RGBA bytes from 24 owned Photoshop RGB8 and RGB16 reference documents through native Flatten. The Photato API and Adobe-compatible action, plus native, PSD and PSB reopen, matched all 23,040,000 RGBA bytes of the HDR test. The focused suite passed 152 of 152 on Apple Silicon and 152 of 152 under Rosetta. The full Apple Silicon suite accounted for all 6,577 listed cases. Results were 6,459 passed, 102 failed, 15 skipped, and 1 interrupted. The remaining failures keep the candidate build local. Build 1015 is the public download. [Development record](DEVLOG.md#december-4-2026--verify-build-1015-and-reuse-the-flattened-background)

## 9. Set inches as the default

**Issue.** Users could select inches in some dialogs and had no application-wide default.

**Cause.** Rulers and New Document used pixels directly. Geometry’s units lived only for that dialog.

**Solution.** Settings → General → Measurements offers Pixels, Inches, and Centimeters. The preference is shared by New Document, rulers, the document status bar, Image Size, and Canvas Size. Conversion uses the document or dialog’s PPI.

**Proof.** The preference test saves inches and reloads it, creates a 2.5 × 1.25-inch document at 300 ppi and verifies 750 × 375 pixels. It checks the physical ruler spacing at the same resolution. The authenticated capabilities test reads the selected desktop unit, verifies that API geometry remains in pixels, and checks that the route rejects requests without the token.

## Focused regression

Before the Flatten follow-up, the optimized Apple Silicon run passed 96 of 97 focused cases. All seven December 3 cases passed. The workspace, floating panels, document UI audit, linked moves, layer visibility, menu and native Flatten workflow suites passed. The one failure was the grouped RGB16 image described in item 8.

The original API assertions pinned older command totals. They now use the published count of 310. Three tests now restore their shared AppKit tab preferences, so later tests can qualify both window modes. The linked-move test crosses the app's drag threshold before reading the active move session and checks the new fallback preview size without weakening its commit and Undo assertions.

## Full regression

Before the Flatten follow-up, the optimized Apple Silicon suite dispatched all 6,551 listed XCTest cases. 6,425 passed, 109 failed, 15 skipped, and 2 ended without an XCTest result.

The unfiltered diagnostic pass stopped in the 300,000 × 300,000 feathered-mask case. A process sample showed full patch composition inside the expression that expected a rejection. The final run isolated that fixture with a 180-second limit and continued all other batches. The original debug baseline separately stopped on a frame test that passed in the optimized candidate.

The unchanged optimized engine reproduced 11 representative failures selected from Flatten, masked adjustments, PSD layer comps, Print and Shape Blur. This check establishes that those failures predate the beta work. The complete candidate also contains failures elsewhere.

The following cases could not report completion during the full run.

- `PhotoCraftAppTests.PcraftSmartWorkflowTests/testCooperativeHTTPNestedSourceBoundaryRejectsAtomically` (runner exited on SIGBUS)
- `PhotoCraftImagingTests.PagedCanvasRendererTests/testMaskCacheSeparatesUnmaskedVariantsAndCancellationAfterWrittenPatch` (timed out)

An isolated retry of `PhotoCraftAppTests.PcraftSmartWorkflowTests/testCooperativeHTTPNestedSourceBoundaryRejectsAtomically` returned candidate SIGBUS and published engine SIGBUS.

## December 4 full regression after the visibility fix

The full optimized Apple Silicon regression ran all 6,558 listed cases. 6,432 passed, 108 failed, 15 skipped, and 3 did not finish. The first list interleaved a SwiftPM warning with one case name. The separated inventory recovered it, and the cross-document clone case passed in a separate run. The archive includes both inventories and runners. 2 executed failures were absent from the previous full run. The current run no longer reports failures in 3 previously failed cases.

The two newly failing tests cover Camera Raw Open Image and Open as Copy. Both failures reproduced in isolation. The retained engine passed all five RAW opening tests. The candidate treats these ordinary RGB16 Backgrounds as baked Flatten results and skips the usual working-grid rounding during display composition. The RAW tests separately require the stored source samples to remain exact. Flatten and RAW currently build the same Background flags and layer ID tag. A repair needs to preserve both workflows without changing the stored RAW samples. The interrupted Contact Sheet cancellation test passed in isolation. The maximum paged case and nested PSD API case remain interrupted in the full results.

## December 4 Flatten Image correction

The candidate records which RGB16 Background came from Flatten Image. This layer keeps its baked samples in full and regional redraws. Ordinary RGB16 Backgrounds, including Camera Raw Open Image and Open as Copy output, retain their previous compositing rule and their exact stored source pixels. Earlier documents without this marker keep their original rendering behavior. The renderer invalidates the canvas when a change switches between the two rules.

The first file check caught a standalone layer tag that the PSD reader rejected. The final marker resides inside the existing PSD layer metadata block. The candidate reopened PSD and PSB with zero differing bytes in a 93,600-byte RGB16 RGBA fixture on Apple Silicon and Intel under Rosetta. Build 1015 reopened both candidate files and retained their exact stored RGB16 layer samples.

Nine optimized Apple Silicon runs measured the native command through the refreshed editor snapshot. Each run compared the render to the source and checked Undo. The matching-fixture engine probe also compared the stored result to the original paged path, with and without a current snapshot and with a stale snapshot. All comparisons matched.

| Two-layer Drop Shadow fixture | Build 1015 | Candidate |
| --- | ---: | ---: |
| 640 × 480 | 228.56 ms | 12.45 ms |
| 1100 × 825 | 1,010.55 ms | 46.82 ms |

The exact engine preparation times were 1.81 ms and 5.23 ms with a matching cached preview, or 57.38 ms and 170.06 ms when recomposition was needed. These measurements end at snapshot publication in the editor process. Display presentation is outside the benchmark.

An independent decoder compared Photoshop 2026's saved composites on the owned 64 × 48 RGB16 artwork with a Drop Shadow. All 9,216 color words matched between the layered and flattened files. Photato's corresponding tests compare its own composites before and after Flatten. The reference check establishes the preservation contract for this example. [Adobe Flatten Image guide](https://helpx.adobe.com/photoshop/desktop/create-manage-layers/get-started-layers/flatten-layers-in-an-image.html)

The first 28-test selection passed on Apple Silicon, including the two RAW opening cases that failed before the correction. The 127-test affected selection passed 122 cases on each architecture. All Flatten and Camera Raw Open Mode cases passed. Both runs repeated two existing Camera Raw Filmstrip case failures and three PSD Layer Comp case failures caused by the missing `ag-psd-layer-comps.psd` fixture.

## Final December 4 regression after the Flatten correction

The completed Apple Silicon run accounted for all 6,558 cases. It recorded 6,434 passes, 105 failures, 15 skips and 4 interruptions. All five Camera Raw opening tests passed, including both regressions introduced by the first RGB16 Flatten change. Both optimized app targets build for macOS 14.0.

AppKit put up an error dialog when the Print pagination test tried to save a PDF in a missing test output directory. After creating the directory and ending the stalled test process, the full runner continued to the end. Print pagination and the interrupted Contact Sheet cancellation both passed in isolation. The maximum-canvas mask case and nested PSD API case still ended without an XCTest result. One Workflow Guide menu-highlight case failed in the full run after passing in the previous run. The same case passed in isolation on the final candidate. The full-run counts retain the original results.

[Full regression record](../artifacts/runs/2026-12-04-flatten-image-and-site/full-arm64/results.json)

## Publication

GitHub still serves build 1015, commit `fa199c6defd6411dea59bdc2b179d58c4fe27de9`. The candidate and its new diary entry are local while the release is on hold. The website diary was brought current through the published build. [Live diary](https://forensicintelligence.ca/photato/diary.html#latest)
