# Match RGB32 Blend If composites on Normal layers

Photato matches the tested Photoshop RGB32 Normal layer composites when either Blend If range is active, including mixed opacity and fill.

The renderer keeps the source and backdrop interpolation in linear color, preserves transparent areas outside the raster, and uses the full lower layer when the viewport covers only part of a document.

Both optimized architectures passed 1,097 selected checks. The native RGB32 matrices matched 110,592 visible pixel and alpha samples in 27 Photoshop files. Nine files matched the decoded PSD composite and preserved their ranges and rendered samples through editable PSB.

The tested cases cover Normal pixel layers. RGB32 adjustments, other blend modes, clipping and effect combinations need additional comparisons.

[Qualification receipt](SOURCE_PUBLICATION_1010.json) · [Reference notes](BLEND_IF_1010.md)
