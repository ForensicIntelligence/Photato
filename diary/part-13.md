[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Next page](part-12.md)

## December 7, 2026 · Faster RGB Exposure previews

On the 1,200 × 1,200 Apple Silicon test, RGB16 Exposure composition dropped from 236 ms to 16 ms. Apple Silicon and Rosetta produced the same samples as the sequential renderer and matched 18 saved Photoshop controls. All 39 selected Apple Silicon tests passed. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-7-2026--speed-up-editable-exposure-previews)

## December 7, 2026 · Regression triage and Shape Blur

Of 75 previously failing Apple Silicon cases, 53 passed in a focused rerun, 21 failed and one model-dependent test skipped. The full working-copy run recorded 6,549 passes, 22 failures and 16 skips. The one newly failing case passed three isolated reruns. The working copy includes source and test changes after build 1016. Shape Blur’s two triangle failures trace to one edge cell. Its extra weight changes all 73 affected RGB32 samples. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-7-2026--reproduce-build-1016-regressions-and-isolate-shape-blur-coverage)

## December 6, 2026 · Masked Exposure and transparency

Normal Exposure now combines the layer mask and opacity before adjusting the image. It also preserves the alpha of transparent layers beneath it. Destructive Exposure rounds after applying the selection’s byte ratio. All tested RGB8 pixels matched Photoshop, and at least 99.95% of RGB16 pixels matched in each of the three comparison groups. Every alpha sample matched in the transparent PSD and PSB tests. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-6-2026--combine-exposure-masks-and-layer-opacity-on-the-rgb-working-grid)

## December 6, 2026 · Exposure in RGB8 and RGB16

The original RGB16 Exposure files now match Photoshop’s merged samples in PSD and PSB on Apple Silicon and under Rosetta. Across the broader tests, all 6,656 RGB8 pixels matched. More than 99.87% of the tested RGB16 pixels matched at full adjustment opacity on each architecture. Photato now reopens editable Exposure with the tested RGB profiles and blends normal opacity over opaque pixels on the same working grid. The reduced-opacity files matched every RGB8 pixel and 99.95% of RGB16 pixels. Partial masks still differed in that run. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-6-2026--measure-and-implement-integer-exposure)

## December 6, 2026 · HDR Exposure and native test startup

Exposure now preserves negative RGB32 samples. The merged PSD and PSB samples all matched the saved Photoshop reference on Apple Silicon. Rosetta differed by one ULP in 94 of 27,648 samples against the same reference. The RGB16 comparison still failed in that run. The three workflows that crashed in the previous regression passed after Photato's document controller was installed at XCTest startup. The full Apple Silicon run passed 6,492 cases, failed 76 and skipped 15, with no crashes or new failures. The public build is still 1015. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-6-2026--start-native-tests-before-appkit-takes-the-controller-and-preserve-signed-exposure)

## December 4–6, 2026 · Zoom stops and the Grayscale working profile

Photato uses the zoom stops measured on a 3000 × 2000 Photoshop document, through 12,800%. Dot Gain 20% is now a named profile in both job interfaces for new Grayscale documents and supported exports. The optimized checks passed on Apple Silicon and under Rosetta. The full Apple Silicon regression recorded 77 failures, down from 102. The release remains at build 1015. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--match-the-observed-zoom-stops-and-expose-dot-gain-20)

[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Next page](part-12.md)
