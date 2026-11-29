# Build 871 · Dense Camera Raw Smart Filter previews

Camera Raw evaluates eligible pointwise RGB8 and RGB16 Smart Filter overview stages in one pass. The overview retains each stage's stored precision, filter order, blend mode and group mask. Full-resolution Apply continues to use the full-resolution renderer.

On the same synthetic 4,352 × 2,496 Smart Object, the Debug workspace opened in 9.73 seconds and showed one adjustment in 3.16 seconds. Build 869 took 16.48 and 5.24 seconds. The fused pass matched all 3,768,320 channel words from the previous Photato stage renderer.  The optimized ARM64 Core run took 34 ms for that filter pass.

The fused path covers independent light adjustments and uses the established preview path for HDR and spatial filters. Dense spatial timing, physical frame pacing, VoiceOver and Adobe output equality remain open.

Both optimized builds passed 658 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,311,816 bytes with SHA-256 `f42563f85c6acc4725e13b2fd54d8ad6874cf6aa16fd038fda300118cb9a6946`.

**Development progress.** 23d 19h 13m 26s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_FUSED_OVERVIEW_REFERENCE_871.json) · [Adobe Camera Raw size requirements](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/introduction-camera-raw.html).
