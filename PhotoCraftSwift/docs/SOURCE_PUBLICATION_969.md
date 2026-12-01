# Match short RGB32 folder-vector feathering

Photato matches Photoshop’s measured short vector-mask feather settings on RGB32 Pass Through folders.

The canvas and Rasterize Vector Mask share the measured Float32 filter and preserve the correct mask bounds. All 192 PSD and PSB comparisons match stored mask samples, editable path bytes, and merged colour and alpha before and after rasterization. The captures span four radii from 0.25 to 1.25 px and use six owned outlines, including a fractional rectangle and an inverted hole. The native and authenticated commands restore the same vector settings with Undo.

Wider RGB32 feather and other combinations of masks, transforms and blend modes remain under audit.

Both optimized Mac slices passed 958 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `269533465f7fddb9e00c5624ddf04a746ea7d23bc124aed6715fda335ee898c9`.

**Development progress.** 25d 10h 32m 49s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_969.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
