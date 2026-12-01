# Preserve editable deep RGB folder masks

Photato preserves editable vector-mask coverage in supported 16- and 32-bit RGB Pass Through folders.

The renderer uses the matching working-grid conversion for each RGB depth. PSD and PSB retain the vector path and mask-channel declarations, and Rasterize Vector Mask keeps the proper raster-mask bounds. Native editing and the authenticated Photato API share the transaction and Undo. The optimized builds matched all 432 earlier RGB8 comparisons, and matched all merged Float32 words in the 16 unfeathered RGB32 comparisons.

Across 48 high-bit-depth comparisons, all mask records and vector path bytes matched. The stored mask samples matched or were absent as expected in 40 cases. The RGB16 stack composite and live feathering still differ from Photoshop in the remaining cases.

Both optimized Mac slices passed 951 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `e35cde086350360591ed8303d619f137af07d22b1fa3d738b1c806149dc1885c`.

**Development progress.** 25d 9h 26m 43s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_966.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
