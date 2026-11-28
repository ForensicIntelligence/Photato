# Source checkpoint 824

Photato-authored Guided Upright corrections now include the projection context in editable DNG and XMP. Saving older Photato guide metadata adds the missing fields. An unchanged imported correction retains its existing context.

Adobe Camera Raw 18.1.1 reopened the four guides from the DNG produced by Photato’s build. Dragging one endpoint changed the projected preview. The attempted edit was cancelled, preserving the test export. The original Bayer payload remained unchanged and Photato rendered its separate Adobe reference exactly as in build 823.

Twelve DNG variants isolated the evaluation context needed to apply the guide transform. The complete context worked alongside Photato’s original precise coefficients and XMP encoding. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

The same writer backs the Photato settings export and authenticated editable DNG download. The HTTP workflow verified that the copy retained the guides, projection context and original sensor bytes, and that downloading left the document unchanged.

Xcode built the app. All 66 focused checks passed. Both optimized architectures passed all 462 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Adobe Camera Raw opened the Photato DNG with the guided projection and a full 360 × 352 frame. Photato’s automatic constrained crop was 299 × 292. A control with explicit bounds opened at 299 × 292 in Adobe and kept the same Photato raster. Automatic crop export, automatic Upright modes, guide loupe, exact Adobe pixel output and physical-platform tests remain open.

The Universal ZIP targets macOS 14 and later. It contains 80,371,056 bytes with SHA-256 `5429cf45639e6d33db142cd9eae2af7e6acbb82bf8699a7bbbc869e4189facce`.

[Universal download](../../downloads/Photato-universal.zip?raw=1) · [Machine-readable evidence](SOURCE_PUBLICATION_824.json) · [Development record](DEVLOG.md#dev-step-824).
