# Keep Dissolve fixed when panning the Shape Blur preview

Shape Blur now previews Dissolve at the same document coordinates used by Apply.

The preview keeps Dissolve samples fixed while panning. The overlapping viewport checks compare stored samples at all three RGB depths. The native dialog test checks two positions against Apply. Both optimized architectures matched all 12,590,081 editable RGB16 pixels in the separate Photoshop concave L case.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Photato’s Dissolve pattern matched 2,925 of 5,865 overlay pixels in the independent 50% opacity case. Feathered and vector masks, groups, and clipping use the completed composite in this build.

Both optimized Mac slices passed 985 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `4b2e4c90995c3369970836bfe7fd4e0da3faf55dcc70a582b53a99c68fc36f67`.

**Development progress.** 25d 15h 4m 49s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_985.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
