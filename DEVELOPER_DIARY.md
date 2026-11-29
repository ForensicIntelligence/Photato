# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **843** · The 10 most recent entries, newest first.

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

## 2026-11-28 — Step 836 — Open the Workflow Guide from the toolbar and fit each step

Click the lightbulb immediately to the left of Export As to show or hide the Workflow Guide. Its tooltip is “Workflow Guide,” and Window › Workflow Guide opens the same panel. Help and the read-only capabilities catalogue list the toolbar entry.

The guide keeps its current width and fits the height of the current suggestions or step to the screen. Longer steps can scroll while Back, Show Me, Next and End Guide stay in a separate footer. An active cue stays clear of the larger panel when space allows.

The Xcode Debug app displayed the lightbulb in the requested position. It measured 245 pixels tall for layer suggestions, 265 for the first step, 249 for the next step and 265 again after Back. The live lesson used text and symbols. Ten Workflow Guide and two Help Debug tests passed, including the added screen-edge sizing test.

Both optimized builds passed 505 selected tests on Apple Silicon and translated Intel. The Universal ZIP was extracted, its signature was verified, and the app rendered an offscreen smoke image on both architectures.

**Development progress.** 23d 4h 32m 44s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-836) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_836.md).

## 2026-11-28 — Step 835 — Radial Gradient, Welcome Tour and searchable Help

Photato asks whether you’re coming from Photoshop the first time it opens. The switching tour shows the workspace, keyboard shortcuts and PSD handoff. The beginner tour opens a practice image and guides you from the first edit to export. Help › Hands-on Tutorials opens the tour again.

Help › Photato Help has 25 linked task articles, keyboard shortcut and keyword search, and a reference for the installed menus and tools. Start an eligible Workflow Guide lesson from an article to see its first step in the editor.

Camera Raw adds J for Radial Gradient. Draw, move, resize or rotate the ellipse, set Feather, and press X to invert. An edit saved to DNG kept 253,440 original sensor bytes and rendered in Adobe Camera Raw 18.1.1. Adobe's feather response extends beyond Photato's current approximation.

Both tour paths and Help were checked live on Apple Silicon. Xcode built the app and 112 focused Debug checks passed across the Camera Raw, Help and Workflow Guide runs. Both optimized builds passed all 504 selected tests on Apple Silicon and translated Intel, including six new tests. The ad-hoc signed Universal ZIP was extracted and verified, and the app rendered an offscreen smoke image on both architectures.

**Development progress.** 23d 4h 16m 54s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-835) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_835.md).

## 2026-11-28 — Step 834 — Add editable Camera Raw Linear Gradient masks

Press M to open Masking on an original-backed RAW image. Draw and move a Linear Gradient, drag its handles, and adjust exposure or color inside its editable coverage. The name commits with Return or Tab. A DNG or XMP can carry the mask.

Photato imported Adobe’s −1.25 EV mask. Adobe Camera Raw 18.1.1 reopened the Photato-written −1 EV DNG and displayed the gradient. The final native save retained 253,440 original sensor bytes and reopened with the name and endpoints intact. The Adobe fixture’s complete bytes stayed the same.

97 focused Debug tests passed at this step.

`raw.develop`, `raw.inspect` and `cameraRaw.settings.convert` share the typed mask recipe. The round trip currently covers supported single-component Linear Gradients. Compound, brush, radial and adaptive masks, Adobe-side editing and exported byte comparisons remain open.

See [Adobe Camera Raw masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html) and [Adobe shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Both optimized architectures passed all 489 selected tests, including the three new mask tests. Intel ran under Rosetta. Both Universal slices rendered offscreen and the extracted signature verified. The macOS 14+ ZIP contains 80,971,430 bytes with SHA-256 `ba4d80e4f8e6dc3b968b8d68b94b823180f91bb955cca7fb95ab95ac76ed4a9f`.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-834) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).
