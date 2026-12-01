# Skip unrelated tile rows in the Shape Blur preview

Shape Blur now skips stored tile rows that cannot contribute to the visible preview.

The viewport begins reading at the first source row needed for the filter halo and keeps the full horizontal runs. In the recorded Debug probe, a 96 × 75 crop below 147,744 unrelated tiles fell from 1.1624 to 0.1016 seconds at the median of three runs. The four probe configurations produced the same RGBA checksum. Both optimized architectures again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

The filter command and viewport fields retain their existing API contract. The timing belongs to one sparse fixture. The saved Adobe triangle and trapezoid comparisons still differ.

Both optimized Mac slices passed 975 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `cd938677343415b098666c62547081241ffea89910ed81321b4de7645649412e`.

**Development progress.** 25d 13h 33m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_979.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
