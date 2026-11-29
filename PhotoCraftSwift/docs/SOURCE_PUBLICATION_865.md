# Build 865 · Positive local Exposure on RGB layers

Local positive Exposure in rendered RGB layers now uses a calibrated color response and a gradual transition for saturated warm highlights. The native workspace and authenticated Photato editing commands share the renderer.

On the Adobe RGB16 comparison chart at +1 EV, the fitted model reduced mean chromatic error from 1,963.31 to 1,256.18 code values and the maximum from 16,210 to 10,055. A +2 EV chart held out from calibration reduced mean error from 2,140.70 to 1,741.04 and the maximum from 21,874 to 18,213. Neutral error was unchanged on both charts. The selected prototype output matched across native architecture slices over 9,437,184 channel samples.

The Adobe references still differ in some color and neutral samples. Other profiles, high dynamic range and physical interactive frame-rate qualification remain open.

Both optimized builds passed 642 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,210,188 bytes with SHA-256 `8061dab12c623dac2d4f93944fb47adca42e090ab2bfaf20abe7781cec9ad680`.

**Development progress.** 23d 17h 40m 12s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_RENDERED_POSITIVE_EXPOSURE_REFERENCE_865.json) · [Adobe Camera Raw settings](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/camera-raw-settings.html).
