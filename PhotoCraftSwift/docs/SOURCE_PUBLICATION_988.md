# Preview Shape Blur through editable vector masks

Shape Blur now includes editable vector masks on eligible layers and groups in its early preview.

The preview keeps the vector mask in document coordinates with its density, feather, and paired pixel mask. A separate viewport check matched all 3,072 pixels against Photato Apply while retaining the editable mask.

The Photoshop radius-nine trapezoid with an editable vector mask matched 57 of the 303 changed editable pixels. The separate large concave L case still matched all 12,590,081 RGB16 pixels on both optimized slices.

Both optimized Mac slices passed 994 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `f0b3c658e00214a24a8cb99f44d65431308b1c49d6e51a8b28f0c9dc304c668a`.

**Development progress.** 25d 16h 23m 32s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_988.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
