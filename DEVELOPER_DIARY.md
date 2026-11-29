# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **846** · The 10 most recent entries, newest first.

## 2026-11-28 — Step 846 — Add Subject and Background masks to Camera Raw

Camera Raw can find a photo’s subject on the Mac. Choose Subject or Background in Masking and adjust Exposure, Color or the other local controls. Invert swaps the affected area. Add, Subtract and Intersect combine the result with existing components. The optional Photato API uses the same mask engine and history.

Captured Adobe Camera Raw 18.1.1 Subject and Background recipes on identical owned 768 × 768 linear DNGs. Compared local −1 EV edits using RGB samples from sRGB 16-bit TIFFs. For pixels with an edit above 256 codes, the edit footprints had intersection-over-union scores of 0.97056 (Subject) and 0.96922 (Background). The whole RGB outputs differed by 4,142.34 and 4,370.68 mean absolute 16-bit codes respectively. The unmasked baseline differed by 4,043.41 codes. That comparison measures rendered changes on one scene and leaves Adobe mask alpha and raw byte-equivalence open.

Both optimized builds passed 582 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes because grouped runs crashed in builds 844 and 845. The signed Universal macOS 14+ ZIP contains 81,792,493 bytes with SHA-256 `d996e7598fbd471cb0afb8199f23224e8b1821622657175d185d7a38683bc74d`.

**Development progress.** 23d 9h 41m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-846) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_846.md).

## 2026-11-28 — Step 845 — Align Camera Raw shortcuts and refine Auto Mask

L and R open Linear and Radial Gradient masks. Shift-L adds a Linear Gradient and Shift-U creates a Luminance Range in Masking. W toggles Auto Mask during Brush editing. Command-brackets and Shift-Command-arrow keys rotate the original. The Camera Raw workspace leaves text editing alone.

Auto Mask matches the measured reference coverage more closely on the held-out path. The local change in the rendered pixels is closer as well. The whole TIFF remains different and its mean error increased slightly. The RAW preview reuses validated geometry and produced the same draft coverage checksums in the benchmark.

Both optimized builds passed 579 selected tests, including the two new checks and the expanded projective suites. The Intel build ran under Rosetta. Both slices passed their offscreen checks in the extracted signed Universal macOS 14+ package. The ZIP contains 81,711,189 bytes with SHA-256 `e6b3e09a1ee9f29a75f131470480e518df34f4b7171ec647431cf0b5c45fcf56`.

**Development progress.** 23d 9h 16m 01s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-845) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_845.md).

## 2026-11-28 — Step 844 — Paint and erase Camera Raw masks

Press K in Camera Raw to paint a mask. Set Size, Feather, Flow and Density in Masking, or turn on Auto Mask to limit painting by source color. Erase has its own tip settings. Option temporarily switches paint and erase, and Shift-K adds a Brush component to the selected mask. One Undo removes one stroke. Brush strokes stay editable in version 103 native archives, supported XMP, and the Photato API.

A bounded overlay updates during a drag. The full RAW renderer commits the stroke after release. The tested Photoshop references still differ, especially for Auto Mask. End-to-end display cadence and physical tablet behavior remain open.

Both optimized builds passed 538 selected tests, including all five new Brush methods. The Intel build ran under Rosetta. The extracted Universal macOS 14+ ZIP passed signature and offscreen checks on both slices. The ZIP contains 81,694,234 bytes with SHA-256 `edc279d0dabd4055f0b8bbb9cb34ede8e2439a2435fa05f205df2fccab2b23e2`.

**Development progress.** 23d 8h 56m 31s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-844) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_844.md).

## 2026-11-28 — Step 843 — Sample colors with Camera Raw Color Range

Color Range can sample points and areas on an original RAW photo. Shift adds samples, and Option-click removes a marked sample. Refine changes the width of the selected range. A range can be added, subtracted or intersected with another component. Native archives preserve the recipe in version 102, and the API uses the same coverage as the preview.

The native test verified Shift-C, two samples, removal, Undo and an intersecting area. Cancel preserved the DNG checksum. The native archive and XMP retain editable samples. Photato writes its own XMP fields when newly created samples lack an Adobe color model.

Adobe Camera Raw accepted the corrected Photato point, area, and two-point XMP records. Adobe-rendered differences against the matching Adobe-authored recipes averaged 0.37–0.64 channel codes. All twelve native 16-bit TIFFs still differ from Adobe pixel output. [Validation](PhotoCraftSwift/docs/SOURCE_PUBLICATION_843.md).

Both optimized builds passed 533 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 8h 6m 36s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-843) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_843.md).

## 2026-11-28 — Step 842 — Preview RAW Exposure while dragging

Camera Raw displays a provisional frame when dragging the Light panel’s Exposure slider on an original RAW. The workspace combines rapid slider updates and keeps the preview visible while it develops the full file. A drag records one Undo entry. Done and Open become available after the final render. The API uses the same exact full-source result as before.

A live test on an owned 37.7-megapixel Bayer ramp visibly darkened the preview before full development completed. One Undo restored zero Exposure, and Cancel preserved the original DNG checksum. In a separate benchmark, the preview stage generated 47 warm frames at a 0.93 ms median. Full UI frame rate and optimized full-image times remain open.

Both optimized builds passed 530 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 7h 51m 52s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-842) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_842.md).

## 2026-11-28 — Step 841 — Apply global RAW Exposure before tone mapping

The Light panel’s global Exposure control now works in the RAW decoder’s linear stage. Global and local mask exposure share the same gain. When their combined EV reaches zero, the decoded samples are retained exactly. Older RAW recipes with a nonzero global Exposure can render differently when redeveloped. The separate Sensor Exposure control and the rendered Camera Raw Filter keep their existing behavior.

Adobe Camera Raw exported twelve 16-bit TIFFs from owned gray and chromatic Bayer fixtures. The change reduced mean absolute channel error on all ten adjusted renders, from 1,670.04–6,575.33 to 405.63–1,516.38 codes. Both unedited Photato controls matched build 840 byte for byte. Adobe pixels still differ.

In a live Camera Raw session, a drag to −1.01 EV darkened the preview and changed the histogram. One Undo restored the original exposure. The editable range kept its limits and no longer exposed an empty spatial overlay to assistive tools. A searchable Photato Help article covers Luminance Range.

Both optimized builds passed 528 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 7h 28m 50s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-841) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_841.md).

## 2026-11-28 — Step 840 — Select brightness bands with Camera Raw Luminance Range

Luminance Range now works as a standalone mask and as a component of a compound mask. The native workspace can sample a point or area, adjust the four brightness limits, invert the range, and display its luminance map. Camera Raw uses the same exposure-neutral samples for the preview, original RAW development, and Photato API.

An owned Adobe-authored DNG reopened with its original brightness limits. The live test sampled a different band, exercised Undo and Redo, and intersected it with a Linear Gradient. Implied rotation and crop remain aligned with the scene. Native archives preserve the editable range and positions in version 101.

Forty-eight Adobe TIFFs document the range response on grayscale and colored scenes. The native render confirms stable coverage while global exposure changes. Adobe output still differs. The largest difference on these inputs follows the global Exposure stage and is recorded separately from the luminance mask. [Validation and measurements](PhotoCraftSwift/docs/SOURCE_PUBLICATION_840.md).

Both optimized builds passed 527 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 6h 55m 27s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-840) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_840.md).

## 2026-11-28 — Step 839 — Edit Camera Raw compound gradient masks

Camera Raw can add, subtract, or intersect ordered Linear and Radial Gradients inside a mask. Each component can be edited, inverted, enabled, arranged, and removed. The preview and Photato API share the same coverage rules. Native archives use version 100 only when the document requires it, so older readers cannot silently lose a compound-mask recipe.

Live checks drew a subtractive Linear Gradient over an imported radial mask and then added an intersecting Radial Gradient. Undo and Redo preserved the two-component state. The authenticated API check covered duplicate IDs, rotated and cropped source editing, archive download and reopen, and exact retention of the original DNG.

Eight Adobe TIFF comparisons measured 19.16–172.64 mean absolute codes. Independent native and Adobe exposure controls explain most of the largest error on the test image. Exact Adobe pixels remain open. [Validation and measurements](PhotoCraftSwift/docs/SOURCE_PUBLICATION_839.md).

Both optimized builds passed 524 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 6h 13m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-839) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_839.md).

## 2026-11-28 — Step 838 — Apply masked exposure before the Camera Raw tone curve

Camera Raw applies the combined exposure from active gradient masks in the RAW decoder’s linear stage. Bounded image tiles keep the unmodified sensor cache available for subsequent edits. Where the combined EV is zero, Photato keeps the original decoded samples. The same processing is used in the native preview, Smart Objects and `raw.develop`.

Against three Adobe 16-bit sRGB TIFFs, average absolute channel error was 20.70–35.23 codes. Build 837 measured 191.60–335.49 on the same files. All 234,457 exterior pixels matched the unmasked Photato reference exactly. Exact Adobe pixels still differ across the tested images. [Validation and measurements](PhotoCraftSwift/docs/SOURCE_PUBLICATION_838.md).

In the live editor, the imported Feather 63 mask darkened at −1 EV and brightened at +1 EV. Undo restored the original setting. Debug checks also covered overlapping opposite exposures, mixed adjustments, orientation and source reuse. The 37.7-megapixel edit stayed file-backed, retained the original DNG and preserved the untouched patches byte for byte.

Both optimized builds passed 509 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 5h 45m 00s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-838) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_838.md).

## 2026-11-28 — Step 837 — Calibrate Camera Raw Radial Gradient feather

The Radial Gradient’s soft edge now extends past the editable ellipse. The native overlay and `raw.develop` share the new curve. Feather 0 keeps a hard edge, and Invert Gradient complements the mask.

Camera Raw 18.1.1 exported controlled 16-bit sRGB TIFFs from a flat Bayer DNG. Positive and negative exposure steps supplied separate calibration curves. The six held-out images compared 233,889 inferred coverage samples. The measured error fell from 0.0571–0.1090 RMSE to 0.0015–0.0045 in the compiled Swift implementation. The test includes rotated and small ellipses and intermediate Feather values. [Reference measurements](PhotoCraftSwift/docs/CAMERA_RAW_RADIAL_FEATHER_837.json).

The live app reopened an Adobe mask at Feather 63 and displayed its soft and inverted overlays. Feather 0 produced a hard edge. Xcode built the app and 97 focused Debug tests passed. Direct 16-bit TIFF comparisons still found different RGB values in the baseline and masked outputs. The full RAW rendering pipeline and compound masks remain open.

Both optimized builds passed 506 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 5h 10m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-837) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_837.md).
