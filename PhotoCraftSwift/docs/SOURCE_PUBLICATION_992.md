# Generate coverage from straight RGB32 vector paths

Photato now generates Float32 coverage for editable straight-sided vector masks on RGB32 raster layers when the document lacks a saved coverage plane.

The nine straight-path Photoshop holdouts improved from 88,115 to 89,876 exact RGBA pixels out of 90,000. Both architectures reproduced the result in the live compositor and in independently decoded PSD and PSB exports. The axis-aligned rectangle matched every pixel.

At the mask edge, 2,091 of 2,215 relevant pixels matched. Two 300,000 × 300,000 viewport checks matched across their 1,911 overlapping pixels. The 64 × 64 viewport used 256 KiB. Six curved-path references retained their previous output, with 58,263 of 60,000 exact pixels. Exact coverage for authored curves and residual straight-edge samples remains open.

Both Mac architectures passed 999 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `550d91bb8677a326d19e562a961fa50288f195b7773147aa55e6f995901a88bd`.

**Development progress.** 25d 17h 32m 47s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_992.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
