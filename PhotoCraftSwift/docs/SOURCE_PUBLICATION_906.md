# Keep editable raster samples intact during whole-pixel moves

Whole-pixel Free Transform moves keep the raster's original component samples and the hidden RGB beneath transparent pixels. Blur More resolves the same whole-pixel location in older documents that store translation across a layer position and an affine transform. It uses the existing sparse filter and keeps the document-space selection and filter mask aligned.

Build 906 matched the editable layer bounds and every stored RGBA sample in 28 Photoshop comparisons on each Mac architecture. Build 905 matched 20 of the same comparisons. The cases cover Move, Free Transform with three interpolators, and Blur More on opaque or transparent layers with pixels beyond the canvas. They measure editable layer output in PSD.

Both architectures passed 822 selected tests. The output audit recorded 95 passes and 31 cases below the threshold. The signed Universal macOS 14+ ZIP passed extraction and offscreen launch on both architectures. SHA-256 ba4200fd1ad9f5dca8e782a6b2d7b2e75874e6f1a179d92c4a418a6e700a0a66.

**Development progress.** 24d 15h 23m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Scale and rotation interpolation, fractional placement, and filtering across a stored nonintegral affine transform remain open. A Swift scale prototype matched one desktop calibration fixture, while Adobe scripting gave different samples at the same bounds. Independent desktop comparisons are still needed.

[Qualification receipts](SOURCE_PUBLICATION_906.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
