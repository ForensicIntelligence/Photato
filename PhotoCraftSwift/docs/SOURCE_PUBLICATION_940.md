# Read mask coverage from ZIP-compressed Photoshop previews

Photato now recovers editable vector mask coverage from Raw, PackBits, ZIP and predicted ZIP merged previews in eligible layered RGB8 files.

The four-layer Photoshop reference matched all 23,240 merged RGB pixels and alpha samples in PSD and PSB, before and after rasterizing the center vector mask. The ZIP tests recoded the saved Photoshop preview and retained the same original samples.

The rasterized editable mask differs by one byte at 15 samples. More than one original mask value can reproduce the saved color and alpha at those positions. Other stack structures, mask settings and color modes still need qualification.

Both optimized Mac slices passed 906 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `447aa1f6371871f14cf8ee5a70c068847cb5dd47abad0c1b7d74c64a9da601f5`.

**Development progress.** 25d 2h 32m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_940.json) · [Adobe file format specification](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)
