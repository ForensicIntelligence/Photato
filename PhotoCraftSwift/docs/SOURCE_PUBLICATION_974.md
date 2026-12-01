# Skip redundant full-coverage Shape Blur blending

Shape Blur skips redundant blending when the entire raster is selected.

The optimized Apple Silicon and Intel slices again matched all 12,590,081 editable RGB16 pixels against the owned 4,097 × 3,073 Photoshop 27.2.0 capture, including the 103 changed pixels. The result has the same RGBA SHA-256 as build 973. A new regression test checks opaque and transparent inputs with transparency locked, including hidden RGB.

The earlier strict triangle and trapezoid differences remain. The actual-pixel preview and selection-aware preview are separate checkpoints in qualification.

Both optimized Mac slices passed 967 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `de831e5b5da76414e2ea3a7d3044b2696afb1fe3342a2e972508ae50aadeebed`.

**Development progress.** 25d 12h 2m 26s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_974.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
