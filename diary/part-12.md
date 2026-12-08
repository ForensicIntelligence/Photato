[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Next page](part-11.md)

## December 7, 2026 · Faster RGB Exposure previews

On the 1,200 × 1,200 Apple Silicon test, RGB16 Exposure composition dropped from 236 ms to 16 ms. Apple Silicon and Rosetta produced the same samples as the sequential renderer and matched 18 saved Photoshop controls. All 39 selected Apple Silicon tests passed. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-7-2026--speed-up-editable-exposure-previews)

## December 7, 2026 · Regression triage and Shape Blur

Of 75 previously failing Apple Silicon cases, 53 passed in a focused rerun, 21 failed and one model-dependent test skipped. The full working-copy run recorded 6,549 passes, 22 failures and 16 skips. The one newly failing case passed three isolated reruns. The working copy includes source and test changes after build 1016. Shape Blur’s two triangle failures trace to one edge cell. Its extra weight changes all 73 affected RGB32 samples. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-7-2026--reproduce-build-1016-regressions-and-isolate-shape-blur-coverage)

## December 6, 2026 · Masked Exposure and transparency

Normal Exposure now combines the layer mask and opacity before adjusting the image. It also preserves the alpha of transparent layers beneath it. Destructive Exposure rounds after applying the selection’s byte ratio. All tested RGB8 pixels matched Photoshop, and at least 99.95% of RGB16 pixels matched in each of the three comparison groups. Every alpha sample matched in the transparent PSD and PSB tests. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-6-2026--combine-exposure-masks-and-layer-opacity-on-the-rgb-working-grid)

[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Next page](part-11.md)
