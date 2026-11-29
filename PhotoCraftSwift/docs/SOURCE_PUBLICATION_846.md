# Build 846 · Camera Raw Subject and Background

Camera Raw can find a photo’s subject on the Mac. Choose Subject or Background in Masking and adjust Exposure, Color or the other local controls. Invert swaps the affected area. Add, Subtract and Intersect combine the result with existing components. The optional Photato API uses the same mask engine and history.

Stored model coverage in the uncropped RAW frame with lossless zlib compression and an explicit TIFF orientation. The sensor and preview passes sample the same coverage. Background uses the complement of Vision's subject alpha. Save editable coverage in archive version 104 and, within its budget, the existing Photato XMP extension. Adobe's observed Mask/Image record references separate raster data, which remains opaque. Added typed raw.develop automaticMask parameters and validation. The first standalone build needed the linked imaging vendor objects. Rebuilt with the same linkage as the app. Xcode Debug passed the three new automatic-mask checks and both Help checks, including a cancelled late result, malformed input and compression, orientation, DNG reopening, original bytes, and authenticated API undo. In the live app, created Subject, adjusted Exposure, undid the adjustment and created Background. Cancel left the original bytes unchanged.

Captured Adobe Camera Raw 18.1.1 Subject and Background recipes on identical owned 768 × 768 linear DNGs. Compared local −1 EV edits using RGB samples from sRGB 16-bit TIFFs. For pixels with an edit above 256 codes, the edit footprints had intersection-over-union scores of 0.97056 (Subject) and 0.96922 (Background). The whole RGB outputs differed by 4,142.34 and 4,370.68 mean absolute 16-bit codes respectively. The unmasked baseline differed by 4,043.41 codes. That comparison measures rendered changes on one scene and leaves Adobe mask alpha and raw byte-equivalence open.

Both optimized builds passed 582 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes because grouped runs crashed in builds 844 and 845. The signed Universal macOS 14+ ZIP contains 81,792,493 bytes with SHA-256 `d996e7598fbd471cb0afb8199f23224e8b1821622657175d185d7a38683bc74d`.

**Development progress.** 23d 9h 41m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Remaining coverage includes Adobe automatic-mask interchange, multi-photo recalculation, other automatic mask types, and Intel hardware detection.

[Reference measurements](CAMERA_RAW_AUTOMATIC_MASK_REFERENCE_846.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).

The strict development history audit reports the same 704 historical references to unavailable local evidence as build 845. This checkpoint adds no missing references.
