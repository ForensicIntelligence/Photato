# Match the tested folder-mask feather range

Photato matches the tested live pixel-mask feather settings from 0.5 px through 120 px on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample in 80 Photoshop comparisons. The saved folder-mask samples and settings matched, along with 160 group-end records.

The eight tested feather values were 0.5, 1.25, 3, 3.5, 7, 11, 80 and 120 px. Three cases also reduced density to 67%. The lowest affected-area result for child-mask rasterization was 99.800%, with differences of one byte. Other fractional settings and non-aligned masks use the existing fallback.

Both optimized Mac slices passed 933 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `56f53ce155b3a32a892840111d8cffaf1167483bf755382b8cf746b457989d27`.

**Development progress.** 25d 7h 5m 27s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_957.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
