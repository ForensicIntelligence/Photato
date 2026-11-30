# Resize large linked feathered masks

Bicubic Free Transform now resizes eligible linked raster masks in tiles. The same scaling phase applies to the visible preview and the saved mask. Feather remains editable.

A 300,000 × 300,000 native document reopened with an editable 225,000 × 225,000 mask and the original 3.5 px Feather. An 8,128 × 8,128 PSB reopened with an exact 6,096 × 6,096 mask. Both optimized slices also reproduced the two previously captured Photoshop RGB8 scales.

Both architectures passed 859 selected tests. The output audit recorded 106 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 f342f410e59a95125d3cb68bbf91459111d6446c818c4d7d27dd9c398ba31db8.

**Development progress.** 24d 18h 58m 9s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The largest resized native mask occupied four tiles. The native archive was 5,524 bytes. The tests also checked fractional sample phase, black and white exteriors, and a separate strong reduction.

The largest native and PSB cases verify Photato storage and sampling. Independent Photoshop evidence covers the two smaller RGB8 scales. Large Photoshop mask round trips, additional bit depths, and other interpolations still need independent comparisons.

[Qualification receipts](SOURCE_PUBLICATION_915.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
