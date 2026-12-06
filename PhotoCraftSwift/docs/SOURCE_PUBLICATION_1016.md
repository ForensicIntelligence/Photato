# Photato 1016 handoff qualification

December 6, 2026 · Local branch `handoff/photato-1016` · Public baseline 1015

## Source and desktop scope

This checkpoint records the beta follow-up, native file and compositing work, signed HDR Exposure, the measured RGB8 and RGB16 Exposure transfer, and the project handoff. The beta fixes include update checks, build identification, floating-window ordering and previews, screen modes, resize and zoom behavior, default measurements, and optimizations for visibility and Flatten. The command and output ledgers distinguish individual qualified cases from full workflow coverage. [Developer handoff](../../DEVELOPER_HANDOFF.md) · [Developer diary](DEVELOPMENT_DIARY.md) · [Beta evidence](BETA_FEEDBACK_2026-12-03.md)

## Regression and Photoshop reference comparison

- Optimized Apple Silicon focused run passed 29 of 29. Translated Intel passed 28 of 29. Its strict RGB32 Exposure comparison differs by one ULP in 94 words against the same Apple Silicon Photoshop file. An Intel Photoshop reference remains outstanding.
- The optimized Apple Silicon regression accounted for 6,587 cases. 6,497 passed, 75 failed, 15 skipped, and 0 were interrupted. It identified no new failing test IDs and resolved the previous RGB16 Exposure interchange failure.
- Ordinary masked, transparent and destructive RGB8 Exposure matched 1,024, 2,048 and 512 pixels respectively on each tested architecture. The RGB16 counts are 262,066 of 262,144, 524,156 of 524,288 and 131,012 of 131,072 respectively. All measured transparent alpha words match. The editable comparisons include PSD and PSB.
- Photoshop 2026 desktop workflow parity remains an estimated 55%. The new comparisons qualify specific paths within several existing workflows.

Failure counts by test module

- `PhotoCraftAppTests` · 29
- `PhotoCraftCoreTests` · 7
- `PhotoCraftImagingTests` · 39

[Exact test IDs and regression counts](SOURCE_PUBLICATION_1016.json) · [Exposure references](EXPOSURE_REFERENCES.json) · [Recorded comparisons](DEVLOG.md#december-6-2026--combine-exposure-masks-and-layer-opacity-on-the-rgb-working-grid)

## Universal development preview

The ZIP contains Photato Preview 0.3.0 (1016), bundle ID `ca.forensicintelligence.photato.preview`. Both native slices target macOS 14.0. The extracted app passed strict signature checks across architectures and launched offscreen on Apple Silicon and under Rosetta against the bundled demo. The executable text and constant-data sections match the tested native slices. The local ad hoc preview has no production signing entitlements. Testing on physical Intel hardware and a macOS 14 runtime remains outstanding.

The ZIP is 104,673,375 bytes. Its SHA-256 is `0557c529e8caf62c8e00e655a5eff022d629d3b1c716c99d4223ed71b592898a`. Recorded development time is **28d 8h 52m 59s**. [Machine-readable receipt](SOURCE_PUBLICATION_1016.json)

Public GitHub and the website remain at build 1015 while the release regression is open. [Published source](https://github.com/ForensicIntelligence/Photato/commit/fa199c6defd6411dea59bdc2b179d58c4fe27de9) · [Published diary](https://forensicintelligence.ca/photato/diary.html#dev-step-1015)
