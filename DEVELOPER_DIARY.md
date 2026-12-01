# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **973** · The 10 most recent entries, newest first.

## 2026-12-01 — Step 973 — Run Shape Blur on paged RGB documents

Shape Blur now runs on paged RGB documents.

The independent Photoshop 27.2.0 comparison matched all 12,590,081 editable RGB16 pixels on each optimized Mac slice, including the 103 changed pixels. The source was an owned 4,097 × 3,073 opaque impulse with a five-pixel concave L. The native filter and authenticated API were also tested on a sparse 300,000 × 300,000 canvas. The tests cover a raster layer, an editable Smart Filter, Undo and a soft selection.

The large-document sheet currently displays a reduced overview. Pixel-scale viewport navigation is being qualified separately. The earlier strict triangle and trapezoid differences remain, and fully populated maximum-size layers still need throughput tests.

Both optimized Mac slices passed 966 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `bd455f2750edf269a3688690413dfb85d7bb577de813d7e8f1e4fb5b8d4fe71f`.

**Development progress.** 25d 11h 42m 54s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-973) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_973.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 972 — Match RGB16 custom Shape Blur arithmetic and layer bounds

Photato uses Photoshop’s measured RGB16 arithmetic for custom Shape Blur.

Both optimized slices matched every editable and merged sample on the four owned concave L captures with opaque, transparent and sparse transparent inputs. The measured five-pixel preset also preserves editable layer bounds and hidden-colour handling. The native chooser, authenticated filter command, PSD and PSB output and Undo use the same operation.

The seven-pixel trapezoid is exact in 193 of its 196 affected editable pixels. It remains below the 99% affected-region threshold. The earlier strict RGB8 and RGB32 triangle references still differ. This build’s selected suite keeps those two strict references tracked separately. Opaque merged PSD channel counts also differ from the measured Adobe files.

Both optimized Mac slices passed 963 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `3133855a5f078f309a71e42623b29b6c0161dd8df512687bb1e52cff16c73861`.

**Development progress.** 25d 11h 26m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-972) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_972.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 971 — Preserve RGB32 folder mask settings when rasterizing

Photato preserves live pixel-mask settings when rasterizing RGB32 folder vector masks.

Six vector Density settings and ten combinations with Reveal and Hide pixel masks matched Photoshop 27.2.0. The 128 additional PSD and PSB comparisons matched the stored mask samples, editable path data, signed mask bounds and merged RGB and alpha. The cases include imported coverage and regenerated coverage, before and after rasterizing. The authenticated command uses the same edit and supports Undo.

The quarter-pixel pixel-mask feather and the tested vector settings are covered. Wider Float32 feather averaging and additional blend modes remain under audit.

Both optimized Mac slices passed 962 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `29f05b1257806a8dc9a957ad3987ed49bac87f0d8d0dfa4040c172df1b5593e1`.

**Development progress.** 25d 11h 6m 18s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-971) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_971.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 970 — Match six more RGB32 folder-mask feather radii

Photato matches Photoshop’s measured RGB32 vector-mask feathering at six additional radii.

Pass Through folders share the measured Float32 filter between live rendering and Rasterize Vector Mask. The 288 new PSD and PSB comparisons match stored mask words and bounds, editable vector data, and merged colour and alpha. The tests cover fractional rectangles, one-pixel impulses, an inverted hole and other owned outlines at 0.125, 0.375, 0.75, 1.5, 1.75 and 2 px. The authenticated command and Undo share the native transaction.

Wider area-window feathering, other mask combinations and broader blend coverage remain under audit.

Both optimized Mac slices passed 960 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `43802cc4ac49e0a54bf8e9ea9e1ea5894c97fa497ff83a21d7ea21b91547e780`.

**Development progress.** 25d 10h 49m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-970) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_970.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 969 — Match short RGB32 folder-vector feathering

Photato matches Photoshop’s measured short vector-mask feather settings on RGB32 Pass Through folders.

The canvas and Rasterize Vector Mask share the measured Float32 filter and preserve the correct mask bounds. All 192 PSD and PSB comparisons match stored mask samples, editable path bytes, and merged colour and alpha before and after rasterization. The captures span four radii from 0.25 to 1.25 px and use six owned outlines, including a fractional rectangle and an inverted hole. The native and authenticated commands restore the same vector settings with Undo.

Wider RGB32 feather and other combinations of masks, transforms and blend modes remain under audit.

Both optimized Mac slices passed 958 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `269533465f7fddb9e00c5624ddf04a746ea7d23bc124aed6715fda335ee898c9`.

**Development progress.** 25d 10h 32m 49s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-969) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_969.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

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
