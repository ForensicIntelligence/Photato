# Render the visible area of warped Smart Objects during Free Transform

Free Transform now renders the visible region of a warped Smart Object before committing the full edit. The preview preserves the editable Warp and uses the linked mask’s feathering around the viewport.

In a 160 × 128 viewport on a 1,536 × 1,152 raster, all 20,480 samples matched the full rendering. Median Core time in Xcode Debug dropped from 13.56 seconds to 0.91 seconds, and the renderer stored nine tiles instead of 432.

Both architectures passed 863 selected tests. The output audit still records 112 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 0f5b5453e3de2a730d45cc20a8f76865cd218d02e8958a2abb3c4d2671e230db.

**Development progress.** 24d 19h 44m 3s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Native tests matched the committed display bytes for an affine edit with a linked mask and a projective edit with an unlinked mask. The regional Core test retained maximum logical document dimensions with bounded tile storage.

The timing measures Core rendering in Debug. Interactive frame pacing, additional Warp presets, and region rendering for projective warps with a source-linked mask still need qualification against the applicable behavior.

[Qualification receipts](SOURCE_PUBLICATION_918.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
