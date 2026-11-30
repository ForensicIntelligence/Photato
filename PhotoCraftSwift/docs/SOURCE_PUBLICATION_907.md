# Match Photoshop bicubic output during editable layer scaling

Free Transform applies a separable Bicubic filter to eligible editable RGB8 layers scaled along their axes. It keeps the layer at the requested whole-pixel origin and preserves editable transparency. The Photato HTTP command follows the same native commit path, including Undo and stale revision protection.

Build 907 matched the editable PSD layer bounds and all 27,385 RGBA pixels in five Photoshop 2026 desktop comparisons on both Mac architectures. The cases cover enlargement, reduction, mixed axis scales, and opaque and transparent layers. The measured bytes belong to decoded editable layers.

Both architectures passed 842 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ ZIP passed verification and offscreen launch on both architectures. SHA-256 8c516a61c34e631187b7f9ef2711d7d7dcafd820224fef6ad425cb5163e5775d.

**Development progress.** 24d 16h 31m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Desktop and scripted Photoshop results differed on a held-out input. The desktop operation is the reference for these cases. The first optimized run showed that the workflow test could send an HTTP request before the desktop commit finished. The repaired test waits for the transform session and sends its affine projection. It checks Undo and rejection of a stale revision.

The measured Bicubic path covers positive axis scaling of editable RGB8 layers with a whole-pixel origin and no pixel selection. Fractional placement, rotation and skew, deeper colour modes, and very large nonuniform layers remain under comparison. Adobe Firefly ActionJSON transform support remains open. The layer comparisons measure decoded samples and placement.

[Qualification receipts](SOURCE_PUBLICATION_907.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
