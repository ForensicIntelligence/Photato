# Blur More follows layers beyond the canvas

Blur More follows an integer-positioned raster layer past the canvas edge. Select All preserves existing off-canvas samples. Eligible selected edits on layers at the axis limit use smaller working areas, with one pixel of source data on each shared edge. Shifted Smart Objects keep Blur More editable.

Both optimized architectures matched every stored RGBA sample and the layer bounds in eight Photoshop PSD outputs across RGB8, RGB16 and RGB32. The shifted RGB8 Smart Filter also matched all 12,936 stored pixels. The native and authenticated HTTP tests verified a shifted 300,000-pixel-wide selection and Undo. Sparse Float32 output at 300,000 × 300,000 preserves the exact tested HDR samples, including hidden RGB and off-canvas samples. Blur More retains locked Float32 opacity through feathered selections.

The output audit reproduced all 92 recorded cases. 61 passed the strict threshold and 31 fell below it.

All 775 selected optimized tests passed on Apple Silicon and translated Intel. Both slices also replayed the two large Photoshop examples, with 12,590,081 stored pixels each. The Universal macOS 14+ ZIP passed signature, extraction and offscreen launch checks on both architectures. SHA-256 `ab68f258b14f82578b49d4d76c77e66587f743263f6275850c9303387a18a9fc`.

**Development progress.** 24d 14h 13m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Photoshop refused one-pixel nudges at the 300,000-pixel limit. The maximum-axis test verifies Photato behavior. Affine and projected layers with over-limit working bounds, over-limit Smart Filter geometry, dense full-size performance, and whole-file equality need further qualification.

[Qualification receipts](SOURCE_PUBLICATION_904.json) · [Output audit](OUTPUT_PARITY_AUDIT.md)
