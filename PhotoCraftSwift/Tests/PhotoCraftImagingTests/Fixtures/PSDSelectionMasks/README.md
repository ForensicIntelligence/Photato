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
