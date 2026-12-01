# Keep folder masks editable over transparency

Photato preserves editable masks in reduced-opacity Pass Through folders over translucent layers and transparency.

Both Mac architectures matched all 23,240 merged colour and alpha pixels in each of 60 Photoshop PSD and PSB comparisons. The samples cover opacity at 33%, 57%, and 80%, with each of the three child masks rasterized separately and together.

The affected child-mask regions matched at least 99.790%. Individual differences are at most one byte. The group-end visibility flag, additional group arrangements and exact editable mask bytes remain open in this build.

Both optimized Mac slices passed 924 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `28904e3700318899cc89ff1be8f1f317a9e0c3732d459dfa9c1f4171ccf79a71`.

**Development progress.** 25d 5h 26m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_952.json) · [Adobe vector mask documentation](https://helpx.adobe.com/photoshop/desktop/create-masks/layer-masks/mask-layers-with-vector-masks.html)
