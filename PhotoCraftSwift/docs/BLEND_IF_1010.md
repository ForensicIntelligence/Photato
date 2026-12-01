# RGB32 Blend If reference checks

December 1, 2026

Build 1010 uses Photoshop’s observed Normal raster compositing order for active RGB32 blending ranges. This Layer applies the source tone range after calculating effective opacity. When Underlying Layer is active, the source range and fill form an intermediate composite. Actual layer opacity and the backdrop range weight the intermediate against the existing backdrop. The renderer preserves the alpha summation order and uses the full base raster when a viewport needs to determine whether the document has an opaque backdrop.

Photoshop 27.2.0 saved the 27 fixtures and their Stamp Visible layers on Apple Silicon. Together the three matrices cover Gray, Red and Green ranges, whole-layer opacity, fill opacity, clear and translucent regions, and an opaque backdrop. Every tested alpha word and every RGB word at nonzero alpha matched across 110,592 pixel positions in the Apple Silicon and Intel Debug renderers. Regional and sparse paths passed the same checks. Nine files with both ranges active retained their editable ranges and rendered samples through PSB and matched Photoshop’s decoded PSD composite planes.

For source-only ranges, Photoshop rounds the product of opacity and fill on the 8-bit grid before applying the range. The two-range path keeps fill and opacity separate. At zero source alpha inside a raster, the underlying interpolation can still change the result by a rounding bit. The renderer distinguishes those samples from areas outside the raster.

The captured samples cover Normal raster layers. RGB32 adjustments, layer effects, clipping, other blend modes, and the full range of color and transform cases require further Adobe comparisons.

The first package attempt stopped before creating a binary bundle because its wrapper still expected build 1009’s input count and commit. The second attempt checked the 10,435 pinned inputs, reused the completed optimized runs, and verified the signed Universal bundle.
