# Match masked RGB8 Normal layer composition

Normal RGB8 raster stacks with eligible editable masks use the integer compositor for display and PSD or PSB export.

Both formats reproduce every merged RGB pixel and alpha sample in the overlapping selection fixture before and after rasterization. A second reference with layer opacity at 58% and a translated grayscale mask also matches every merged RGB and alpha sample.

The overlapping fixture has 14 one-byte differences in its rasterized editable mask. Its saved merged color and alpha admit more than one original mask value at those positions. Other stack structures, mask settings and color modes still need qualification.

Both optimized Mac slices passed 904 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d7c021ef2ff006cac765a17d17356d79717469e87360e71e3b4ea2c3fc8114b6`.

**Development progress.** 25d 1h 34m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_937.json) · [Adobe vector mask guide](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
