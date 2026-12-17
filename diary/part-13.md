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

## December 4, 2026 · Flatten CMYK and Lab layers

Eligible 8- and 16-bit CMYK and Lab stacks now flatten their numerical channels over paper. Native tests matched 16 independently saved Photoshop references, including partly transparent layers. The merged PSD and PSB images retained the same values. The native editor, authenticated API and both Actions job routes passed, with 106 focused tests passing on each architecture. The candidate is local while release testing continues. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--flatten-native-cmyk-and-lab-layers)

## December 4, 2026 · Unchanged edits keep their revision

The idle Layers filter no longer advances the API revision when a request leaves the document unchanged. The opacity and File Info checks cover this behavior. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--keep-the-revision-on-an-unchanged-edit)

## December 4, 2026 · Layer Comps reference restored

Layer Comps and Global Light tests now find their pinned PSD reference in the relocated checkout. All 16 selected tests passed on both architectures. The reference remains local under its upstream terms. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--restore-the-local-psd-reference)

## December 4, 2026 · Faster HDR redraw after Flatten

The editor can display a flattened 32-bit Background directly from its stored pixel tiles. Native tests matched 24 saved Photoshop composites and restored the two original layers with Undo. The live diary and product page link to one another, and the Universal download is build 1015. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--verify-build-1015-and-reuse-the-flattened-background)

## December 4, 2026 · Sharp Drop Shadow pixels

Regional Drop Shadow now uses the same mask rounding as the full render. The tested sharp Multiply shadows over an opaque Background match Photoshop at 8 and 16 bits, including partial transparency, overlap and artwork outside the canvas. The native controls, Undo and authenticated API passed. Reduced Fill, combined masks, soft shadows and the 32-bit blend still need work. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--match-sharp-drop-shadows-in-rgb8-and-rgb16)

## December 4, 2026 · Faster Flatten over transparency

Flatten Image now adds white and writes the final bit depth in the same tile pass. The native command preserved the original composite and Undo on the tested 8-, 16- and 32-bit Drop Shadow images. The public diary and product page link to one another and identify build 1015. The new Flatten work remains local while the full regression has failures. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--verify-diary-links-and-speed-up-the-flatten-matte)

## December 4, 2026 · Open PSDs with legacy Drop Shadow

Photato opens and edits the Drop Shadow in files that keep both Photoshop effects records, and in the tested files that only have the older record. The affected Apply Layer Mask files now match Photoshop’s baked layer bounds and pixels. The shadow pixels in the merged previews still need work. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--open-psds-with-legacy-drop-shadow)

[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Next page](part-12.md)
