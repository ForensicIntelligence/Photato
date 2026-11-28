# Source checkpoint 823

Draw up to four horizontal or vertical guides on a Camera Raw photo. The preview applies a correction after the second guide. Drag endpoints or edit their values in Geometry, hide the overlays, and clear or undo the correction. The original sensor image remains editable.

In the live app, two drawn guides straightened the sides of the test grid. Moving an endpoint updated its values. Clear Guides and Undo restored both guides, and Cancel preserved the source. The rendered TIFFs from the Adobe guide settings both measured 272 × 266. The mean absolute difference across 217,056 linear RGB components was 0.02449, with no uncovered Photato pixels.

Camera Raw 18.1.1 saved four guides and a normalized projective transform on a project-owned Bayer fixture. The saved transform aligns both vertical and both horizontal reference lines. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

Photato RAW development and synchronization carry the normalized guides and projection. The authenticated workflow verified projection persistence, clearing guides while retaining Scale, and Undo. Photato can also apply the guide settings already stored in an input DNG.

Xcode built the app. All 65 focused checks passed. Both optimized architectures passed all 461 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Adobe and Photato output pixels still differ. Automatic Upright modes, the guide loupe, Adobe reopening of Photato-authored guides, and physical-platform tests remain open.

The Universal ZIP targets macOS 14 and later. It contains 80,370,232 bytes with SHA-256 `aec87cd8c19ad814ccf20a2951021f2d9acb4f8a6c9bf5f42da9c41f7546465c`.

[Universal download](../../downloads/Photato-universal.zip?raw=1) · [Machine-readable evidence](SOURCE_PUBLICATION_823.json) · [Development record](DEVLOG.md#dev-step-823).
