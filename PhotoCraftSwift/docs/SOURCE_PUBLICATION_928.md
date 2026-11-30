# Preserve the bounds of masks made from selections

Reveal Selection and Hide Selection create paintable pixel masks in the selection’s document-space bounds. Photato’s authenticated API exposes the five native layer-mask creation commands with shared Undo and targeting.

The matched Photoshop workflow created a 56 × 36 pixel mask, rasterized the existing vector mask, and exported PSD and PSB. Each format matched 2,016 stored mask values, 3,901 editable layer pixels and 23,240 merged pixels.

Both architectures passed 882 selected tests. The signed Universal macOS 14+ download passed verification and offscreen launch on both architectures. SHA-256 062126ab044a61e6099113df735b2c7c0ca1643c08b7e6eccdd8f4e65b95692c.

**Development progress.** 24d 23h 0m 15s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

A simple rectangular mask uses constant storage up to 300,000 × 300,000 pixels. Soft masks transfer only the selected region, and painting outside a new mask preserves its earlier coverage.

The Photoshop comparison covers Reveal Selection. The exported representation of Hide Selection still needs a separate reference. Reopening the older mixed-mask Adobe source still leaves 124 one-value differences in the affected coverage.

[Qualification receipts](SOURCE_PUBLICATION_928.json) · [Adobe Rasterize Vector Mask](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
