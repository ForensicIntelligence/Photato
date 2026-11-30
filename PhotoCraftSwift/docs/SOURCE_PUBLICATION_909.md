# Keep close Free Transform previews sharp on large canvases

Free Transform now draws the visible region of eligible large RGB raster documents when zoomed in. Pan, zoom and window resizing update the view while the original pixels remain available for the final commit.

The native test moved a raster stamp on a 300,000 × 300,000 canvas and matched the committed display after changes to pan, zoom and viewport size. A separate test compared 36,540 displayed pixels across axis scaling, affine rotation, perspective and three interpolators. Five retained Photoshop desktop scale comparisons also reproduced all 27,385 editable RGBA pixels and layer bounds on both architectures.

Both architectures passed 847 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 d883e65458ce56fcf166418cc943f5e79de4ae81d7d0ad995ee448d04dbe8eaa.

**Development progress.** 24d 17h 14m 54s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The reduced whole-document preview could lose small marks at high zoom. The regional preview retains the global sampling phase. For a rectangular Free Transform, the solver reads the affine coefficients directly from the edges. This preserves exact whole-pixel translation on long layers and prevents an unintended resample. The grouped XCTest process faulted across native and HTTP fixtures. Each method subsequently passed in its own process on both architectures.

The close preview covers eligible ordinary unmasked RGB raster layers. Masked layers, Smart Objects, layer effects and other targets still need regional coverage in this build. Physical frame pacing and independent Photoshop checks for the new live preview remain open.

[Qualification receipts](SOURCE_PUBLICATION_909.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
