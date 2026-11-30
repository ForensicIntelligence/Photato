# Recover both masks in overlapping RGB8 layers

Photato preserves the saved RGB8 composite when two editable masks overlap over an opaque backdrop.

Four owned Photoshop references cover overlapping layers and masks that cross the right, lower, or upper-left canvas edge. All 23,240 merged RGB pixels match in each of 32 PSD and PSB comparisons, including after rasterizing either mask or both.

The rasterized lower masks differ by one byte at 36–37 samples per reference. The upper masks differ by one byte at 26–33 samples. Thirty differences are outside the merged preview. Enumerating the compatible values confirms that both editable values yield the same saved color inside the preview. Full editable mask byte agreement and translucent or more complex stacks remain open at this checkpoint.

Both optimized Mac slices passed 913 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `67c38eaa7e3aaf832ad90de4f8d2df8069758c2cd789b4e46e0c2bf0400efdee`. The Workflow Guide tests that failed in the intermediate builds passed as part of this checkpoint.

**Development progress.** 25d 3h 54m 36s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Qualification receipt](SOURCE_PUBLICATION_945.json) · [Adobe file format specification](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)
