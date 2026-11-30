# Photoshop selection masks on a layer with a vector mask

These files contain a synthetic coordinate gradient made for Photato and exercised in Adobe Photoshop 27.2.0. They contain no third-party artwork. The 166 × 140 RGB8 document has one editable 83 × 47 raster layer at document origin (37, 43), an enabled linked vector mask with 80% density and 2.5 px feather, and original vector coverage saved by Photoshop.

| File | Photoshop workflow | SHA-256 |
|---|---|---|
| Vector-Before.psd | Save the raster with the editable vector mask | a2a7d328a293b79663849c0be24206708076dc3c6e33286a869ff4211a5b057f |
| Adobe-Reveal-Selection.psd | Reveal the rectangle at (52, 50) with size 56 × 36 and save both masks | 54a3e0e84ae23c741a1d6f73e93a90d7120532fd33324a0eebc9cd546189c6a9 |
| Adobe-Hide-Selection.psd | Hide the rectangle at (51, 49) with size 58 × 38 and save both masks | cb4aa60110046b33bed32f915edee6af44906952b53ac37fccaccd3011673dea |

Coordinates and dimensions come from the actual saved mask records. In the Hide Selection fixture the generated channel has the vector coverage footprint (34, 43, 79 × 43). Its samples are zero inside the black pixel mask and match the original generated coverage everywhere else in that rectangle. The editable channel holds the full 58 × 38 black mask and a white exterior. Photoshop ends the vector block with two zero padding bytes.

`Adobe-Rasterized-Reveal-Selection.psd` records Photoshop’s Rasterize Vector Mask operation on the revealed selection with SHA-256 `b0e2406ffebc0bc26e553c47894caf745112f1dc62c5d5aa63ca3fb08392ab27`. It retains one editable pixel mask and the original raster layer.

`Adobe-Rasterized-Hide-Selection.psd` records Photoshop’s Rasterize Vector Mask operation after reopening an exact copy of the authored Hide Selection PSD. Photoshop rendered a 166 × 140 pixel mask at the document origin. It saved a separate canvas-sized mask when the same operation was run on the live source before reopening, but that mask was located at its earlier (−10, −2) session offset. The reopened reference SHA-256 is `c2dad7b529007b01d36453a8892de716c4373a7e45cfb0d33bcf479534bf68b5`.

A second owned document has a hidden 166 × 140 underlay and a visible 9 × 7 marker at (143, 112). Photoshop 27.2.0 saved this source as `Adobe-Disjoint-Masks.psd` (SHA-256 `33f728d6802a874955b91f32081fecc1ca71dab92fee3794c82f15a561f1a7dc`). Photoshop’s Rasterize Vector Mask command on the middle layer produced `Adobe-Rasterized-Disjoint-Masks.psd` (SHA-256 `31d582889d9cfa5adb4137bfa6d17c1bb701dff895a830d52b18f33353bbed00`). Both untouched layers retain their original pixels and visibility.

`Adobe-Overlap-Masks.psd` uses a visible 27 × 24 pixel sibling at (41, 41) with alpha samples 0, 64, 128 and 255, over the same masked gradient. A full-canvas underlay is hidden. Photoshop 27.2.0 saved the editable pair and then rasterized the vector mask in a separate copy, `Adobe-Rasterized-Overlap-Masks.psd`. The source SHA-256 is `ec4cf294126d569141b22ddf727329555a8a3c80628042811cb5285d3a595774`. The rasterized reference SHA-256 is `7c099d241c08c4d3388b49fa19d44073e2871df2fd705fcee2884f034c78e35b`.

`Adobe-Masked-Normal.psd` is a second, independent masked raster reference. Photoshop 27.2.0 changed the upper layer’s opacity from 57% to 58% and saved the file. Its 43 × 37 document has a translucent lower raster and a colored upper raster with independent transparency and a translated grayscale layer mask. The saved SHA-256 is `eecbde772b7551e4d233233db358e1bb77d90ff548e6b6ab99fb7395e62f7afb`.

`Adobe-Stacked-Masks.psd` puts three translucent rasters around the same masked gradient, with one underneath and two above. Photoshop 27.2.0 changed the top layer opacity from 44% to 43% and saved the editable document. Photoshop reopened it, applied Rasterize Vector Mask to the gradient and saved `Adobe-Rasterized-Stacked-Masks.psd`. The saved SHA-256 values are `e1ea792e360ebdccadd290d8f8a730c66a0ef76e8a8b210be153a0ec876f1b08` and `961d13e75a50a2d93a5a0674de39d88aa15e8460d17a78d033e89a2f59dec2c1`, respectively.
