# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **964** · The 10 most recent entries, newest first.

## 2026-11-30 — Step 964 — Preserve editable overlapping rectangular folder masks

Photato preserves editable folder masks when rectangular vector components overlap or white-exterior pixel masks share the same folder.

The 10 overlapping-path references include Add, Subtract, Intersect, Exclude, inverted paths and empty intersections. The 11 white-exterior references cover separate editable raster mask channels, transparent artwork and live density and feather. The canvas, native archive and authenticated Rasterize Vector Mask command share the implementation, including Undo.

This evidence covers straight rectangular RGB8 mask components. Curves, transformed masks and other colour depths have separate open comparisons.

Both optimized Mac slices passed 947 selected checks and 368 independent PSD and PSB comparisons each, including exact merged colour and alpha. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `34c663dcb6b739de973b2779fd0e9089e28510618686040d47d0c716e31c8dfc`.

**Development progress.** 25d 8h 56m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-964) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_964.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 963 — Keep white-exterior pixel masks editable on Pass Through folders

A pixel mask created by Hide Selection can keep a white exterior and its own bounds when combined with a folder vector mask. PSD and PSB preserve the separate pixel mask channel alongside the editable vector path.

The 88 independent file comparisons passed. The initial Intel release run reported one Workflow Guide menu-position failure. A targeted rerun passed on both Mac slices. Build 964 includes the white-exterior changes and passed the full selected suite on both slices.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-963) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_964.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 962 — Preserve inverted and compound rectangular folder masks

Photato preserves editable inverted and compound rectangular masks on RGB8 Pass Through folders.

The eight Photoshop references include a fractional inverted rectangle, an inverted rectangle crossing the canvas, a rectangular hole, disjoint islands, and masks paired with editable pixel coverage. Both optimized architectures matched 64 new PSD and PSB comparisons and 136 earlier disjoint-mask cases. The checks covered channel declarations, mask records and samples, and merged colour and alpha. The native and authenticated Rasterize Vector Mask paths also passed Undo checks.

The measured paths use straight rectangular components. Crossing components, curves, and deeper colour modes need separate coverage.

Both optimized Mac slices passed 943 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `8d670bca2214a4aa28aa6d923fd5bd6db6ae85ce32b876640dee23ed42f76c24`.

**Development progress.** 25d 8h 29m 7s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-962) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_962.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 961 — Preserve editable masks when a folder intersection is empty

Photato keeps both editable masks on Pass Through folders when their intersection is empty.

Both optimized architectures matched all merged colour and alpha samples, folder-mask records, channel declarations, and stored mask samples in 136 PSD and PSB comparisons. The 17 reference states include disjoint, touching, one-column, overlapping, off-canvas, and empty masks, with combinations of live Density and Feather. The authenticated Rasterize Vector Mask command shares the native transaction and Undo.

The comparisons cover RGB8 folders and the captured mask settings. Higher bit depths, slanted and curved contours, and other blend modes remain under audit.

Both optimized Mac slices passed 941 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ffa31ea3bf8b692b719dfcda8327fc09a4f6ebc2b0f8106fd976beae5f7bb66c`.

**Development progress.** 25d 8h 13m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-961) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_961.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 960 — Match fractional rectangular vector masks

Photato reproduces the measured subpixel coverage for fractional rectangular masks on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample and all tested folder-mask records and bytes in 32 PSD and PSB comparisons. The tests cover reopening Photoshop files and regenerating the coverage from the editable paths, before and after rasterization.

The tests cover fractional rectangles, combined pixel and vector masks, and live settings on either or both masks. Slanted and curved contours still show antialiasing differences in the independent audit.

Both optimized Mac slices passed 939 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `9174004181fd0b69188e21f74e11348f73453d80273825fac53e4148da39d17e`.

**Development progress.** 25d 7h 53m 1s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-960) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_960.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 959 — Preserve live settings for paired folder masks

Photato preserves separate live density and feather settings for both masks on a Pass Through folder in PSD and PSB.

Across both Mac architectures, all 60 editable folder-mask records and the corresponding stored mask channels matched Photoshop. The audit also matched 144 group-end records across the 72 PSD and PSB comparisons.

Merged pixels matched exactly in 38 of 72 comparisons. Each remaining comparison differed by one sample value at up to two merged RGB pixels and two alpha samples. The lowest affected folder-mask result after baking a vector property was 99.644%. Rasterized child masks reached at least 99.824% exact agreement in the affected area, with a largest individual byte difference of 14.

Both optimized Mac slices passed 937 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ef770c867525d4f7f4da03008f426d5fd7758f63476664ebb1cfccfd93657bbd`.

**Development progress.** 25d 7h 36m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-959) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_959.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 958 — Keep folder vector masks editable in PSD and PSB

Photato preserves editable vector masks on Pass Through folders in PSD and PSB, including folders with a separate pixel mask.

Both Mac architectures matched every merged colour and alpha sample in 60 Photoshop comparisons. The saved folder-mask samples, path data and mask settings matched, along with 120 group-end records.

The tests covered two folder opacities, a hidden backdrop, a second grayscale mask, and live vector-mask density and feather. The lowest affected-area result for child-mask rasterization was 99.809%, with differences of one byte. Disabling a saved pixel mask can expose vector edge samples that were ambiguous in the combined channel.

Both optimized Mac slices passed 935 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `719afbcf09779e60e5e43ab9f1d145bcf431b2a731fee0d163efe2909f46d0cd`.

**Development progress.** 25d 7h 18m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-958) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_958.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 957 — Match the tested folder-mask feather range

Photato matches the tested live pixel-mask feather settings from 0.5 px through 120 px on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample in 80 Photoshop comparisons. The saved folder-mask samples and settings matched, along with 160 group-end records.

The eight tested feather values were 0.5, 1.25, 3, 3.5, 7, 11, 80 and 120 px. Three cases also reduced density to 67%. The lowest affected-area result for child-mask rasterization was 99.800%, with differences of one byte. Other fractional settings and non-aligned masks use the existing fallback.

Both optimized Mac slices passed 933 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `56f53ce155b3a32a892840111d8cffaf1167483bf755382b8cf746b457989d27`.

**Development progress.** 25d 7h 5m 27s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-957) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_957.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 956 — Preserve live density and feather on folder masks

Photato preserves live pixel-mask density and 2.5 px feather on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample in 40 Photoshop comparisons. The saved folder-mask samples, density, feather metadata and 80 group-end records matched too.

The tests covered density at 33% and 67% and live feather at 2.5 px. The lowest affected-area result for child-mask rasterization was 99.824%, with differences of one byte. Other live feather radii still need independent comparisons.

Both optimized Mac slices passed 931 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ef51cf487fc29e6f06a5431e86947c2824c4439495702ff100e5d9f7dffd3d98`.

**Development progress.** 25d 6h 55m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-956) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_956.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 955 — Preserve editable pixel masks on Pass Through folders

Photato preserves editable pixel masks on Pass Through folders in PSD and PSB.

The native compositor and the importer use the same RGB8 mask and opacity calculation. Both Mac architectures matched all merged colour and alpha pixels in 60 Photoshop comparisons. The same comparison matched all 120 group-end records and each tested folder mask.

The tested settings include aligned masks with stored graded edges, several folder opacities, and nested masked groups. Child-mask rasterizations still differ by up to one byte. The lowest affected-area match is 99.809%.

Both optimized Mac slices passed 929 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ce03454778799ff4ac01fccd5c6411a98928b3c77be7cb5a03340123fdf45368`.

**Development progress.** 25d 6h 14m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-955) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_955.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
