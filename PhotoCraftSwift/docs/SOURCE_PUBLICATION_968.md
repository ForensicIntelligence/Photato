# Match RGB16 Pass Through folder composites

Photato matches the measured 16-bit Pass Through folder composites, including partially transparent backdrops and nested groups.

The renderer rounds the before and after alpha contributions separately, then uses them to mix straight colour before matting. Aligned Normal child layers use the measured mask and opacity arithmetic. PSD and PSB match every merged component in 88 new group comparisons, 24 earlier gradient comparisons, and all 200 measured RGB16 Density and Feather profile comparisons. The authenticated rasterization command and Undo use the native transaction.

The comparisons cover measured Normal raster layers, Pass Through folders, and the recorded mask settings. Wider RGB32 feather, transformed child masks, and other blend combinations remain under audit.

Both optimized Mac slices passed 956 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `99a8cf4a442d342093adba3df1a47214fae3e4fa9e0553d9608ce4f13ba6c2d7`.

**Development progress.** 25d 10h 20m 59s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_968.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
