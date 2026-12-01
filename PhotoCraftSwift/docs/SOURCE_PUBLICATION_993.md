# Keep RGB32 vector density when rasterizing

Rasterize Vector Mask now keeps reduced density and feather coverage across placed RGB32 raster layers, including pixels outside the canvas.

Both optimized architectures matched 179,631 of 180,000 RGBA pixels across 18 Photoshop cases. Twelve matched every pixel. Independent PSD and PSB checks reproduced the same counts. The outside-canvas rectangle with 12.25 px of feather reached 9,999 of 10,000 exact pixels.

An authored feathered mask on a 300,000 × 300,000 canvas retained all 7,717 compared viewport pixels and used 1,152 bytes of allocated mask sample storage. The curved cutout without saved coverage matched 9,643 of 10,000 pixels. Exact authored curves remain open.

Both Mac architectures passed 1,000 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `3510d5fa14a4bb830bc50e17efdcd465253d4d523d60709b6d04ed19b616930f`.

**Development progress.** 25d 17h 51m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_993.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
