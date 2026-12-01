# Run Shape Blur on paged RGB documents

Shape Blur now runs on paged RGB documents.

The independent Photoshop 27.2.0 comparison matched all 12,590,081 editable RGB16 pixels on each optimized Mac slice, including the 103 changed pixels. The source was an owned 4,097 × 3,073 opaque impulse with a five-pixel concave L. The native filter and authenticated API were also tested on a sparse 300,000 × 300,000 canvas. The tests cover a raster layer, an editable Smart Filter, Undo and a soft selection.

The large-document sheet currently displays a reduced overview. Pixel-scale viewport navigation is being qualified separately. The earlier strict triangle and trapezoid differences remain, and fully populated maximum-size layers still need throughput tests.

Both optimized Mac slices passed 966 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `bd455f2750edf269a3688690413dfb85d7bb577de813d7e8f1e4fb5b8d4fe71f`.

**Development progress.** 25d 11h 42m 54s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_973.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
