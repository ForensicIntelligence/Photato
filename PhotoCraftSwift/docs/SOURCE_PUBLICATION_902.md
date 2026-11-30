# Blur More pixels and editable Smart Filters

Blur More now uses the measured Photoshop operation at RGB8, RGB16 and RGB32. The filter stays editable in PSD and PSB and works through the native editor and both local APIs.

All 93,540 pixels and all 41,870 affected pixels match across eleven owned Photoshop examples. They include an RGB8 selection, dense HDR colour, translucent layers and sparse RGB32 opacity. All four Smart Filter controls match the 1,280-pixel reference. Build 901 matched zero pixels while the filter was visible or its black mask bypassed.

The Xcode Debug app and all 765 selected optimized tests passed on Apple Silicon and translated Intel. Each optimized architecture passed 128 recent checks and 12 additional layer placement and trimming checks. Independent replay verified both slices against the same Photoshop samples. The signed Universal macOS 14+ ZIP passed both offscreen launches. SHA-256 `788b9f02c64418298b7103e2d897c093f1e51da269750c4e16ed9aeb1afbfe89`.

A one-pixel neighborhood determines the output. RGB8 and RGB16 apply depth-specific rounding through premultiplication and unpremultiplication. RGB32 keeps the measured operation order in Float32. Fully transparent samples inside the sparse RGB32 layer keep Photoshop’s hidden white. The same sparse export preserves the single-pixel fringe and document-space mask alignment.

The six measured RGB32 documents match the stored Photoshop channel samples and layer bounds in both PSD and PSB. Four Photoshop Smart Filter documents reopen with the filter editable. The local Adobe-compatible job executes `blurMore` or `$BlrM` and retains the editable stack. Both SwiftPM Debug attempts stopped in the compiler before testing. The separate Xcode Debug application built and passed the independent replays.

The measured file comparisons cover stored layer samples and bounds. Whole-file encoding and additional layer profiles remain open. Blur More still uses the existing 8,388,608-pixel preparation limit. The two strict Shape Blur triangle comparisons still fall short.

- [Qualification receipts](SOURCE_PUBLICATION_902.json)
- [Owned layer fixture provenance](../Tests/PhotoCraftCoreTests/Fixtures/BlurMoreOwned/provenance.json)
- [Output audit](OUTPUT_PARITY_AUDIT.md)
- [Adobe’s documented Smart Filter workflow](https://developer.adobe.com/firefly-services/docs/photoshop/guides/workflows/smart_filters/)
