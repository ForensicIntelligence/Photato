# Preserve editable pixel masks on Pass Through folders

Photato preserves editable pixel masks on Pass Through folders in PSD and PSB.

The native compositor and the importer use the same RGB8 mask and opacity calculation. Both Mac architectures matched all merged colour and alpha pixels in 60 Photoshop comparisons. The same comparison matched all 120 group-end records and each tested folder mask.

The tested settings include aligned masks with stored graded edges, several folder opacities, and nested masked groups. Child-mask rasterizations still differ by up to one byte. The lowest affected-area match is 99.809%.

Both optimized Mac slices passed 929 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ce03454778799ff4ac01fccd5c6411a98928b3c77be7cb5a03340123fdf45368`.

**Development progress.** 25d 6h 14m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_955.json) · [Adobe vector mask documentation](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
