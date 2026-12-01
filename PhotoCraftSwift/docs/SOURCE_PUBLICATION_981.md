# Keep editable pixel masks in the early Shape Blur preview

Shape Blur now shows editable pixel masks in the early viewport for eligible large RGB8 and RGB16 raster stacks.

The viewport samples canvas-aligned pixel masks before the complete composite finishes. Mask density, inversion, and linked or unlinked placement remain in effect, and the edit leaves the masks attached. Both optimized architectures exactly matched the 12,590,081 editable pixels in the saved Photoshop concave L case.

The radius-nine RGB16 trapezoid still matches 57 of 303 affected pixels exactly. A separate Photoshop Dissolve comparison also found a difference in the pattern at 50% opacity. RGB32 masks, feathered or vector masks, groups, clipping, and non-Normal blend modes continue to use the completed composite in this build.

Both optimized Mac slices passed 978 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `1accf3d6fb957aa12ee7b88aef693056c0701a16f963c4ecbd4787bcbe6721b0`.

**Development progress.** 25d 13h 53m 35s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_981.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
