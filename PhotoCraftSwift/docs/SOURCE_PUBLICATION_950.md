# Preserve editable masks in nested Pass Through folders

Photato preserves editable masks inside nested Pass Through folders.

Both Mac architectures matched Photoshop 27.2.0 in 20 PSD and PSB comparisons with two nested folders at full opacity. Each of the 23,240 merged RGB pixels matched over opaque and translucent backdrops, along with the translucent alpha plane. The tests cover editable saves and individual and combined mask rasterization.

Rasterized target masks differed by one byte at 26–40 samples per mask. A group-end flag also differed. The separate 57% folder-opacity control still differed from Photoshop in this build.

Both optimized Mac slices passed 920 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `80de2e9dbc065b4034294559f6423a66ee9045c32cd33630688bd79dec48127b`.

**Development progress.** 25d 5h 1m 24s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_950.json) · [Adobe vector mask documentation](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
