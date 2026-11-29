# Open HEIF in Camera Raw

Set the File > Open format to Camera Raw to open a HEIC photo with 16-bit working depth. Eligible full-range SDR HEVC images use VideoToolbox to decode the luma and chroma planes. The editor reconstructs one image's chroma samples before converting to RGB16. Direct images and tiled grids use the same colour conversion. Cropped edge tiles retain the primary image's dimensions.

The selected format opens the Camera Raw workspace and offers the input photo's embedded device depth in Lens Blur when its dimensions match. Lens Blur starts disabled. Open applies Camera Raw settings to the new document. Cancel closes the draft and leaves the original photo intact.

The ordinary HEIC opening path keeps the usual ImageIO interpretation. The Camera Raw route uses ImageIO for photos whose sample layout or colour metadata falls outside the native plane decoder's supported cases. The result still uses 16-bit working depth where the selected source supports it. Limited-range video, rotated HEIF item properties, 10-bit HDR, and alpha do not use the new planar path.

## API

Use the raw format value in the X-Photato-Open-Format header of POST /v1/documents/import to open a HEIC photo with the same precision path. A normal image/heic import follows its original decode. The authenticated cameraRaw.lensDepth.prepare command can read device depth from the same original file and prepare an editable recipe for the imported image. Sensor RAW and its development settings continue to use the existing RAW source route.

## Evidence

The original Camera Raw neutral calibration is an owned 960 × 640 chart. The tiled fixture combines two separately coded owned charts and crops the rightmost tile to make a 1,887 × 640 image. Its edge dimensions, order, and high-precision values are covered by targeted tests. Tests also cover embedded depth in the desktop workspace and the equivalent authenticated upload.

The native Xcode Debug build passed with the existing development flags, along with all 18 focused tests. The authenticated import and the desktop workspace use the same pixel values. Revert retains the Camera Raw working precision. The test harness initializes the shared AppKit document controller before creating the draft document.

In the signed local QA build, opening the owned calibration HEIC through the Camera Raw format picker loaded the preview in RGB16. Use Device Depth activated the source map and showed Blur Amount and Bokeh Boost at 50. Open committed the edit. Undo removed the edit, and the imported document closed normally. Cancel on the separately opened tiled fixture discarded that temporary document.

On the owned calibration HEIC, ordinary open had a mean RGB16 error of 241.44 against Adobe Camera Raw’s neutral PNG. The new import measured 33.76. Neither result had any exact RGB pixels across the 614,400-pixel chart. This is an improvement in source decoding. The 99% exact output acceptance threshold remains open.

Neutral RGB16 error fell from 241.44 to 33.76 levels on the calibration chart. The holdout had a mean error of 33.48. All four active Lens Blur exports fell below the 99% exact agreement floor. Even with the same unblurred RGB16 pixels, the Amount 50 comparisons matched 0.22% and 0.15% across the two whole images. Both comparisons matched fewer than 0.001% of affected pixels. Lens Blur output remains open.

The native Xcode Debug build and all 18 focused checks passed. All 688 selected optimized checks passed on each architecture, including 92 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,692,118 bytes with SHA-256 `742ced60c384333feb6e0d394949de6e42075a6cec7635b25690ff071b634898`.

**Development progress.** 24d 3h 27m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Package and test receipts](SOURCE_PUBLICATION_891.json).
