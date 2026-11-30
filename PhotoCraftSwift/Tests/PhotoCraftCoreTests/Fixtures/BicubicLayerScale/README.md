# RGB8 Free Transform references

The inputs are owned diagnostic rasters encoded as editable PSDs. Expected words were decoded from the saved layer channels of Adobe Photoshop 2026 (27.2.0) files. Each transform used the top-left anchor, unlinked Width and Height, and Bicubic in the desktop Free Transform toolbar. Files here contain interleaved straight RGBA, with one byte per channel and rows ordered from top to bottom.

| Fixture | Source size | Top-left | Scale | Output size |
| --- | --- | --- | --- | --- |
| Calibration | 131 × 97 | 37, 22 | 125%, 75% | 164 × 73 |
| Impulse | 88 × 71 | 24, 17 | 125%, 75% | 110 × 53 |
| Transparent | 88 × 71 | 24, 17 | 125%, 75% | 110 × 53 |
| Wide | 53 × 47 | 19, 17 | 51%, 134% | 27 × 63 |
| Wide | 53 × 47 | 19, 17 | 143%, 58% | 76 × 27 |

The wide source includes transparent rectangles and runs that reach the source boundary. The opaque impulse source verifies filtering at a layer edge. A Photoshop save without a transform preserved the original RGB and alpha words.
