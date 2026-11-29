# Build 869 · Large Camera Raw Smart Filter previews

Camera Raw uses a 1,280-pixel overview for eligible large raster Smart Object stacks. The preview reuses the placed image and preceding filters, then applies the edited filter, the following filters, and the group mask. Apply evaluates the full-resolution stack. Automatic masking uses the original placed input, and the desktop and authenticated API copy actions both report the placed dimensions.

A uniform overview with coordinate-independent Camera Raw stages uses the shared single-pixel stack path. In the synthetic 32,768 × 16,384 case, Debug median preview time was 0.175 seconds. Build 868 took 4.845 seconds and build 867 took 0.425 seconds on the same input. The corresponding pixel from full-size Apply matched the uniform overview in the focused test.

The overview approximates spatial effects and is limited to eligible affine raster Smart Object stacks. Full dense spatial-filter timing, physical frame pacing, VoiceOver and Adobe output equality remain open.

Both optimized builds passed 653 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,283,075 bytes with SHA-256 `4f6886da395c570a7c51628d2a5d4bf5305791bdfe582e47533dd9bb29ebad11`.

**Development progress.** 23d 18h 52m 21s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_SMART_OVERVIEW_REFERENCE_869.json) · [Adobe Camera Raw size requirements](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/introduction-camera-raw.html).
