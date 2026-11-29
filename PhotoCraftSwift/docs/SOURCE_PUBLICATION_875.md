# Build 875 · Negative Camera Raw Dehaze

Negative Dehaze now lifts lower channel values toward the estimated atmospheric color. The native editor and authenticated Photato API use the same filter command.

Across five negative settings on three sRGB charts, the mean absolute difference from the Photoshop 8-bit RGB output fell from 19.46 to 3.70 levels per channel. Each test also reduced peak error. On the warm −50 chart held out from numerical fitting, the mean fell from 20.11 to 8.57 and the peak from 41 to 19. The five positive-setting RGB comparisons matched build 873 byte for byte.

Photoshop output differences remain. The comparisons cover global adjustments on synthetic sRGB images. Adobe RAW sensor output, local masking and physical frame pacing remain open.

Both optimized builds passed 660 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,310,969 bytes with SHA-256 `e42db4815e02e389046be3cdc802fd1d2315937332c7c3ccb45fbdd94169e3ba`.

**Development progress.** 23d 19h 55m 20s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_NEGATIVE_DEHAZE_REFERENCE_875.json) · [Adobe Camera Raw Dehaze controls](https://helpx.adobe.com/ca/camera-raw/desktop/edit-and-enhance-images/tone-and-color/vignette-grain-effects-camera-raw.html).
