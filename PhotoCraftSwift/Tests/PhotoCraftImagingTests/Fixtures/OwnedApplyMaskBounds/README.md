# Apply Layer Mask bounds

These references use owned synthetic artwork and masks. Photoshop 2026 27.2.0 opened each input, saved a layered control, and ran Apply Layer Mask on the active pixel layer. The capture records that both layers remain present and the active pixel mask is removed. An independent PSD reader decoded the resulting rectangle and straight RGBA planes.

The 42 cases cover full reveal over transparent borders, Hide All, disjoint masks, already empty layers, alpha below an integer sample, and a pixel wholly off canvas. Additional RGB8 cases vary linkage, Feather at 0 and 1 px, and mask placement over all four canvas edges. Empty layers have a zero-sized stored rectangle at the origin. Unlinked Apply preserves source pixels outside the bounds enclosing both canvas and mask. Source and applied file hashes and the expected little-endian layer samples are in references.json. Tests compare every output alpha and all visible RGB within the saved rectangle.

The synthetic artwork and expected sample data use MIT OR Apache-2.0.
