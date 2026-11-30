# Match reopened Photoshop selection mask rasterization

Reopened Reveal Selection and Hide Selection PSDs keep both editable masks. Rasterize Vector Mask now matches the saved Photoshop mask for both owned references.

Both stored mask channels, the editable layer pixels, the flattened image and merged alpha match in PSD and PSB. The rasterized Hide Selection case matches all 23,240 mask samples and stores the mask at the canvas origin. Native archive 124 preserves the required coverage.

Both optimized Mac slices passed 901 selected tests. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `0e868f1dfe6c23a95480eeb85f4ca688c0cbf0ba38a9f07aa70c49ac8618a201`.

**Development progress.** 25d 0h 48m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The references use a single opaque raster in RGB8. Overlapping layers and additional color modes, opacity settings and path structures still need qualification. The earlier audit results remain attached to build 931 pending current-build comparisons.

[Qualification receipt](SOURCE_PUBLICATION_934.json) · [Adobe vector mask guide](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
