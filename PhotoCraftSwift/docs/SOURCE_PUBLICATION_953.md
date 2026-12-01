# Preserve folder opacity beneath other layers

Photato preserves editable masks in reduced-opacity Pass Through folders beneath other layers and in nested or successive folders.

Both Mac architectures matched all 23,240 merged colour and alpha pixels in each of 60 Photoshop PSD and PSB comparisons. The samples cover a partially transparent top raster, hidden and translucent backdrops, and nested or successive opacity scopes.

The affected child-mask regions matched at least 99.809%. Individual differences are at most one byte. The group-end visibility flag and exact editable mask samples remain open in this build.

Both optimized Mac slices passed 926 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `273242c547914cf56bbe758102cff4e10628a782447f644b9ba1ca97007ab130`.

**Development progress.** 25d 5h 40m 53s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_953.json) · [Adobe vector mask documentation](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
