# Build 877 · Positive Camera Raw Dehaze

Positive Dehaze now uses both estimated atmospheric color and the surrounding image color. The stronger settings retain more direct attenuation in channels with a weaker signal. The desktop and authenticated Photato API use the same filter command.

On ten sRGB Photoshop exports, the mean absolute error fell from 12.61 to 6.29 levels per RGB channel. Mean, 99th-percentile and peak errors improved in each comparison. On the Lagoon chart, generated after the build 877 response was set, the +65 mean fell from 17.08 to 8.32 and the peak from 85 to 84. The five negative-setting RGB outputs matched build 875 byte for byte.

Photato and Adobe output still differ. The external comparison covers global adjustments on owned synthetic sRGB charts. Adobe RAW sensor and local-mask fidelity plus physical display pacing remain open.

Both optimized builds passed 661 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,316,296 bytes with SHA-256 `358cbf0e6acb4c2f82f03a5378d506a949a65efed45e8d05b2679e4703d32bb7`.

**Development progress.** 23d 20h 19m 24s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_POSITIVE_DEHAZE_REFERENCE_877.json) · [Adobe Camera Raw Dehaze controls](https://helpx.adobe.com/ca/camera-raw/desktop/edit-and-enhance-images/tone-and-color/vignette-grain-effects-camera-raw.html).
