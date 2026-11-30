# Scale edited sparse layers at the maximum document size

Free Transform can resample eligible nonuniform RGB8 layers at 300,000 pixels per side. The tiled Bicubic path preserves the implicit fill and the edited tiles, including transparent areas across tile boundaries. The native layer and Photato API commit use the same sampler.

The 75% scale matched 20,725 RGBA samples against bounded dense reference crops, including the true layer edges. A reduction to one pixel retained the sample selected by the normalized filter weights. All five earlier Photoshop desktop comparisons retained matching editable bounds and all 27,385 RGBA pixels on both architectures.

Both architectures passed 844 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 de971b16277955801b540b7f5cdd0407ca931799de895d9b8de1d5f91c1db43a.

**Development progress.** 24d 16h 57m 22s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The first sparse sampler traversed both complete filter footprints for each edited patch. At extreme reductions those footprints can cover almost the whole source. Accumulating only materialized deviations from the implicit colour before each rounding step removed that cost. The regression cases cover colour propagation beneath transparent pixels, the original layer edges and one-step Undo and Redo.

The extra-large sparse path covers eligible axis-aligned RGB8 scales with positive implicit alpha and up to 1,024 stored source tiles. Large sparsely filled transparent layers and independent Photoshop output at the maximum extent need more coverage. Fractional placement, rotation, skew and deeper colour modes remain under comparison.

[Qualification receipts](SOURCE_PUBLICATION_908.json) · [Adobe Free Transform](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/resize-adjust-resolution/transform-images-shapes-and-paths.html)
