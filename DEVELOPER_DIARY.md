# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **985** · The 10 most recent entries, newest first.

## 2026-12-01 — Step 985 — Keep Dissolve fixed when panning the Shape Blur preview

Shape Blur now previews Dissolve at the same document coordinates used by Apply.

The preview keeps Dissolve samples fixed while panning. The overlapping viewport checks compare stored samples at all three RGB depths. The native dialog test checks two positions against Apply. Both optimized architectures matched all 12,590,081 editable RGB16 pixels in the separate Photoshop concave L case.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Photato’s Dissolve pattern matched 2,925 of 5,865 overlay pixels in the independent 50% opacity case. Feathered and vector masks, groups, and clipping use the completed composite in this build.

Both optimized Mac slices passed 985 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `4b2e4c90995c3369970836bfe7fd4e0da3faf55dcc70a582b53a99c68fc36f67`.

**Development progress.** 25d 15h 4m 49s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-985) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_985.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 984 — Preview Shape Blur with raster blend modes

Shape Blur now shows eligible flat raster stacks with additional layer blend modes in the early viewport.

The tests compared the 26 supported blend modes at all three RGB depths, with a mask and a moved foreground layer. A second check matched the viewport bytes against Apply on both dense and sparse canvases. Both optimized architectures matched all 12,590,081 editable RGB16 pixels in the separate Photoshop concave L case.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Dissolve, feathered and vector masks, groups, and clipping use the completed composite in this build.

Both optimized Mac slices passed 982 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `06b8e418a3381a6a30b276c4943a02d0a2fc16a28c2ec39f310ce69df850f63d`.

**Development progress.** 25d 14h 45m 41s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-984) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_984.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 983 — Match the Shape Blur preview for a single masked layer

The early Shape Blur preview now accounts for an editable pixel mask on a single large raster layer.

The viewport keeps the edited pixels and the mask separate. It uses full-layer opacity facts so a dark mask sample outside the viewport still selects the same compositing path as Apply. The AppKit check compared stored and displayed samples at all three RGB depths, including sparse 300,000 × 300,000 documents. Both optimized architectures also reproduced all 12,590,081 editable RGB16 pixels in the saved Photoshop concave L case.

The separate Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Feathered and vector masks, groups, clipping, and non-Normal modes use the completed composite in this build.

Both optimized Mac slices passed 980 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `b17333b8473c048ca958fca133321ded2adc8771d3d5eceb768f0b30ea971ae0`.

**Development progress.** 25d 14h 27m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-983) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_983.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 982 — Preview RGB32 pixel masks during Shape Blur

Shape Blur now shows editable pixel masks in the early viewport for eligible large RGB32 Normal stacks.

The preview preserves the mask characteristics and full-layer alpha facts used for compositing. A single nonwhite mask sample outside the viewport can affect the visible result. The new comparisons checked stored and displayed samples for dense and sparse documents against the finished Photato composite. Both optimized architectures also matched the saved Photoshop concave L case across all 12,590,081 editable RGB16 pixels.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Dissolve still differs in the independent 50% opacity comparison. Feathered and vector masks, groups, clipping, and non-Normal modes use the completed composite in this build.

Both optimized Mac slices passed 979 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `b5d02e564a406f55cf23a52531dea3309759c5616015df612edfb438ee158b88`.

**Development progress.** 25d 14h 21m 1s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-982) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_982.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 981 — Keep editable pixel masks in the early Shape Blur preview

Shape Blur now shows editable pixel masks in the early viewport for eligible large RGB8 and RGB16 raster stacks.

The viewport samples canvas-aligned pixel masks before the complete composite finishes. Mask density, inversion, and linked or unlinked placement remain in effect, and the edit leaves the masks attached. Both optimized architectures exactly matched the 12,590,081 editable pixels in the saved Photoshop concave L case.

The radius-nine RGB16 trapezoid still matches 57 of 303 affected pixels exactly. A separate Photoshop Dissolve comparison also found a difference in the pattern at 50% opacity. RGB32 masks, feathered or vector masks, groups, clipping, and non-Normal blend modes continue to use the completed composite in this build.

Both optimized Mac slices passed 978 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `1accf3d6fb957aa12ee7b88aef693056c0701a16f963c4ecbd4787bcbe6721b0`.

**Development progress.** 25d 13h 53m 35s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-981) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_981.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 980 — Preview Shape Blur inside a flat Normal raster stack

Shape Blur now previews the selected layer together with the layers above and below it in eligible flat Normal stacks.

The preview respects each layer’s opacity and the active selection. It evaluates the visible region while the complete composite runs. The RGB32 path retains the full-document opacity facts that can affect visible samples. Both optimized architectures exactly matched the 12,590,081 editable pixels in the saved Photoshop concave L case.

An independent Photoshop RGB16 trapezoid at radius 9 matched 57 of 303 affected pixels on both architectures, with a maximum difference of eight stored sample units. This case remains below the output threshold. Masked, grouped and clipped layers and non-Normal blend modes still use the completed composite in this build.

Both optimized Mac slices passed 977 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `835af88b67388a2cfd93b81cee615746b7474d81c8dac66ecaea6d63ff10fb45`.

**Development progress.** 25d 13h 43m 8s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-980) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_980.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 979 — Skip unrelated tile rows in the Shape Blur preview

Shape Blur now skips stored tile rows that cannot contribute to the visible preview.

The viewport begins reading at the first source row needed for the filter halo and keeps the full horizontal runs. In the recorded Debug probe, a 96 × 75 crop below 147,744 unrelated tiles fell from 1.1624 to 0.1016 seconds at the median of three runs. The four probe configurations produced the same RGBA checksum. Both optimized architectures again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

The filter command and viewport fields retain their existing API contract. The timing belongs to one sparse fixture. The saved Adobe triangle and trapezoid comparisons still differ.

Both optimized Mac slices passed 975 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `cd938677343415b098666c62547081241ffea89910ed81321b4de7645649412e`.

**Development progress.** 25d 13h 33m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-979) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_979.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 978 — Show the early Shape Blur preview on transparent layers

See the early Shape Blur preview on transparent layers.

Large aligned Normal RGB raster layers can show the filtered viewport while the full composite runs. The preview includes pixel transparency and layer opacity and preserves the existing selection and transparency-lock behaviour. The RGB16 case with a nearly opaque offscreen pixel waits for the full composite when that pixel could change the visible samples. Both optimized architectures again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

This early preview supports a single aligned Normal raster. Layer stacks and pixel masks are in later checkpoints. The saved Adobe triangle and trapezoid comparisons still differ. A Smart Object test was rerun with an isolated home after it reached the shared authorization registry limit.

Both optimized Mac slices passed 974 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `340a6185e0fad63ee92a864b1024039ebf578c599e073df49d70d62d2a067a1c`.

**Development progress.** 25d 13h 24m 9s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-978) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_978.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 977 — Keep selections in the early Shape Blur preview

The early Shape Blur preview respects rectangular and graded pixel selections.

Large aligned RGB raster layers show the selection before the full composite finishes. The viewport reads neighbouring source pixels for the filter halo and applies the same coverage as the committed edit. The new checks compare actual viewport and committed samples including a soft edge and alpha-locked pixels. Both optimized architectures again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

This build still requires a single opaque raster for the early preview. Transparent sources and multilayer previews are in later checkpoints. The earlier strict Photoshop triangle and trapezoid differences remain.

Both optimized Mac slices passed 972 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `d568a41fcc4e533a151eb693bcdb84eff94251c0048b0f8d0c687fbffed24ca1`.

**Development progress.** 25d 13h 0m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-977) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_977.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 976 — Show visible Shape Blur pixels before the full composite

Large Shape Blur can show the visible pixels before it finishes the full composite.

On supported single opaque raster layers, the viewport renders the same source pixels and filter halo as the committed edit. The overview continues to render in the background. The authenticated workspace state reports whether the visible samples came from the early region or the finished composite. Both optimized Mac slices again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

Selections, transparent sources and ordinary raster stacks are covered by later checkpoints in qualification. The strict triangle and trapezoid comparisons still differ.

Both optimized Mac slices passed 970 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `217985cca2d047b711681cae105cf49222d03cf1fce68ac7158fc84b286d9627`.

**Development progress.** 25d 12h 44m 42s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-976) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_976.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
