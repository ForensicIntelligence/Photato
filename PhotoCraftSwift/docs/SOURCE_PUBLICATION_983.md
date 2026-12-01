# Match the Shape Blur preview for a single masked layer

The early Shape Blur preview now accounts for an editable pixel mask on a single large raster layer.

The viewport keeps the edited pixels and the mask separate. It uses full-layer opacity facts so a dark mask sample outside the viewport still selects the same compositing path as Apply. The AppKit check compared stored and displayed samples at all three RGB depths, including sparse 300,000 × 300,000 documents. Both optimized architectures also reproduced all 12,590,081 editable RGB16 pixels in the saved Photoshop concave L case.

The separate Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Feathered and vector masks, groups, clipping, and non-Normal modes use the completed composite in this build.

Both optimized Mac slices passed 980 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `b17333b8473c048ca958fca133321ded2adc8771d3d5eceb768f0b30ea971ae0`.

**Development progress.** 25d 14h 27m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_983.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
