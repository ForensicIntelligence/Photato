# Match 2.5-pixel Feather on aligned RGB8 masks

The RGB8 renderer now uses the measured four-pass response at 2.5 pixels of Feather on aligned layer masks. The layer mask stays editable, with its own bounds, Feather and Density.

The saved PSD matched all 23,240 merged pixels in the owned Photoshop reference, including every one of the 1,332 affected pixels. Both optimized Mac architectures reproduced the result.

Both architectures passed 870 selected tests. The output audit records 122 passes and 35 cases below the threshold. The signed Universal macOS 14+ package passed signature verification and offscreen launch on both architectures. SHA-256 755318ee5ac211a4e23a5ee1133b3844ec2a31abb36499c8082638173de51e9e.

**Development progress.** 24d 21h 6m 33s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The four square passes have widths 5, 5, 5 and 3, with byte rounding after each. The earlier build matched the editable raster and stored mask but differed in 819 merged pixels. A separate decoder verified the corrected output.

Other fractional Feather settings and projected masks need separate comparisons. The vector-mask previews still differ.

[Qualification receipts](SOURCE_PUBLICATION_923.json) · [Adobe Transform Warp](https://helpx.adobe.com/photoshop/desktop/effects-filters/artistic-stylize-filters/reshape-and-distort-images-with-transform-warp.html)
