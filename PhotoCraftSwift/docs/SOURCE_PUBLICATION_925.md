# Preserve Photoshop vector-mask coverage through editable saves

Photato keeps the raster coverage saved with an editable Photoshop vector mask. The mask path stays editable. Whole-pixel moves carry the saved coverage with the path, and geometry changes regenerate the coverage.

Four Photoshop RGB8 captures matched in PSD and PSB on both architectures. Each format matched all 17,762 editable raster pixels, 14,013 stored mask samples and 92,960 merged pixels. A separate reopen and nudge matched the vector path, stored mask and all 23,240 merged pixels in each format.

Both architectures passed 873 selected tests. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 cfe5a31239a2fe33b4d3b359ce5840d591b3e92eb78da737b9f7d11231e24991.

**Development progress.** 24d 21h 38m 9s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The RGB8 comparison uses Photoshop’s saved coverage, four stages for 2.5-pixel Feather and rounded Density before multiplying by layer alpha. Native archive 121 preserves the optional coverage plane alongside the existing vector path. The document transfer API uses the same import and export.

Fresh vector masks still show small raster differences on curved paths. Photoshop’s ongoing edit session and fresh reopen also saved one vertical fixed-point coordinate unit apart in the nudge comparison.

[Qualification receipts](SOURCE_PUBLICATION_925.json) · [Adobe Photoshop file format specification](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)
