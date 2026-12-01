# Keep folder vector masks editable in PSD and PSB

Photato preserves editable vector masks on Pass Through folders in PSD and PSB, including folders with a separate pixel mask.

Both Mac architectures matched every merged colour and alpha sample in 60 Photoshop comparisons. The saved folder-mask samples, path data and mask settings matched, along with 120 group-end records.

The tests covered two folder opacities, a hidden backdrop, a second grayscale mask, and live vector-mask density and feather. The lowest affected-area result for child-mask rasterization was 99.809%, with differences of one byte. Disabling a saved pixel mask can expose vector edge samples that were ambiguous in the combined channel.

Both optimized Mac slices passed 935 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `719afbcf09779e60e5e43ab9f1d145bcf431b2a731fee0d163efe2909f46d0cd`.

**Development progress.** 25d 7h 18m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_958.json) · [Output parity audit](OUTPUT_PARITY_AUDIT.md)
