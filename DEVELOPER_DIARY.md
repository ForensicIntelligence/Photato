# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **968** · The 10 most recent entries, newest first.

## 2026-11-30 — Step 968 — Match RGB16 Pass Through folder composites

Photato matches the measured 16-bit Pass Through folder composites, including partially transparent backdrops and nested groups.

The renderer rounds the before and after alpha contributions separately, then uses them to mix straight colour before matting. Aligned Normal child layers use the measured mask and opacity arithmetic. PSD and PSB match every merged component in 88 new group comparisons, 24 earlier gradient comparisons, and all 200 measured RGB16 Density and Feather profile comparisons. The authenticated rasterization command and Undo use the native transaction.

The comparisons cover measured Normal raster layers, Pass Through folders, and the recorded mask settings. Wider RGB32 feather, transformed child masks, and other blend combinations remain under audit.

Both optimized Mac slices passed 956 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `99a8cf4a442d342093adba3df1a47214fae3e4fa9e0553d9608ce4f13ba6c2d7`.

**Development progress.** 25d 10h 20m 59s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-968) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_968.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 967 — Match RGB16 folder-mask Density and Feather

Photato matches the measured RGB16 Density and Feather samples on Pass Through folder vector masks.

PSD and PSB keep the edited mask settings and exact samples in 200 RGB16 comparisons. Rasterize Vector Mask uses the matching working-grid rounding and the native and authenticated paths share Undo. Across the profile replays, 24 RGB16 and 16 RGB32 merged images match every compared component. The earlier 432 RGB8 comparisons also passed on both architectures.

These comparisons cover the measured feather radii and density settings. Other RGB16 blend combinations and RGB32 feathered rasterization have remaining differences.

Both optimized Mac slices passed 954 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `bfa2242d8a0c4c2a2170c35ab57355b2ed83455536e31a7f6e7f9082ec5e157c`.

**Development progress.** 25d 10h 14m 38s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-967) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_967.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 966 — Preserve editable deep RGB folder masks

Photato preserves editable vector-mask coverage in supported 16- and 32-bit RGB Pass Through folders.

The renderer uses the matching working-grid conversion for each RGB depth. PSD and PSB retain the vector path and mask-channel declarations, and Rasterize Vector Mask keeps the proper raster-mask bounds. Native editing and the authenticated Photato API share the transaction and Undo. The optimized builds matched all 432 earlier RGB8 comparisons, and matched all merged Float32 words in the 16 unfeathered RGB32 comparisons.

Across 48 high-bit-depth comparisons, all mask records and vector path bytes matched. The stored mask samples matched or were absent as expected in 40 cases. The RGB16 stack composite and live feathering still differ from Photoshop in the remaining cases.

Both optimized Mac slices passed 951 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `e35cde086350360591ed8303d619f137af07d22b1fa3d738b1c806149dc1885c`.

**Development progress.** 25d 9h 26m 43s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-966) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_966.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 965 — Preserve editable L, U and stepped folder masks

Photato preserves editable L, U and stepped vector-mask outlines on Pass Through folders.

The eight new RGB8 references cover straight right-angle paths, inward corners, inversion, intersections, XOR, off-canvas contours, and live density and feather. The desktop and authenticated Rasterize Vector Mask workflow preserve the same rendered result and support Undo. Both optimized architectures matched 64 new PSD and PSB comparisons and 368 earlier ones.

Slanted and curved paths, and wider coverage at other colour depths, remain under audit.

Both optimized Mac slices passed 949 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `1dc1e7609ed31b6b2db927cb08e4c488b3591859aebfde7bc93f181f89fc2461`.

**Development progress.** 25d 9h 17m 3s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-965) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_965.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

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
