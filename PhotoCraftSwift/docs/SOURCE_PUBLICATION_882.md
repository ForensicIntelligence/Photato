# Build 882 · Camera Raw sharpening

The Swift detail engine increases global Amount response in low-amplitude textures and limits large edge corrections smoothly. Positive local Sharpness shares the available edge contrast with global sharpening. Negative masks still suppress the global contribution and retain their existing softening behavior below −50. RAW development, rendered Camera Raw filters, and the existing Photato API route use the same engine.

The original 448 × 320 sRGB chart supplied the calibration. Amount 60 was held out while fitting Amount 30 and 100 on that chart. A second, independently drawn 512 × 384 sRGB chart supplied the Amount 42 and 85 comparisons. Photoshop 2026 Camera Raw Filter 18.1.1 exported each reference as an unresized RGB8 sRGB PNG with output sharpening disabled.

| Adobe reference | Build 881 mean error | Build 882 mean error | Peak error, RGB8 levels |
| --- | --- | --- | --- |
| Global30 | 1.447 | 0.396 | 17 → 9 |
| Global60 | 2.727 | 0.560 | 28 → 10 |
| Global100 | 4.006 | 0.925 | 30 → 14 |
| Amount42 | 1.252 | 0.695 | 24 → 16 |
| Amount85 | 3.024 | 1.372 | 40 → 26 |
| Detail60-Radius14-Masking40 | 1.312 | 1.331 | 45 → 45 |

Mean errors are absolute RGB channel differences in 8-bit levels. The alternate Radius 1.4, Detail 60 and Masking 40 setting had slightly higher mean error, with the same measured 99th percentile and peak. The remaining difference on that setting includes increased error across the chart's slanted edges.

All nine checks combining global and local Sharpness improved the measured local effect. Mean error over fully covered rows fell from 0.746 to 0.291 RGB8 levels. The seven local-only and zero-strength controls from the original chart preserved their native RGBA8 bytes. The second chart's reference renders agreed byte for byte between dense and paged Photato development at the tested settings. Adobe pixel differences remain.


Xcode built the native app with a macOS 14 deployment target. All 57 selected Camera Raw workflows passed, along with eight core detail and rendering checks and ten Workflow Guide tests. The Guide test now observes the expected AppKit popup row and its outline before cancelling tracking. It allows the existing menu-layout retries to run. Guide product code is identical to build 881. The first revised test harness had a Swift 6 actor-isolation compile error. The working harness keeps timer invalidation after popup tracking returns.

The 75 selected Debug checks and 669 optimized checks per architecture passed. The Intel lane ran under Rosetta. The Workflow Guide test now waits for the existing menu layout to find the highlighted row. The signed Universal macOS 14+ ZIP contains 104,374,070 bytes with SHA-256 `2c6251c5e20f27fa58d6a68822530f6c89d2265f0294a19692f8e324227fc03a`.

**Development progress.** 23d 22h 38m 06s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Local sharpness measurements](CAMERA_RAW_LOCAL_SHARPNESS_CALIBRATION_881.json) · [Qualification and reference measurements](SOURCE_PUBLICATION_882.json).
