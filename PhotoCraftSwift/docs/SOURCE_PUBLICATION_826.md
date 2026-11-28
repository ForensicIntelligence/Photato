# Source checkpoint 826

The Camera Raw Geometry panel offers Auto, Level, Vertical and Full. Photato estimates perspective from long edges in the sensor image. The corrected preview, manual Geometry controls and Constrain Crop share the same renderer. Choose Recalculate Upright to analyze the photo again.

Adobe Camera Raw 18.1.1 stored four distinct mode settings. On the 360 × 352 grid the saved transforms were all identity. The larger architecture grid yielded Adobe corrections in every mode. Photato retained the imported matrices, while its independently computed projections differed. Each Photato DNG retained its original sensor samples and reopened with the same correction and raster. A second analytical fixture confirmed that Full can correct both axes independently of Vertical.

Captured the installed Adobe panel and XMP results on two project-owned synthetic Bayer photos. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

Authenticated raw.develop accepts the four automatic modes and optional previously resolved matrices. The native and HTTP paths resolve the same projection. The XMP writer and editable DNG save preserve the mode and matrix. Geometry synchronization analyzes each destination photo with its own source.

Xcode built the app. All 77 focused checks passed. Both optimized architectures passed all 469 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Adobe and Photato estimate different transforms on the measured reference. Broader scene analysis, exact rendered output, guide loupe, rotated RAW crops and physical-platform checks remain open.

The Universal ZIP targets macOS 14 and later. It contains 80,479,791 bytes with SHA-256 `b75af732001fcc9da0d687af07a19e777bc0853c45d732b997e306f67f1bb5f8`.

[Universal download](../../downloads/Photato-universal.zip?raw=1) · [Machine-readable evidence](SOURCE_PUBLICATION_826.json) · [Development record](DEVLOG.md#dev-step-826).
