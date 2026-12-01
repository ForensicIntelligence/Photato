# Preserve observable coverage on clipped RGB32 masks

Clipped and partly transparent RGB32 pixel layers can keep the vector-mask samples visible in the saved Photoshop composite. The editable path supplies coverage at missing positions. The native format marks that distinction.

Both optimized architectures matched all 215,424 reference pixels across twelve Photoshop documents on opening and after rasterizing. Independent reads confirmed all 861,696 pixels in 48 editable or rasterized PSD and PSB exports.

The two partial-coverage references leave 840 samples beyond the canvas and 27 hidden by transparent source pixels. Those positions use the editable path. The existing APIs negotiate native archive version 126 for this coverage.

Both Mac architectures passed 1,004 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `75ae3968e17c9619771a5706755fa3aa6725d58eec063ea1ecab8764ce272873`.

**Development progress.** 25d 18h 53m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_996.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
