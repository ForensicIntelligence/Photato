# Run Blur More on large documents

Blur More now applies to large RGB layers and editable Smart Filters. The renderer reads a one-pixel border around each patch, so it keeps the same samples across tile boundaries. Rectangular selections use the same calculation and preserve the source outside the selection.

Two 4,097 × 3,073 Photoshop PSDs matched all 12,590,081 stored pixels each, including the opaque and translucent cases. The two selected-area comparisons use the full Photoshop result inside the rectangle and the original outside. Both optimized architectures also passed native and HTTP tests for 300,000 × 300,000 sparse raster layers and Smart Objects.

The Xcode Debug app built and passed the focused core tests. All 768 selected optimized tests passed on Apple Silicon and translated Intel. Both slices separately replayed the large Photoshop examples and the smaller Blur More references. The Universal macOS 14+ ZIP passed signature, extraction and both offscreen launch checks. SHA-256 `47368b8eee20f72083a377bfeab5f1367c3281b5ef7fd536499bd53721b46132`.

**Development progress.** 24d 12h 43m 26s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Dense full-size capacity, transformed layer bounds beyond the document dimension limit, and whole-file equality need further qualification.

[Qualification receipts](SOURCE_PUBLICATION_903.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
