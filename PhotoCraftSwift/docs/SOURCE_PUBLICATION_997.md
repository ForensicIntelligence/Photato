# Keep RGB32 vector masks on separate layers

Photato keeps the saved coverage of curved RGB32 vector masks on multiple eligible Normal raster layers when their footprints are separate. The paths remain editable, including when the layers run off the canvas.

Each optimized architecture matched all 140,400 pixels across four Photoshop references after opening and after rasterizing the masks. All 34,720 observed mask samples matched. Independent readers verified another 561,600 merged pixels across 16 PSD and PSB exports.

The overlapping-layer control matched 34,463 of 35,100 pixels. Coverage that the preview leaves unobservable still uses the editable path.

Both Mac architectures passed 1,005 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `e1f814d030116b00803876bae2f2101b86d8272a0c035a87e82d88c361cc56e4`.

**Development progress.** 25d 19h 16m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_997.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
