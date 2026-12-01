# Preserve editable masks at reduced folder opacity

Photato preserves editable masks in reduced-opacity Pass Through folders over opaque layers.

Both Mac architectures matched all 23,240 merged RGB pixels in each of 30 Photoshop PSD and PSB comparisons. The examples cover opacity at 33%, 57%, and 80%, with each of the three editable masks rasterized individually and together.

Rasterized editable masks differ by at most one byte per changed sample. The lowest exact result across the affected mask areas is 99.805%. This build verifies opaque backdrops. Transparent backdrops, additional group arrangements and exact editable coverage remain open in this checkpoint.

Both optimized Mac slices passed 922 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `2a6962ceb1a5cd287de528f28d6abbeb6d3a97a241076a3e91a56b7a6df7400f`.

**Development progress.** 25d 5h 17m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_951.json) · [Adobe vector mask documentation](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
