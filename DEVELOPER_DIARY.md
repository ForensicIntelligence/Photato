# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **910** · The 10 most recent entries, newest first.

## 2026-11-30 — Step 910 — Preview masked layers and Smart Objects at high zoom

Zoomed Free Transform now shows eligible groups, pixel and vector masks, and resolved Smart Objects in the visible canvas region. Linked masks follow the transform, including a margin for feathering. Unlinked masks retain their document position.

The native Debug test compared 35,802 display pixels with the normal Photato commit across 18 combinations. The fixtures include an inverted feathered pixel mask, an inverted cubic vector mask, and a Smart Object that began in perspective. Five retained Photoshop scale comparisons reproduced all 27,385 editable RGBA pixels and their layer bounds on both architectures.

Both architectures passed 848 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 8e24a5ccce5408cf695a773c8c0d01488f7b4fca3d7b5e77e25996352736835b.

**Development progress.** 24d 17h 31m 44s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-910) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_910.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 909 — Keep close Free Transform previews sharp on large canvases

Free Transform now draws the visible region of eligible large RGB raster documents when zoomed in. Pan, zoom and window resizing update the view while the original pixels remain available for the final commit.

The native test moved a raster stamp on a 300,000 × 300,000 canvas and matched the committed display after changes to pan, zoom and viewport size. A separate test compared 36,540 displayed pixels across axis scaling, affine rotation, perspective and three interpolators. Five retained Photoshop desktop scale comparisons also reproduced all 27,385 editable RGBA pixels and layer bounds on both architectures.

Both architectures passed 847 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 d883e65458ce56fcf166418cc943f5e79de4ae81d7d0ad995ee448d04dbe8eaa.

**Development progress.** 24d 17h 14m 54s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-909) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_909.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 908 — Scale edited sparse layers at the maximum document size

Free Transform can resample eligible nonuniform RGB8 layers at 300,000 pixels per side. The tiled Bicubic path preserves the implicit fill and the edited tiles, including transparent areas across tile boundaries. The native layer and Photato API commit use the same sampler.

The 75% scale matched 20,725 RGBA samples against bounded dense reference crops, including the true layer edges. A reduction to one pixel retained the sample selected by the normalized filter weights. All five earlier Photoshop desktop comparisons retained matching editable bounds and all 27,385 RGBA pixels on both architectures.

Both architectures passed 844 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 de971b16277955801b540b7f5cdd0407ca931799de895d9b8de1d5f91c1db43a.

**Development progress.** 24d 16h 57m 22s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-908) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_908.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 907 — Match Photoshop bicubic output during editable layer scaling

Free Transform applies a separable Bicubic filter to eligible editable RGB8 layers scaled along their axes. It keeps the layer at the requested whole-pixel origin and preserves editable transparency. The Photato HTTP command follows the same native commit path, including Undo and stale revision protection.

Build 907 matched the editable PSD layer bounds and all 27,385 RGBA pixels in five Photoshop 2026 desktop comparisons on both Mac architectures. The cases cover enlargement, reduction, mixed axis scales, and opaque and transparent layers. The measured bytes belong to decoded editable layers.

Both architectures passed 842 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ ZIP passed verification and offscreen launch on both architectures. SHA-256 8c516a61c34e631187b7f9ef2711d7d7dcafd820224fef6ad425cb5163e5775d.

**Development progress.** 24d 16h 31m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-907) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_907.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 906 — Keep editable raster samples intact during whole-pixel moves

Whole-pixel Free Transform moves keep the raster's original component samples and the hidden RGB beneath transparent pixels. Blur More resolves the same whole-pixel location in older documents that store translation across a layer position and an affine transform. It uses the existing sparse filter and keeps the document-space selection and filter mask aligned.

Build 906 matched the editable layer bounds and every stored RGBA sample in 28 Photoshop comparisons on each Mac architecture. Build 905 matched 20 of the same comparisons. The cases cover Move, Free Transform with three interpolators, and Blur More on opaque or transparent layers with pixels beyond the canvas. They measure editable layer output in PSD.

Both architectures passed 822 selected tests. The output audit recorded 95 passes and 31 cases below the threshold. The signed Universal macOS 14+ ZIP passed extraction and offscreen launch on both architectures. SHA-256 ba4200fd1ad9f5dca8e782a6b2d7b2e75874e6f1a179d92c4a418a6e700a0a66.

**Development progress.** 24d 15h 23m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-906) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_906.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 905 — Keep saved alpha channels in layered Photoshop files

Layered Photoshop files can list merged transparency before saved alpha in their metadata. Photato opens the saved channel as editable coverage and keeps the transparency attached to the image preview when exporting PSD or PSB. Older files with saved-only channel metadata continue to open.

The Apple Silicon and translated Intel builds matched the saved layer bounds and every stored and merged RGBA sample in six Photoshop Blur More comparisons. The inputs were saved Photoshop raster layers after scale, rotation, and a fractional move. For each input, Photato reproduced the whole-layer result and the result inside the same saved selection. Free Transform interpolation remains a separate comparison.

Both architectures passed all 776 selected tests. The output audit recorded 67 passes and 31 cases below the threshold. The Universal macOS 14+ ZIP passed signature, extraction and offscreen launch checks on both slices. SHA-256 7d9718ee7f00237afaca41102f33d15542cbfc2f3cb2cc0ebe327cc007f3f12c.

**Development progress.** 24d 15h 5m 58s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-905) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_905.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 904 — Blur More follows layers beyond the canvas

Blur More follows an integer-positioned raster layer past the canvas edge. Select All preserves existing off-canvas samples. Eligible selected edits on layers at the axis limit use smaller working areas, with one pixel of source data on each shared edge. Shifted Smart Objects keep Blur More editable.

Both optimized architectures matched every stored RGBA sample and the layer bounds in eight Photoshop PSD outputs across RGB8, RGB16 and RGB32. The shifted RGB8 Smart Filter also matched all 12,936 stored pixels. The native and authenticated HTTP tests verified a shifted 300,000-pixel-wide selection and Undo. Sparse Float32 output at 300,000 × 300,000 preserves the exact tested HDR samples, including hidden RGB and off-canvas samples. Blur More retains locked Float32 opacity through feathered selections.

The output audit reproduced all 92 recorded cases. 61 passed the strict threshold and 31 fell below it.

All 775 selected optimized tests passed on Apple Silicon and translated Intel. Both slices also replayed the two large Photoshop examples, with 12,590,081 stored pixels each. The Universal macOS 14+ ZIP passed signature, extraction and offscreen launch checks on both architectures. SHA-256 `ab68f258b14f82578b49d4d76c77e66587f743263f6275850c9303387a18a9fc`.

**Development progress.** 24d 14h 13m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-904) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_904.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 903 — Run Blur More on large documents

Blur More now applies to large RGB layers and editable Smart Filters. The renderer reads a one-pixel border around each patch, so it keeps the same samples across tile boundaries. Rectangular selections use the same calculation and preserve the source outside the selection.

Two 4,097 × 3,073 Photoshop PSDs matched all 12,590,081 stored pixels each, including the opaque and translucent cases. The two selected-area comparisons use the full Photoshop result inside the rectangle and the original outside. Both optimized architectures also passed native and HTTP tests for 300,000 × 300,000 sparse raster layers and Smart Objects.

The Xcode Debug app built and passed the focused core tests. All 768 selected optimized tests passed on Apple Silicon and translated Intel. Both slices separately replayed the large Photoshop examples and the smaller Blur More references. The Universal macOS 14+ ZIP passed signature, extraction and both offscreen launch checks. SHA-256 `47368b8eee20f72083a377bfeab5f1367c3281b5ef7fd536499bd53721b46132`.

**Development progress.** 24d 12h 43m 26s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-903) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_903.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 902 — Match Photoshop’s Blur More and keep the filter editable

Blur More now uses the measured Photoshop operation at RGB8, RGB16 and RGB32. The filter stays editable in PSD and PSB and works through the native editor and both local APIs.

All 93,540 pixels and all 41,870 affected pixels match across eleven owned Photoshop examples. They include an RGB8 selection, dense HDR colour, translucent layers and sparse RGB32 opacity. All four Smart Filter controls match the 1,280-pixel reference. Build 901 matched zero pixels while the filter was visible or its black mask bypassed.

The Xcode Debug app and all 765 selected optimized tests passed on Apple Silicon and translated Intel. Each optimized architecture passed 128 recent checks and 12 additional layer placement and trimming checks. Independent replay verified both slices against the same Photoshop samples. The signed Universal macOS 14+ ZIP passed both offscreen launches. SHA-256 `788b9f02c64418298b7103e2d897c093f1e51da269750c4e16ed9aeb1afbfe89`.

**Development progress.** 24d 11h 28m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-902) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_902.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 901 — Preserve exact pixels when Smart Filters are hidden

Hiding a Smart Filter stack or fully masking it now preserves the exact unfiltered Smart Object composite. The filters and mask stay editable and can be restored without reapplying them.

On the 1,280-pixel translucent reference, both controls match the stored Photoshop RGB8 and alpha samples across the full image. Build 900 already matched those stored samples. The new build also preserves all 1,280 internal Float32 pixels, up from 1,232. Visible Blur More and bypassing its black mask both remain below the output threshold.

The Xcode Debug build and all 764 selected optimized tests passed on Apple Silicon and translated Intel. Each architecture passed 127 recent checks, including the new identity test and the two checks that failed in build 900. The two separate strict Shape Blur triangle comparisons still fail. The signed Universal macOS 14+ ZIP passed extraction and both offscreen launch checks. SHA-256 `3a43e2b4942c2e9276161a281cd5ccde01cab01400183cd9d82c6198acab60cb`.

**Development progress.** 24d 10h 24m 31s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-901) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_901.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
