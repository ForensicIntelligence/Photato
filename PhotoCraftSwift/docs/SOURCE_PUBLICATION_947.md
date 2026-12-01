# Recover three and four overlapping editable masks

Photato preserves saved RGB8 color and alpha in layered files with three or four overlapping editable masks.

Photoshop 27.2.0 saved two owned examples with translucent and opaque backdrops. Both Mac architectures matched all 23,240 merged RGB and alpha samples in each of 22 PSD and PSB comparisons. The comparisons include the editable files, individual mask rasterizations, and rasterizing every mask.

Rasterized editable masks differed by one byte at 26–39 samples per mask. Independent recomposition confirmed that both sets of editable values produce the same preview at all 88 and 133 affected positions. Exact editable mask values and extended group configurations still need verification.

Both optimized Mac slices passed 917 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d50d26c53c9f665ad728bbaf5c7472dd2bdad6d2567950bedf103ad84ea1ab07`.

**Development progress.** 25d 4h 28m 18s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_947.json) · [Adobe file format specification](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)
