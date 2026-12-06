# Sharp Drop Shadow references

These 24 original PSDs use generated raster artwork owned by the project. Each file has a pixel layer above an opaque Background. The sharp Multiply shadows include intermediate source alpha, colored backdrops and tints, an off-canvas layer, partial overlap, negative angles, both states of Layer Knocks Out Drop Shadow, and fractional layer opacity.

Photoshop 27.2.0 opened the original PSDs and rendered them after temporarily changing and restoring the layer opacity. The independent decoder hashes the saved merged image as row-major straight RGBA, with an opaque alpha channel and little-endian 16-bit words. Provenance records both the original and Photoshop-saved PSD hashes. The full Adobe saves, generator and capture scripts remain in the local evidence folders for shadow calibration and integer Drop Shadow.

The comparison exercises the normal document renderer, forced paged rendering and selected regional redraws at the document depth. The control excludes additional enabled effects, reduced Fill and masks. RGB32 reference cases require a separate numeric qualification.
