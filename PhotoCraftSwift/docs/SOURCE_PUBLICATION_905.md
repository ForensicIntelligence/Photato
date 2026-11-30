# Keep saved alpha channels in layered Photoshop files

Layered Photoshop files can list merged transparency before saved alpha in their metadata. Photato opens the saved channel as editable coverage and keeps the transparency attached to the image preview when exporting PSD or PSB. Older files with saved-only channel metadata continue to open.

The Apple Silicon and translated Intel builds matched the saved layer bounds and every stored and merged RGBA sample in six Photoshop Blur More comparisons. The inputs were saved Photoshop raster layers after scale, rotation, and a fractional move. For each input, Photato reproduced the whole-layer result and the result inside the same saved selection. Free Transform interpolation remains a separate comparison.

Both architectures passed all 776 selected tests. The output audit recorded 67 passes and 31 cases below the threshold. The Universal macOS 14+ ZIP passed signature, extraction and offscreen launch checks on both slices. SHA-256 7d9718ee7f00237afaca41102f33d15542cbfc2f3cb2cc0ebe327cc007f3f12c.

**Development progress.** 24d 15h 5m 58s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The transformed inputs already contain Photoshop's committed pixels. Photato's own scale and rotation interpolation, fractional placement, and Blur More on older layers with a live affine transform still need work.

[Qualification receipts](SOURCE_PUBLICATION_905.json) · [Adobe Photoshop File Formats Specification](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)
