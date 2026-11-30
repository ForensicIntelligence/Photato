# Export earlier rotated masks with editable Feather

Earlier Photato documents could keep a quarter turn or reflection as transform metadata on a linked feathered mask. The PSD and PSB writers now place eligible stored samples on the destination grid and render the merged preview from that same export copy.

Reopening an owned native archive in the earlier representation and exporting it reproduced all 5,427 editable layer RGBA pixels, 6,675 mask samples, and 33,408 merged pixels from the captured Photoshop RGB8 quarter turn on both optimized architectures. PSD and PSB retained 3.5 px editable Feather.

Both architectures passed 861 selected tests. The output audit recorded 112 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 972a1635b0654f6996b3720bb0528e78c9ac838598412b3b8b5b6419f64c9f5c.

**Development progress.** 24d 19h 24m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The new writer uses exact pixel-grid reorientation on a copy of the saved document. Tests covered ordinary PSD and PSB plus an embedded PSB. The native source archive retained its original storage and metadata.

Observed Photoshop evidence covers the captured +90° RGB8 target. Arbitrary affine mask projection, deformed Warp masks and further color modes require independent testing.

[Qualification receipts](SOURCE_PUBLICATION_917.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
