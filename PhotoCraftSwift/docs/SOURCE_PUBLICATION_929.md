# Rasterize fill content and keep its masks

Layer → Rasterize → Fill Content converts Solid Color, Gradient Fill and Pattern Fill layers to pixels while keeping their pixel and vector masks. Undo restores the editable fill.

Both optimized Mac slices matched all 19,200 editable RGBA pixels, 19,200 merged RGB pixels and 60 vector path bytes against the captured Photoshop RGB8 Solid Color result in PSD and PSB.

Both slices passed 888 selected tests. The signed Universal macOS 14+ application passed signature and offscreen launch checks. The ZIP SHA-256 is `4b1471caee511b6fdc6fd5b84b1d66e1ee01c6fd607ac00d72f2ac1c3357ebc1`.

**Development progress.** 24d 23h 27m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Photoshop wrote an empty preview rectangle with bottom −1 on the original fill. The reader accepts that sentinel only for a recognized fill descriptor with empty image planes. The native menu and authenticated `layer.rasterize` share the same transaction and keep existing API requests compatible. Manual testing confirmed the Fill Content menu entry, editable vector thumbnail, Undo and Redo.

This comparison covers one Solid Color layer. The empty mask records differ at the file-format level. Independent captures for Gradient Fill and Pattern Fill and the other sample depths remain open. The output ledger recorded 145 passing cases and 37 below threshold across the measured controls.

[Qualification receipts](SOURCE_PUBLICATION_929.json) · [Adobe Rasterize layers](https://helpx.adobe.com/photoshop/desktop/create-manage-layers/get-started-layers/rasterize-layers.html)
