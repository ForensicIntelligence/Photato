# Retain vector-only coverage in neighboring layers

Photato preserves the merged color when editable masks sit next to a vector-only mask in an RGB8 layer stack.

Photoshop 27.2.0 saved three owned examples with the vector-only layer below, between, or above the editable masks. Both Mac architectures matched all 23,240 merged RGB pixels in each of 24 PSD and PSB comparisons. The vector-only neighbor kept its saved coverage while each target was rasterized alone and with the other targets.

Rasterized target masks differed by one byte at 28–40 samples per mask. The comparisons verify the visible output and the unchanged vector-only layer. Exact rasterized samples and other layer geometries still need verification.

Both optimized Mac slices passed 918 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `b806b492287a73dc60e8608470424ef5002a4b36e4459385cacd38d075220e7e`.

**Development progress.** 25d 4h 44m 59s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_948.json) · [Adobe vector mask documentation](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
