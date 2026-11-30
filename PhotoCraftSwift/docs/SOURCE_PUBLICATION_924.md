# Reopen pixel layers with warped vector masks

Photato reopens Photoshop pixel layers whose Warp invalidated their live shape controls. Their vector masks stay editable, including the path, linkage, Feather and Density.

Four Photoshop captures reopened in both PSD and PSB. For each format, both optimized builds matched all 17,762 editable raster pixels and retained the vector paths.

Both architectures passed 871 selected tests. The output audit records 123 passes and 36 cases below the threshold. The signed Universal macOS 14+ package passed signature verification and offscreen launch on both architectures. SHA-256 346a377c387dcc0445f7960770474541bcf49352ab562ff81a70d8544abec731.

**Development progress.** 24d 21h 21m 51s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The affected Photoshop documents use a vector origination descriptor to mark the old shape controls invalid. Photato now accepts that mask marker and omits it on export if the mask is removed.

The retained vector paths and stored raster samples match. Merged alpha on the saved Warp examples still needs the original mask coverage.

[Qualification receipts](SOURCE_PUBLICATION_924.json) · [Adobe Transform Warp](https://helpx.adobe.com/photoshop/desktop/effects-filters/artistic-stylize-filters/reshape-and-distort-images-with-transform-warp.html)
