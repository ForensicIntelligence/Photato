# Source checkpoint 829

Rotate or flip a selection in the Camera Raw filmstrip or Grid. Each photo turns relative to its own orientation and keeps its crop and adjustments. The selection changes in one Undo step, and thumbnails reflect the new orientation immediately.

Adobe Camera Raw rotated an upright DNG from TIFF orientation 1 to 6 and a mirrored DNG from 2 to 7 in the same selection. The unselected DNG kept its original bytes and 12.50° crop. Photato matched both orientation changes and the exact native permutation across 1,013,760 Float32 RGBA words. The two DNG writes retained 515,128 original payload bytes.

Adobe Camera Raw 18.1.1 supplied the three-photo reference. The native workspace verified selected-photo rotation and Undo. [Adobe Camera Raw keyboard shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

The new authenticated raw.orient operation turns up to 64 distinct embedded RAW layers in one Undo step. It validates all targets before committing. Original RAW bytes, independent crop state and untargeted instances remain intact.

Xcode built the app. All 83 focused Debug tests passed. Both optimized architectures passed all 475 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Crop preset interchange, full Adobe RAW color and resampling, uncommon legacy geometry and orientation combinations, and physical-platform qualification remain open.

The Universal ZIP targets macOS 14 and later. It contains 80,666,964 bytes with SHA-256 `2102067930de761dec259f2295ac793413b456063b77a3acc06a6ef7d12d3fc0`.

[Universal download](../../downloads/Photato-universal.zip?raw=1) · [Machine-readable evidence](SOURCE_PUBLICATION_829.json) · [Development record](DEVLOG.md#dev-step-829).
