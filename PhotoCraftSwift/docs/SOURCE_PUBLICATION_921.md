# Keep unlinked vector masks fixed during Warp

Warp now leaves an unlinked vector mask fixed and editable while reshaping the artwork on supported pixel layers and Smart Objects. The native workspace and `layer.warp` use the same edit. Native archive version 120 records a retained Smart Object Warp with a vector mask.

All 190 normalized vector-mask bytes from the owned Photoshop reference matched on both optimized Mac architectures. The saved PSD and PSB kept the original path, Feather and Density.

Both architectures passed 868 selected tests. The output audit now records 114 passes and 33 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 adbd972679e58e5eb97744b8e0572d6819a2afd06abcfad7f02be7f48b124ec6.

**Development progress.** 24d 17h 46m 44s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

A fresh linked Photoshop vector mask changed from four to six anchors. Its unlinked counterpart kept its editable coordinates exactly. The initial Photato test identified a second restriction in document validation. The revised test passed desktop preview and commitment, Undo and Redo, native save, and HTTP parity.

Fresh Arch Warp matched 1,122 of 4,013 affected editable RGBA pixels in the opaque reference and 143 of 682 affected linked-mask samples. The uncropped raster edges, linked pixel-mask sampling and linked vector deformation remain open.

[Qualification receipts](SOURCE_PUBLICATION_921.json) · [Adobe Transform Warp](https://helpx.adobe.com/photoshop/desktop/effects-filters/artistic-stylize-filters/reshape-and-distort-images-with-transform-warp.html)
