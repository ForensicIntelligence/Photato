# Source checkpoint 827

Camera Raw can draw, move and resize an editable crop. The native pane includes aspect presets, a lock, Straighten, angle and position controls, arrow-key nudging and Reset Crop. The original sensor data stays available, and Undo restores the previous frame.

Adobe Camera Raw 18.1.1 reopened the tested Photato DNG at 12.50° and 145 × 145 px. Photato also reopened Adobe’s crop at that size. Saving and reopening the Photato DNG preserved 254,570 original payload bytes and 84,100 native RGBA values. The independent Adobe and Photato 16-bit sRGB TIFFs measured 145 × 145 px, with 2,259 exact matches across 63,075 linear RGB components and a mean absolute difference of 0.01513.

The native app accepted C, drawing, moving, resizing, nudging, aspect presets, straightening, Reset, Undo and Cancel on an owned Bayer photo. [Adobe Camera Raw crop controls](https://helpx.adobe.com/ca/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/rotate-crop-retouch-images-camera.html).

The native Crop pane and authenticated raw.develop share the non-destructive crop renderer and expose the optional clockwise angle through raw.inspect, XMP and DNG source downloads. Older angle-zero crops remain readable.

Xcode built the app. All 79 focused Debug tests passed. Both optimized architectures passed all 471 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Exact Adobe resampling and color output, crop preset interchange, 90° Rotate and Flip in the Crop workspace, interactions with Upright, the revised lock control’s final live recheck, and physical-platform and latency checks remain open.

The Universal ZIP targets macOS 14 and later. It contains 80,609,152 bytes with SHA-256 `d8bb48d87f7c041acea1fab7b9c8186865fa22fcbf789882665d12a62c433376`.

[Universal download](../../downloads/Photato-universal.zip?raw=1) · [Machine-readable evidence](SOURCE_PUBLICATION_827.json) · [Development record](DEVLOG.md#dev-step-827).
