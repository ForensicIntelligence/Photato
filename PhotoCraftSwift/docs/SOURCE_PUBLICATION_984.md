# Preview Shape Blur with raster blend modes

Shape Blur now shows eligible flat raster stacks with additional layer blend modes in the early viewport.

The tests compared the 26 supported blend modes at all three RGB depths, with a mask and a moved foreground layer. A second check matched the viewport bytes against Apply on both dense and sparse canvases. Both optimized architectures matched all 12,590,081 editable RGB16 pixels in the separate Photoshop concave L case.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Dissolve, feathered and vector masks, groups, and clipping use the completed composite in this build.

Both optimized Mac slices passed 982 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `06b8e418a3381a6a30b276c4943a02d0a2fc16a28c2ec39f310ce69df850f63d`.

**Development progress.** 25d 14h 45m 41s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_984.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
