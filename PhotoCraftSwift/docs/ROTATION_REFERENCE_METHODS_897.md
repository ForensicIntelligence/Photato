# Arbitrary rotation reference comparison

The two owned RGB16 charts use horizontal and vertical lines in separate colour planes and isolated positive and negative impulses in red. Their source dimensions are 256 × 192 and 257 × 193. Photoshop 2026 rotated the charts with Image › Image Rotation › Arbitrary. Save a Copy produced 16-bit sRGB PNGs. Both editors filled the background with white. The input PNG checksums remained intact.

Photato build 897 matches all eight canvas dimensions. Every RGB sample in each decoded output was checked. The affected region excludes pixels where both editors produced white. These are the results from the current native renderer. The last two columns show mean absolute error in RGB16 working samples for research models, using held-out nonflat pixels from each capture.

| Source | Angle | Whole exact | Affected exact | Separable cubic error | Two-pass cubic error |
| --- | --- | ---: | ---: | ---: | ---: |
| 256 × 192 | 30° clockwise | 75.38% | 53.50% | 59.30 | 3.39 |
| 256 × 192 | 30° counterclockwise | 75.40% | 53.54% | 60.36 | 3.32 |
| 257 × 193 | 30° clockwise | 75.19% | 53.15% | 58.85 | 3.32 |
| 257 × 193 | 30° counterclockwise | 75.31% | 53.36% | 60.51 | 3.36 |
| 256 × 192 | 17.5° clockwise | 72.47% | 56.28% | 33.36 | 3.88 |
| 256 × 192 | 17.5° counterclockwise | 72.56% | 56.42% | 33.74 | 3.82 |
| 256 × 192 | 45° clockwise | 74.83% | 49.17% | 206.51 | 3.89 |
| 256 × 192 | 45° counterclockwise | 74.78% | 49.07% | 206.55 | 3.81 |

A free affine fit to the earlier photographic chart produced little change in held-out error. On the new charts, vertical lines and horizontal lines showed different errors in the direct separable fit. A model that resamples horizontally before the vertical pass reduced mean error in every capture. The fitted coefficients and offsets are recorded with the qualification. Verification across images and the derivation of the source origin and numeric rounding remain open.

The eight measured native outputs remain below the exact-agreement threshold. The two-pass results describe the experiment.

An independent Swift prototype used an angle-and-dimensions rule for source placement. It improved affected-pixel exact agreement from 49.07–56.42% to 56.18–63.14% on the eight charts. This prototype still needs precise phase quantization, edge handling for transparent layers, and validation across document depths.

The next Swift experiment quantized 128 sample phases, used 14-bit cubic coefficients, and rounded the intermediate rows. Affected-pixel agreement rose to 87.10–92.88%. Whole-output agreement reached 91.88–96.23%. Two of the Swift counts differed by one pixel from the analytical model. Measurements on wider formats, transparent layers and other canvases remain open.

- [Build 897 qualification](SOURCE_PUBLICATION_897.json)
- [Output acceptance and remaining checks](OUTPUT_PARITY_AUDIT.md)
