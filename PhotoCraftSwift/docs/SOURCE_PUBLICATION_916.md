# Keep linked feathered masks editable after quarter turns

Free Transform now reorients eligible linked raster masks with the pixel layer at grid-aligned quarter turns and reflections. The editable Feather setting remains on the destination mask grid. The native and Photato API paths share the transform.

Both optimized architectures matched all 5,427 editable layer RGBA pixels, 6,675 mask samples, and 33,408 merged pixels in the owned Photoshop 27.2.0 quarter-turn capture. All 6,364 affected merged pixels matched. The PSD and PSB reopened with 3.5 px Feather.

Both architectures passed 860 selected tests. The output audit recorded 109 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 7e71ba189ef9c21f9fc15096442bea9d68b1f7ee7745aa648b98919afc0af512.

**Development progress.** 24d 19h 15m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The transform copies source mask samples to the destination lattice without interpolating. The cropped preview keeps the visible mask and its Feather inputs.

Independent Photoshop evidence covers the captured RGB8 +90° turn. Other directions, reflections, transforms and color modes still need independent samples. Earlier native documents that store a rotated mask as transform metadata require a separate export path.

[Qualification receipts](SOURCE_PUBLICATION_916.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
