# Keep both Photoshop selection mask channels

Reveal Selection and Hide Selection keep both mask channels when saving PSD and PSB with an existing vector mask and its complete recorded coverage.

The Reveal Selection reference matched 2,016 generated and 2,016 editable samples. The Hide Selection reference matched 3,397 generated and 2,204 editable samples. Each export matched all 3,901 editable RGBA pixels and 23,240 merged RGB pixels.

Both optimized Mac slices passed 892 selected tests. The signed Universal macOS 14+ app passed signature and offscreen launch checks. The ZIP SHA-256 is `0fa7ab7f245261fc07d550ba77760bd1ed7f81f4dbd5c73d5cf1cf9709ef0439`.

**Development progress.** 25d 0h 1m 27s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

Photoshop keeps its generated mask beside the real editable channel. Reveal Selection writes a crop of the original vector samples. Hide Selection retains the original vector rectangle and removes the black area. The vector path records match after accounting for two zero padding bytes in the Adobe files. Both desktop and authenticated document exports use this codec.

The authored operations were tested from complete recorded vector coverage. This build still has one-value differences after reopening source files with cropped vector samples. The public audit records 157 passing cases and 37 below threshold across the measured controls.

[Qualification receipts](SOURCE_PUBLICATION_931.json) · [Adobe PSD file format](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)
