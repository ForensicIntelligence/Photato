# Match Photoshop group-end records in PSD and PSB

Photato writes Photoshop-compatible structural closing records for layer groups in PSD and PSB.

The independent file audit matched all 130 group-end records in 60 exports. It checked the name, bounds, ordered channels, flags, blend header and section-divider bytes. Both Mac architectures also matched all merged colour and alpha samples in the 60 comparisons.

Rasterized child-mask samples still differ by up to one byte. The lowest affected-mask match is 99.809%. This audit covers the tested structural fields and pixels. Some other metadata differs across editors.

Both optimized Mac slices passed 927 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d33db1665d5be717273db32b385e23203eb89e66fcd4f07038ccfe27b671dd92`.

**Development progress.** 25d 5h 57m 23s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_954.json) · [Adobe vector mask documentation](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
