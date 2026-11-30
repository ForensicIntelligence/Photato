# Preview masked layers and Smart Objects at high zoom

Zoomed Free Transform now shows eligible groups, pixel and vector masks, and resolved Smart Objects in the visible canvas region. Linked masks follow the transform, including a margin for feathering. Unlinked masks retain their document position.

The native Debug test compared 35,802 display pixels with the normal Photato commit across 18 combinations. The fixtures include an inverted feathered pixel mask, an inverted cubic vector mask, and a Smart Object that began in perspective. Five retained Photoshop scale comparisons reproduced all 27,385 editable RGBA pixels and their layer bounds on both architectures.

Both architectures passed 848 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 8e24a5ccce5408cf695a773c8c0d01488f7b4fca3d7b5e77e25996352736835b.

**Development progress.** 24d 17h 31m 44s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Cropping the logical mask extent to the visible area can change the response near the feathered border. The renderer preserves the full bounds and prepares the neighborhood needed by the mask sampler. For eligible placed Smart Objects the preview samples the visible portion of the source placement while the document retains its editable source.

Deformed Warp, PDF and unresolved linked Smart Objects, layer effects and Smart Filters still need regional preview coverage. Photoshop 27.2.0 and Photato matched both whole-pixel masked moves, including editable RGB, alpha, mask samples and saved composites. Linked feathered scaling still blocks PSD export. The scripted unlinked resize preserved the mask and matched 1,343 of 6,464 affected raster pixels. The Photoshop transform action and the desktop numeric controls also produced different scaled pixels from the same unmasked baseline at two scale factors. The previously verified desktop results remain the reference for the native editor. Physical frame pacing and independent Photoshop captures of the live preview remain open.

[Qualification receipts](SOURCE_PUBLICATION_910.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
