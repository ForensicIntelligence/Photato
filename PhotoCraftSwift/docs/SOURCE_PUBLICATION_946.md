# Recover paired masks over translucent backdrops

Photato preserves the saved RGB8 color and alpha when two editable masks overlap over transparent or translucent content.

Three owned Photoshop references cover a hidden underlay, a grid with varying opacity, and a grid that is opaque on half the canvas. All 23,240 merged RGB pixels and alpha samples match in each of 24 PSD and PSB comparisons, including when either mask or both masks are rasterized.

The rasterized lower masks differ by one byte at 33–36 samples per reference. The upper masks differ by one byte at 27–28 samples. Enumerating compatible coverage values confirms that both editable pairs produce the same saved color and alpha at the differing positions. Exact editable mask bytes and larger stacks require further checks.

Both optimized Mac slices passed 915 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `4efecc939ca4a4c238be82e0160315617361fea2cc552a09b21e80a741d46f36`.

**Development progress.** 25d 4h 9m 37s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_946.json) · [Adobe file format specification](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)
