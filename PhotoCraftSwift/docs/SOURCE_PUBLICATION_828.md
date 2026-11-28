# Source checkpoint 828

Camera Raw can rotate a photo 90° left or right and flip it horizontally or vertically. The crop remains editable, including its Straighten angle. Undo restores the previous orientation.

Adobe Camera Raw stored horizontal flip as TIFF orientation 2 and clockwise rotation as 6. The latter retained the four crop coordinates and the separate 12.50° angle. Photato read both Adobe DNGs and wrote matching orientation metadata. Its native comparisons checked 590,980 exact Float32 RGBA words and 515,392 retained original payload bytes. Adobe reopened the Photato crop copy at 12.50°.

R, L and both Command bracket shortcuts were verified in the native workspace. Both native flip controls were exercised on the owned Bayer photo. [Adobe Camera Raw keyboard shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

The native workspace and authenticated raw.develop accept the eight TIFF orientations. raw.inspect and Camera Raw XMP include the current orientation. DNG sources retain their sensor payload after the updated orientation is stored in both the TIFF directory and XMP.

Xcode built the app. All 81 focused Debug tests passed. Both optimized architectures passed all 473 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Complete Adobe RAW color and resampling equivalence, crop preset interchange, synchronized multi-photo orientation, legacy non-upright Geometry combinations, and supported physical platforms remain open.

The Universal ZIP targets macOS 14 and later. It contains 80,634,046 bytes with SHA-256 `46712d0412e26e53a7ec4901f6862e9f52364d2e73024cd770c12faf261088f0`.

[Universal download](../../downloads/Photato-universal.zip?raw=1) · [Machine-readable evidence](SOURCE_PUBLICATION_828.json) · [Development record](DEVLOG.md#dev-step-828).
