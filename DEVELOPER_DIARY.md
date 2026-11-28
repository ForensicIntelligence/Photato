# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **835** · The 10 most recent entries, newest first.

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

## 2026-11-28 — Step 833 — Transfer Guided Upright across RAW orientations

The filmstrip, clipboard and `raw.synchronize` transfer editable guides and projection into the target’s axes while retaining its TIFF orientation.

Adobe references covered four orientations, two constrain states and a tilted crop. Eight Photato results retained 2,084,464 original payload bytes. The largest normalized crop-coordinate difference was 0.0000013. In Photato’s renderer, 906,036 of 1,540,088 Float32 words matched across the two sets.

94 focused Debug tests passed at this step.

Geometry-only transfer retains the target’s crop. Full Adobe rendering, manual geometry and lens combinations remain open.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-833) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 832 — Copy and paste Camera Raw edits

Command-C captures the default groups. Option-Command-C selects groups. Command-V applies the recipe to one photo or the filmstrip selection as one Undo step.

The native clipboard transferred +0.85 EV and a separately selected 7 by 4 crop. Both donor files stayed byte-identical. The four saved targets retained 1,308,824 original payload bytes.

91 focused Debug tests passed at this step.

The optional `raw.settings.copy` operation returns the recipe, including original sensor dimensions when needed. Apply it using `raw.synchronize`. Interchange with Adobe’s clipboard remains open.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-832) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 831 — Synchronize Camera Raw crop and geometry

Option-S opens the filmstrip’s Synchronize controls. Option-Shift-S repeats the last choices. Crop & Geometry is unchecked by default, and a batch has one Undo step.

The measured Adobe transfer kept each target’s orientation and scaled the crop by the ratio of sensor diagonals. Photato matched the recorded crop coordinates within one millionth of the frame and retained 654,412 original payload bytes.

88 focused Debug tests passed at this step.

`raw.synchronize` accepts Crop & Geometry and also retains Geometry-only compatibility. The tested sample geometry matched across differently sized sensors. Independent RGB development in Adobe remains open.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-831) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 830 — Keep custom Camera Raw crop ratios in DNG and XMP

Camera Raw stores the ratio in sensor axes, displays it in the photo’s current orientation, and keeps the four crop coordinates when the ratio is unlocked.

Adobe Camera Raw 18.1.1 stored a 7 by 4 ratio using CropWidth, CropHeight and CropUnit 3. Photato reproduced the measured dimensions and the crop fields. Adobe showed the ratio after reopening Photato’s rotated DNG. The comparison retained 763,710 original payload bytes. Using the same Photato pipeline to reopen the tested output retained 741,468 Float32 RGBA words.

85 focused Debug tests passed at this step.

The optional API takes `settings.crop.aspectRatio` through `raw.develop`. Physical-size units and independent Adobe color and resampling remain open.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-830) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 829 — Rotate and flip selected Camera Raw photos

Rotate or flip a selection in the Camera Raw filmstrip or Grid. Each photo turns relative to its own orientation and keeps its crop and adjustments. The selection changes in one Undo step, and thumbnails reflect the new orientation immediately.

Adobe Camera Raw rotated an upright DNG from TIFF orientation 1 to 6 and a mirrored DNG from 2 to 7 in the same selection. The unselected DNG kept its original bytes and 12.50° crop. Photato matched both orientation changes and the exact native permutation across 1,013,760 Float32 RGBA words. The two DNG writes retained 515,128 original payload bytes.

Adobe Camera Raw 18.1.1 supplied the three-photo reference. The native workspace verified selected-photo rotation and Undo. [Adobe Camera Raw keyboard shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Xcode built the app. All 83 focused Debug tests passed. Both optimized architectures passed all 475 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Crop preset interchange, full Adobe RAW color and resampling, uncommon legacy geometry and orientation combinations, and physical-platform qualification remain open.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-829) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_829.md).

## 2026-11-28 — Step 828 — Rotate and flip Camera Raw originals

Camera Raw can rotate a photo 90° left or right and flip it horizontally or vertically. The crop remains editable, including its Straighten angle. Undo restores the previous orientation.

Adobe Camera Raw stored horizontal flip as TIFF orientation 2 and clockwise rotation as 6. The latter retained the four crop coordinates and the separate 12.50° angle. Photato read both Adobe DNGs and wrote matching orientation metadata. Its native comparisons checked 590,980 exact Float32 RGBA words and 515,392 retained original payload bytes. Adobe reopened the Photato crop copy at 12.50°.

R, L and both Command bracket shortcuts were verified in the native workspace. Both native flip controls were exercised on the owned Bayer photo. [Adobe Camera Raw keyboard shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Xcode built the app. All 81 focused Debug tests passed. Both optimized architectures passed all 473 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Complete Adobe RAW color and resampling equivalence, crop preset interchange, synchronized multi-photo orientation, legacy non-upright Geometry combinations, and supported physical platforms remain open.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-828) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_828.md).

## 2026-11-28 — Step 827 — Add Camera Raw Crop and Straighten

Camera Raw can draw, move and resize an editable crop. The native pane includes aspect presets, a lock, Straighten, angle and position controls, arrow-key nudging and Reset Crop. The original sensor data stays available, and Undo restores the previous frame.

Adobe Camera Raw 18.1.1 reopened the tested Photato DNG at 12.50° and 145 × 145 px. Photato also reopened Adobe’s crop at that size. Saving and reopening the Photato DNG preserved 254,570 original payload bytes and 84,100 native RGBA values. The independent Adobe and Photato 16-bit sRGB TIFFs measured 145 × 145 px, with 2,259 exact matches across 63,075 linear RGB components and a mean absolute difference of 0.01513.

The native app accepted C, drawing, moving, resizing, nudging, aspect presets, straightening, Reset, Undo and Cancel on an owned Bayer photo. [Adobe Camera Raw crop controls](https://helpx.adobe.com/ca/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/rotate-crop-retouch-images-camera.html).

Xcode built the app. All 79 focused Debug tests passed. Both optimized architectures passed all 471 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Exact Adobe resampling and color output, crop preset interchange, 90° Rotate and Flip in the Crop workspace, interactions with Upright, the revised lock control’s final live recheck, and physical-platform and latency checks remain open.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-827) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_827.md).

## 2026-11-28 — Step 826 — Add automatic Camera Raw Upright modes

The Camera Raw Geometry panel offers Auto, Level, Vertical and Full. Photato estimates perspective from long edges in the sensor image. The corrected preview, manual Geometry controls and Constrain Crop share the same renderer. Choose Recalculate Upright to analyze the photo again.

Adobe Camera Raw 18.1.1 stored four distinct mode settings. On the 360 × 352 grid the saved transforms were all identity. The larger architecture grid yielded Adobe corrections in every mode. Photato retained the imported matrices, while its independently computed projections differed. Each Photato DNG retained its original sensor samples and reopened with the same correction and raster. A second analytical fixture confirmed that Full can correct both axes independently of Vertical.

Captured the installed Adobe panel and XMP results on two project-owned synthetic Bayer photos. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

Xcode built the app. All 77 focused checks passed. Both optimized architectures passed all 469 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Adobe and Photato estimate different transforms on the measured reference. Broader scene analysis, exact rendered output, guide loupe, rotated RAW crops and physical-platform checks remain open.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-826) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_826.md).
