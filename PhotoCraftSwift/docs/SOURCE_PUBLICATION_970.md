# Match six more RGB32 folder-mask feather radii

Photato matches Photoshop’s measured RGB32 vector-mask feathering at six additional radii.

Pass Through folders share the measured Float32 filter between live rendering and Rasterize Vector Mask. The 288 new PSD and PSB comparisons match stored mask words and bounds, editable vector data, and merged colour and alpha. The tests cover fractional rectangles, one-pixel impulses, an inverted hole and other owned outlines at 0.125, 0.375, 0.75, 1.5, 1.75 and 2 px. The authenticated command and Undo share the native transaction.

Wider area-window feathering, other mask combinations and broader blend coverage remain under audit.

Both optimized Mac slices passed 960 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `43802cc4ac49e0a54bf8e9ea9e1ea5894c97fa497ff83a21d7ea21b91547e780`.

**Development progress.** 25d 10h 49m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_970.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
