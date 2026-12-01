# Preserve RGB32 folder mask settings when rasterizing

Photato preserves live pixel-mask settings when rasterizing RGB32 folder vector masks.

Six vector Density settings and ten combinations with Reveal and Hide pixel masks matched Photoshop 27.2.0. The 128 additional PSD and PSB comparisons matched the stored mask samples, editable path data, signed mask bounds and merged RGB and alpha. The cases include imported coverage and regenerated coverage, before and after rasterizing. The authenticated command uses the same edit and supports Undo.

The quarter-pixel pixel-mask feather and the tested vector settings are covered. Wider Float32 feather averaging and additional blend modes remain under audit.

Both optimized Mac slices passed 962 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `29f05b1257806a8dc9a957ad3987ed49bac87f0d8d0dfa4040c172df1b5593e1`.

**Development progress.** 25d 11h 6m 18s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_971.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
