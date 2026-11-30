# Nudge Warp without resampling linked masks

Focus the Custom Warp canvas and use an arrow key to nudge the mesh by one pixel. Hold Shift to move it by ten. A whole-pixel move preserves the original artwork and an independently bounded linked pixel mask. Linked vector paths follow the layer, and unlinked paths stay fixed. The native workspace and `layer.warp` share the edit.

Four Photoshop references matched all 17,130 editable RGBA pixels, 7,296 stored mask samples and both vector paths. The oversized-mask reference matched all 33,408 merged pixels. Undo restored the original position in the native app.

Both architectures passed 869 selected tests. The output audit records 121 passes and 36 cases below the threshold. The signed Universal macOS 14+ package passed signature verification and offscreen launch on both architectures. SHA-256 bbbe644ab0a816a8e0afed1e37d6b6dc7e5391db372347e2e3b31f26ef6f37be.

**Development progress.** 24d 20h 51m 26s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Photoshop shifted the complete mesh without a selected anchor. The native Photato check used Shift–Right Arrow and Down Arrow, then verified that arrows in the Split field affected the field while leaving the mesh fixed.

The smaller feathered mask and both vector masks still differ in their merged previews. Fresh curved Warp still needs more work on edges, sampling and linked vector deformation.

[Qualification receipts](SOURCE_PUBLICATION_922.json) · [Adobe Transform Warp](https://helpx.adobe.com/photoshop/desktop/effects-filters/artistic-stylize-filters/reshape-and-distort-images-with-transform-warp.html)
