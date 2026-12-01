# Preserve editable overlapping rectangular folder masks

Photato preserves editable folder masks when rectangular vector components overlap or white-exterior pixel masks share the same folder.

The 10 overlapping-path references include Add, Subtract, Intersect, Exclude, inverted paths and empty intersections. The 11 white-exterior references cover separate editable raster mask channels, transparent artwork and live density and feather. The canvas, native archive and authenticated Rasterize Vector Mask command share the implementation, including Undo.

This evidence covers straight rectangular RGB8 mask components. Curves, transformed masks and other colour depths have separate open comparisons.

Both optimized Mac slices passed 947 selected checks and 368 independent PSD and PSB comparisons each, including exact merged colour and alpha. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `34c663dcb6b739de973b2779fd0e9089e28510618686040d47d0c716e31c8dfc`.

**Development progress.** 25d 8h 56m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_964.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
