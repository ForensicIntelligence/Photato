# Rasterize Fill Content reference

Both files were created on the desktop in Adobe Photoshop 2026, version 27.2.0, on November 30, 2026. The test document is 160 × 120 pixels with a white Background and a Solid Color fill of `#29A573`. A Reveal All vector mask was applied through Layer › Vector Mask.

- `Owned-Fill929-Before.psd` is the saved, editable layer. The fill record has an empty `(0, 0, -1, 0)` preview rectangle. SHA-256 `ac892e8792876f3b6b63cf40349215bef419de3e32bd1a11c6203f08bad2d124`.
- `Adobe-Fill929-After.psd` was saved separately after Layer › Rasterize › Fill Content. The rasterized layer covers the canvas and still has the Reveal All vector mask. SHA-256 `40ac87d168433a08d579970179365078ef60eadc3a440080cf7e56cd34eece19`.

This reference covers the tested Solid Color workflow in RGB8. The shape check used the separate, existing stroked rectangle from `PSDShapesInterop`. Photoshop enabled Rasterize › Shape and disabled Rasterize › Fill Content on that layer.

On November 30, 2026, the saved result was opened in Photoshop, saved under a separate name, and edited with a black Brush on the pixel mask. The enabled Reveal All vector mask remained editable. The resulting `Adobe-Painted-User-Mask.psd` stores two identical 53 × 42 mask planes at document origin (107, 69), each with white outside coverage. SHA-256 `a68aacce9dfb91f9354d69c757d3fb6ab1f21587b26c0fe314ff3bfb62fa7b74`.

This fixture tests opening and saving the painted mask, including both stored planes. It does not qualify Photoshop’s Brush sampling kernel. The editable mask channels follow the [Adobe Photoshop File Formats Specification](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/).
