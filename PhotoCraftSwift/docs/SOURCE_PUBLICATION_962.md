# Preserve inverted and compound rectangular folder masks

Photato preserves editable inverted and compound rectangular masks on RGB8 Pass Through folders.

The eight Photoshop references include a fractional inverted rectangle, an inverted rectangle crossing the canvas, a rectangular hole, disjoint islands, and masks paired with editable pixel coverage. Both optimized architectures matched 64 new PSD and PSB comparisons and 136 earlier disjoint-mask cases. The checks covered channel declarations, mask records and samples, and merged colour and alpha. The native and authenticated Rasterize Vector Mask paths also passed Undo checks.

The measured paths use straight rectangular components. Crossing components, curves, and deeper colour modes need separate coverage.

Both optimized Mac slices passed 943 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `8d670bca2214a4aa28aa6d923fd5bd6db6ae85ce32b876640dee23ed42f76c24`.

**Development progress.** 25d 8h 29m 7s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_962.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
