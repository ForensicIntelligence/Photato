# Match fractional rectangular vector masks

Photato reproduces the measured subpixel coverage for fractional rectangular masks on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample and all tested folder-mask records and bytes in 32 PSD and PSB comparisons. The tests cover reopening Photoshop files and regenerating the coverage from the editable paths, before and after rasterization.

The tests cover fractional rectangles, combined pixel and vector masks, and live settings on either or both masks. Slanted and curved contours still show antialiasing differences in the independent audit.

Both optimized Mac slices passed 939 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `9174004181fd0b69188e21f74e11348f73453d80273825fac53e4148da39d17e`.

**Development progress.** 25d 7h 53m 1s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_960.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
