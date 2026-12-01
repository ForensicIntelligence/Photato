# Keep saved curved RGB32 masks editable

Photato now retains the curved RGB32 vector-mask samples that an eligible Photoshop PSD or PSB saved in its real merged preview. The vector path remains editable.

Both optimized architectures matched all 270,000 RGBA pixels from 27 Photoshop documents on opening and after rasterization. Independent readers confirmed all 108 editable and rasterized PSD and PSB exports. A separate Photoshop-authored PSB matched 10,000 of 10,000 pixels.

The source case requires one opaque Normal raster and a real merged alpha plane. The geometry check rejects contradictory saved alpha. Exact coverage for newly authored or changed curves remains open.

Both Mac architectures passed 1,001 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `6a74412015cc9b9367624b8cadadaffd3463bf1c748cb55cee8987bc9763fc7b`.

**Development progress.** 25d 18h 11m 36s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_994.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
