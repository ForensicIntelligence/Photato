# Keep selections in the early Shape Blur preview

The early Shape Blur preview respects rectangular and graded pixel selections.

Large aligned RGB raster layers show the selection before the full composite finishes. The viewport reads neighbouring source pixels for the filter halo and applies the same coverage as the committed edit. The new checks compare actual viewport and committed samples including a soft edge and alpha-locked pixels. Both optimized architectures again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

This build still requires a single opaque raster for the early preview. Transparent sources and multilayer previews are in later checkpoints. The earlier strict Photoshop triangle and trapezoid differences remain.

Both optimized Mac slices passed 972 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `d568a41fcc4e533a151eb693bcdb84eff94251c0048b0f8d0c687fbffed24ca1`.

**Development progress.** 25d 13h 0m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_977.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
