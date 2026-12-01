# Preserve live density and feather on folder masks

Photato preserves live pixel-mask density and 2.5 px feather on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample in 40 Photoshop comparisons. The saved folder-mask samples, density, feather metadata and 80 group-end records matched too.

The tests covered density at 33% and 67% and live feather at 2.5 px. The lowest affected-area result for child-mask rasterization was 99.824%, with differences of one byte. Other live feather radii still need independent comparisons.

Both optimized Mac slices passed 931 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ef51cf487fc29e6f06a5431e86947c2824c4439495702ff100e5d9f7dffd3d98`.

**Development progress.** 25d 6h 55m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_956.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
