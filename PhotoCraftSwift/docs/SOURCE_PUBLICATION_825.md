# Source checkpoint 825

The Camera Raw Save Settings command, DNG export and RAW sidecars save the crop calculated by Constrain Crop. A Photato export reopens with an automatic crop that updates when Geometry changes. External changes to the crop or geometry retain the portable crop when the file comes back.

The production DNG opened at 299 × 292 in Adobe Camera Raw with Constrain Crop selected. Photato reopened it at 299 × 292 with an identical raster and the original sensor payload. An Adobe edit on a disposable copy opened in Photato at 215 × 231 with all four guides. Its crop rectangle took precedence over the unchanged Photato marker.

Camera Raw 18.1.1 read and edited the crop written by Photato. The file retained the portable control state through both opens. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

The authenticated DNG download, native XMP and Photato XMP converter have identical crop fields in the tested workflow. Raw settings export accepts the known decoded source width and height and validates the source size limit. A Nikon vendor sidecar verified that writing the crop leaves the source file unchanged.

Xcode built the app. All 73 focused checks passed. Both optimized architectures passed all 465 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The measured crop round trip matches dimensions and saved bounds. Adobe pixel output still differs. Automatic Upright modes, guide loupe, rotated RAW crops, and physical hardware tests remain open.

The Universal ZIP targets macOS 14 and later. It contains 80,393,974 bytes with SHA-256 `c70ce73572738dc224e3355d5de09a4d2d9b66490d0a45a9745a5b0ba7ebc13d`.

[Universal download](../../downloads/Photato-universal.zip?raw=1) · [Machine-readable evidence](SOURCE_PUBLICATION_825.json) · [Development record](DEVLOG.md#dev-step-825).
