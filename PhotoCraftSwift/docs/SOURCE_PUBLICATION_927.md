# Keep pixel-mask bounds when rasterizing vector masks

Layer → Rasterize → Vector Mask preserves an existing pixel mask’s authored bounds when the full vector coverage is available. Reveal All and Hide All can also attach vector masks to a locked Background, converting it to Layer 0 in one Undo.

With full stored vector coverage, each PSD and PSB export matched all 2,016 mask samples, 3,901 editable layer pixels and 23,240 merged pixels. The standalone and Reveal All conversions also matched 28,541 mask samples, 7,802 editable pixels and 46,480 merged pixels per format.

Both architectures passed 878 selected tests. The signed Universal macOS 14+ download passed verification and offscreen launch on both architectures. SHA-256 acf0e11eb9d6a74d9061ea756c1bb8daaf88b8ceea659a6765307d9f01aa5aa7.

**Development progress.** 24d 22h 43m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Photoshop desktop confirmed Background conversion and restoration through Undo. The Photato API uses the same prepared commands for vector-mask creation and conversion. Build 926 was held after its Apple Silicon Workflow Guide sheet test failed on retry. Build 927 passed that check on both architectures.

A reopened PSD containing both masks can retain only cropped vector coverage. In that case 124 of 2,016 affected samples differed by one value. Fresh curved paths, additional mask settings and Actions recording still need verification.

[Qualification receipts](SOURCE_PUBLICATION_927.json) · [Adobe Rasterize Vector Mask](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
