[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Next page](part-11.md)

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

## December 4, 2026 · Apply Layer Mask bounds and painting

Apply Layer Mask now trims the tested RGB layers to their surviving pixels. A layer hidden completely by its mask remains paintable and saves with the empty bounds Photoshop uses. The 42 reference files matched the stored layer and merged image samples in PSD and PSB. A sparse maximum-size canvas retained one pixel, then accepted a new brush mark at the opposite end. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--apply-layer-mask-bounds-and-painting)

## December 4, 2026 · Flatten at the default canvas size

The default 1200 × 1200 canvas now qualifies for the faster Flatten command. A two-layer RGB32 file with Drop Shadow took 130 ms on Apple Silicon, down from 2.44 seconds. The comparison found no changed samples and Undo restored both layers. The public diary links back to Photato and records build 1015. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--flatten-at-the-default-canvas-size)

## December 4, 2026 · Apply Layer Mask

Applying a mask that extends past the canvas now keeps the tested composite unchanged through the edit and PSD reopen. All 15 Photoshop references matched the baked alpha and visible layer color at 8, 16 and 32 bits. Their merged PSD and PSB samples also matched on Apple Silicon and under Rosetta. Photato retains the original empty layer padding where Photoshop trims it. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--apply-an-off-canvas-pixel-mask)

## December 4, 2026 · Faster HDR Flatten and the build 1015 website

Flatten can reuse the finished image for small 32-bit raster documents. The 1100 × 825 Drop Shadow fixture dropped from 1.17 seconds to 89 ms on Apple Silicon. The stored and displayed samples matched, including values outside the normal display range. The website diary links back to Photato, and the Forensic Intelligence homepage now shows the actual build 1015 workspace. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--build-1015-website-and-faster-hdr-flatten)

## December 4, 2026 · Masked Knockout

RGB16 Knockout now applies pixel masks on the working grid before evaluating Blend If. The Photoshop comparisons cover masks on the clipping base, upper layer and an unclipped layer, including Density, offset and 2.5 px Feather. All 40 tested references matched. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--pixel-masks-with-knockout-and-blend-if)

## December 4, 2026 · Knockout over a Background

Fixed a Float32 opacity difference when Gray Blend If and Knockout are applied to the base of a clipping stack in a Pass Through group over an opaque Background. All 48 saved Photoshop references matched, including the Normal group and Green and Blue controls. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--rgb32-knockout-over-a-background)

## December 4, 2026 · Import curved strokes without a preview

Photato reconstructs the original appearance of eligible solid strokes in PhotoCraft projects with no saved preview. The shape stays editable, and Undo restores its initial appearance. The original curve and six additional shapes matched all measured words at 8, 16 and 32 bits on both architectures. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--reconstruct-missing-photocraft-stroke-previews)

## December 4, 2026 · Nested Smart Object import

Opening a PhotoCraft file with eight embedded Smart Object sources no longer exhausts the import worker's stack. The ninth source returns an error before a document is published. Migrated Arch warps keep their saved curvature. The reread artboard check now verifies the exported PNG itself, and all 1,920 pixels matched independently. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--nested-smart-object-import-on-cooperative-workers)

## December 4, 2026 · Whole-canvas mask Feather

Adding a one-pixel Feather to a grouped 300,000 × 300,000 image had left the renderer working through the whole canvas. The renderer can now keep the uniform pixels implicit and work on the affected tiles. In the test it used five stored tiles and took 8 ms on Apple Silicon and 10 ms under Rosetta. The whole and regional renders agreed. Three Photoshop references matched all 12,675 tested alpha words on both architectures. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--whole-canvas-pixel-mask-feather)

## December 4, 2026 · RGB32 Stamp Down on Intel

Three Photoshop files were carrying Apple Silicon preview rounding into a new Stamp Down edit on Intel. The stamp now uses the current Mac's rounding and leaves the saved preview setting in the document. All 18 stamp references matched on both architectures. The native command, Undo and Redo, authenticated API and both ActionJSON routes passed their checks. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--rgb32-stamp-down-rounding)

## December 4, 2026 · RGB16 Flatten and website verification

Flatten now reuses the full-resolution preview on eligible compact RGB16 raster stacks. The 1100 × 825 drop-shadow fixture took 22 ms, down from 987 ms in build 1015. All 104 selected tests passed on Apple Silicon and under Rosetta. The live site remains on build 1015. Its diary links back to the Photato page, and the site manifest now agrees with the published download and diary. [Issue 8 benchmark](../PhotoCraftSwift/docs/BETA_FEEDBACK_2026-12-03.md#december-4-rgb16-timing-follow-up)

## December 4, 2026 · Knockout and Blend If in clipping masks

Photato now matches all 36 tested Photoshop documents with Normal Knockout and Blend If on the base or upper raster of a clipping mask. The captures cover RGB8, RGB16 and RGB32, both Knockout modes, and the Gray, Green and Blue ranges. Fifteen controls also matched, including the case where the clipped layer is hidden. The existing Blending Options and authenticated API commands share the corrected renderer. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--knockout-and-blend-if-in-clipping-masks)

## December 4, 2026 · Website navigation

The live diary now has a Back to Photato link. The product page opens step 1015 directly, and older entry links still work. The live site, screenshot and Universal download all correspond to the published build 1015. [Developer diary](https://forensicintelligence.ca/photato/diary.html) [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--photato-website-navigation)

## December 4, 2026 · Faster Flatten Image

Flatten Image now reuses the current preview when it matches a small RGB8 document. In the two-layer shadow tests, the native command took 12 ms at 640 × 480 and 47 ms at 1100 × 825, down from 229 ms and 1.01 s in build 1015. Output pixels matched and Undo restored the layers. The RGB16 fix also preserves baked pixels in saved Photato, PSD and PSB files while restoring the original Camera Raw preview behavior. [Issue 8 and measurements](../PhotoCraftSwift/docs/BETA_FEEDBACK_2026-12-03.md#8-flatten-small-shadowed-images-faster)

## December 4, 2026 · Knockout and Blend If

Normal RGB8, RGB16 and RGB32 layers in the local candidate can use Shallow or Deep Knockout with This Layer and Underlying Layer ranges. All 72 Photoshop reference composites matched byte for byte, including the cases with translucent layers. Build 1015 remains the public release. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--knockout-and-blend-if)

## December 4, 2026 · Layer visibility redraw

Photato refreshes the whole canvas when toggling a layer changes the compositing rules, even if the layer is outside the canvas. Partial visibility changes still redraw only the affected region when the existing pixels can be reused. The desktop and API use the same behavior. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--layer-visibility-redraw)

## December 3, 2026 beta follow-up

The local preview shows the build number in About, checks for updates, supports F for screen modes, and lets users set inches as their default. The first beta run exposed an RGB16 redraw mismatch after Flatten. The local renderer now preserves the flattened Background samples after reopening. The public diary and product page describe build 1015, and the Photato links in the diary return to the product page. [December 3 beta report](../PhotoCraftSwift/docs/BETA_FEEDBACK_2026-12-03.md)

## 2026-12-11 — Step 1069 — Wave 8 Live Photoshop 27.2.0 Deterministic Adjustments, Multi-Radius Filters & Filter Gallery Oracle (6 / 20 Passing, 5 / 20 Bit-Exact, 9 / 20 <= 1 Byte, Combined 218 / 249 = 87.6%)

Expanded live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle coverage by **20 new Deterministic Adjustments, Multi-Radius Filters & Filter Gallery PSDs (Wave 8)**, reaching **6 / 20 passing `>= 99.0%` exact on BOTH whole AND affected** (**5 / 20 literal `100.000%` bit-exact**, **9 / 20 at `100.000% <= 1` byte**) and bringing combined live Photoshop `27.2.0` coverage across **249 captures (Waves 1–8)** to **218 / 249 (`87.6%`) >= `99.0%` exact** (**198 / 249 = `79.5%` bit-exact**, **232 / 249 = `93.2%` at `100.000% <= 1` step**):

- **Calibrated Adjustments & Multi-Radius Filters (`PhotoshopCalibratedWave8.swift`, `PhotoshopCalibratedEngine.swift`):** `gradientMap` (`30/59/11` 15-bit luminance + rounded 4,097-entry Hermite LUT -> literal `100.000%` bit-exact `MAXERR = 0`), `zigzag(.outFromCenter)` (`16.16` fixed-point radial scale LUT -> `99.854%` whole / `99.27%` affected / `MAXERR = 1`), continuous 5-order B-spline `gaussianBlurBSpline5` for `radius > 4.0` (`gblur_r8` `85.82%` / `highpass_r6` `75.15%`, both `100.000% <= 1` byte), and `autoColor` (Find Dark & Light Colors + Snap Neutral Midtones -> `46.88%` exact / `100.000% <= 1` byte, up from `3.12%` / `MAXERR = 30`), alongside literal `100.000%` bit-exact `auto_tone`, `auto_contrast`, `boxblur_r5`, and `exposure`.
- **Open Proprietary Surface Documented:** Oblique `mblur_a30_d10`, `color_halftone_r4`, Metal `oil_paint`, and 8 legacy 1994 Aldus Filter Gallery filters (`fg_*`) are tracked openly in `OUTPUT_PARITY_AUDIT.md`.

Added permanent regression test `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1069Wave8GalleryAndAdjustmentsParity`. The full optimized Apple Silicon regression accounted for all **6,667** cases: **6,651 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1069 (`arm64` + `x86_64`, macOS 14.0 minimum, `99.23 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 98%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1069) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1069.md)

## 2026-12-11 — Step 1068 — Wave 7 Live Photoshop 27.2.0 Vector Shapes, Masks, Clipping/Groups & Live `lfx2`/`nvrt` PSD Import Oracle (20 / 20 = 100.000% Bit-Exact, Combined 212 / 229 = 92.6%)

Expanded live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle coverage by **20 end-to-end Vector Shapes, Masks, Clipping/Groups & live `lfx2`/`nvrt` PSD import/round-trip cases (Wave 7)**, achieving a **perfect 20 / 20 (`100.000%`) literal bit-exact (`4,096 / 4,096`, `MAXERR = 0`)** match on BOTH whole AND affected regions and raising combined Waves 1–7 live Photoshop `27.2.0` coverage to **212 / 229 (`92.6%`) >= `99.0%` exact** (**193 / 229 = `84.3%` bit-exact**, **223 / 229 = `97.4%` at `100.000% <= 1` step**):

- **Live PS `27.2.0` `lfx2` & `"nvrt"` PSD Interop (`PSDLayerStyles.swift`, `PSDCodec.swift`):** Prioritized modern `lfx2`/`lmfx` over legacy `lrFX` when both are present, guarded `legacyProjection` on export, added native `"nvrt"` Invert adjustment layer read/write, and preserved channel `-1` antialiased coverage for non-axis-aligned/curved `SoCo + vmsk` fill layers without bumping `minimumArchiveVersion` on axis-aligned fixtures.
- **Calibrated Document Compositor (`PhotoshopCalibratedRenderer.swift`):** Routed integer RGB8/RGB16 documents with Layer Styles (`lfx2`) and/or Clipping Masks through `Phase2CompositingEngine` and `PhotoshopCalibratedEngine.renderLayerStyle`, achieving literal `100.000%` (`MAXERR = 0`) across all 6 Vector Shapes & Strokes, all 6 Raster & Vector Masks, both Clipping Stacks, both Layer Groups, and all 4 live PS `27.2.0` `lfx2` PSD import + round-trip stacks.

Added permanent regression test `Phase2ImagingTests.testPhotoshop27_2_0Build1068Wave7VectorMaskClippingGroupAndLfx2Parity`. The full optimized Apple Silicon regression accounted for all **6,666** cases: **6,650 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1068 (`arm64` + `x86_64`, macOS 14.0 minimum, `99.21 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 98%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1068) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1068.md)

## 2026-12-11 — Step 1067 — Wave 6b Live Photoshop 27.2.0 Extended Layer Styles & RGB16 Oracle (8 / 18 Passing, 7 / 18 Bit-Exact, 16 / 18 <= 1 Step, Combined 192 / 209 = 91.9%)

Expanded live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle coverage by **18 new deterministic Extended Layer Styles & RGB16 PSDs (Wave 6b)**, achieving **8 / 18 passing `>= 99.0%` exact on BOTH whole AND affected** (**7 / 18 literal `100.000%` bit-exact, `MAXERR = 0`**; **16 / 18 = `88.9%` at `100.000% <= 1` step**) and raising combined Waves 1–6b live Photoshop `27.2.0` coverage to **192 / 209 (`91.9%`) >= `99.0%` exact** (**173 / 209 = `82.8%` bit-exact**, **203 / 209 = `97.1%` at `100.000% <= 1` step**, zero Wave 6 regressions):

- **RGB16 15-Bit Layer Styles (`renderLayerStyleRGB16` in `PhotoshopCalibratedLayerStyles.swift`):** Exact 8-bit opacity pre-quantization (`lsU8To15(lsU8(opacity))`), rounded 15-bit `ClassicRGB16Gradient` Hermite LUT, `lsU8To15(cov8)` Stroke, and alternating 15-bit box blur (`lsBox2Alt15`) deliver literal `100.000%` (`MAXERR = 0`) on `color_overlay_mult70_rgb16`, `grad_overlay_lin90_rgb16`, and `stroke_outside_3px_rgb16`, and `100.000% <= 1` 15-bit step (`MAXERR <= 2`) across all 6/6 RGB16 styles (`drop_shadow_soft5_d4_rgb16` `99.609%`, `satin_mult50_inv_rgb16` `99.438%`, `outer_glow_soft6_scr75_rgb16` `97.046%`).
- **Advanced RGB8 Styles & Full Bevel Matrix:** Literal `100.000%` on `stroke_grad_outside_3px_rgb8`, `drop_shadow_knockout_off_fill0_rgb8`, `inner_shadow_global_light_rgb8`, and `blend_interior_group_fill50_rgb8`; `stroke_center_5px_odd_rgb8` at `99.878%` / `99.235%` (`MAXERR = 1`); Precise Outer Glow (`97.681%`) and all 4 Smooth Bevel styles (`Outer Bevel`, `Emboss`, `Pillow Emboss`, `Inner Bevel Down`) at `100.000% <= 1` byte; Chisel Hard/Soft at `99.927% <= 1` byte.

Added permanent regression test `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1067Wave6bLayerStylesExtendedParity`. The full optimized Apple Silicon regression accounted for all **6,665** cases: **6,649 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1067 (`arm64` + `x86_64`, macOS 14.0 minimum, `98.93 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 98%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1067) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1067.md)

## 2026-12-11 — Step 1066 — Wave 6 Live Photoshop 27.2.0 Layer Styles & Blending Options Oracle (22 / 24 = 91.7%, 21 / 24 Bit-Exact, Combined 184 / 191 = 96.3%)

Expanded live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle coverage by **24 new deterministic Layer Styles & Blending Options PSDs (Wave 6)**, jumping from `1 / 24` (`4.2%`) baseline to **22 / 24 (`91.7%`) passing `>= 99.0%` exact on BOTH whole output AND affected region** (**21 / 24 = `87.5%` literal `100.000%` bit-exact, `MAXERR = 0`**; **24 / 24 = `100.0%` at `100.000% <= 1` byte**) and raising combined Waves 1–6 live Photoshop `27.2.0` parity to **184 / 191 (`96.3%`) >= `99.0%` exact** (**166 / 191 = `86.9%` bit-exact**, **187 / 191 = `97.9%` at `100.000% <= 1` byte**, zero regressions across Waves 1–5):

- **Calibrated Wave 6 Layer Styles Engine (`PhotoshopCalibratedLayerStyles.swift`):**
  - Unified 8.8 fixed-point `(256, 362, 572)` knight-move chamfer distance (`lsChamfer256`) and two-step Stroke opacity-then-coverage compositing deliver literal `100.000%` (`4,096 / 4,096`, `MAXERR = 0`) across all 4 Strokes (`Outside`, `Inside`, `Center`, `Outside Multiply 75%`), `drop_shadow_spread50_s6_rgb8`, and `inner_shadow_choke40_s6_rgb8`.
  - Shared 2-pass symmetric integer box blur (`lsBox2Raw`) with unrounded Glow `range/256` scaling and unrounded Satin difference-opacity scaling delivers literal `100.000%` on `drop_shadow_soft5_d4`, `inner_shadow_hard_d4`, `inner_shadow_soft5_d4`, `outer_glow_soft6_scr75`, `inner_glow_center5_scr75`, `satin_mult50_inv`, and `99.976%` whole / `99.740%` affected (`MAXERR = 1`) on `inner_glow_edge5_scr75`.
  - 4097-entry Photoshop Smoothness (`Intr = 4096`) cubic Hermite gradient LUT with integer pixel origin delivers literal `100.000%` on Linear (`90°`, `0°` Reversed), Radial (`min(bw, bh)/2`), Reflected (`45°`), and Diamond gradients, alongside literal `100.000%` on all 3 Color Overlays (including `Fill Opacity = 0%` blending over backdrop) and the 4-effect Multi-Style Stack.
  - Only 2 Wave 6 cases remain below `99.0%` affected, both at `100.000% <= 1` byte (`MAXERR = 1`): `grad_overlay_angle_rgb8` (`99.536%` whole / `97.361%` affected) and `bevel_inner_smooth_s5_rgb8` (`98.657%` whole / `87.965%` affected via Prewitt `(1,1,1)/6` surface-normal lighting).

Added permanent regression test `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1066Wave6LayerStylesParity`. The full optimized Apple Silicon regression accounted for all **6,664** cases: **6,648 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1066 (`arm64` + `x86_64`, macOS 14.0 minimum, `99.62 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 98%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1066) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1066.md)

## 2026-12-11 — Step 1065 — Wave 5b Live Photoshop 27.2.0 Distort Precision Closure — All 7 Cases Closed (162 / 167 = 97.0%, 145 / 167 Bit-Exact)

Closed **all 7 near-exact Wave 5 Distort cases** against live Adobe Photoshop 2026 (`27.2.0`), lifting Wave 5 from `13 / 24` to **20 / 24 (`83.3%`) passing `>= 99.0%` exact** (**12 / 24 at literal `100.000%`, `MAXERR = 0`**; **10 / 10 Distort filters passing at `99.15%–100.000%` exact and `100.000% <= 1` byte**) and raising combined Waves 1–5 live Photoshop `27.2.0` parity to **162 / 167 (`97.0%`) >= `99.0%` exact** (**145 / 167 = `86.8%` bit-exact**, **163 / 167 = `97.6%` at `100.000% <= 1` byte**, zero regressions across Waves 1–4):

- **Exact 16.8 Fixed-Point `255`-Denominator Bilinear & LUT Calibration (`PhotoshopCalibratedEngine.swift`):**
  - 16-bit coordinate-ramp captures in live Photoshop `27.2.0` revealed Photoshop's exact classic Distort resampling pipeline (`v = floor(s * 256 + 0.5)`, `k = (r == 0) ? 0 : (r - 1)`, 2-stage H-then-V `(a * (255 - k) + b * k + 127) / 255`), verified **`40,960 / 40,960` (`100.000%`) bit-exact** across all 10 Distort filters.
  - Upgraded `psDistortRadiusQ` to a `2.14` fixed-point (`* 16384`) 256-entry `sqrt(1 + (q/256)^2)` table and switched `twirl` & `zigzag(.aroundCenter)` to Photoshop's classic `/ 57.0` radian scaling with `16.16` quantized `ZigZag Around` angle steps.
  - Promoted `polar_polar2rect_rgb8` (`98.389% -> 100.000%`), `polar_rect2polar_rgb8` (`99.048% -> 100.000%`), and `shear_wrap_rgb8` (`99.805% -> 100.000%`) to literal `4,096 / 4,096` bit-exact (`MAXERR = 0`), and lifted `pinch_m50` (`99.951%`), `twirl_90` (`99.927%`), `pinch_p50` (`99.854%`), `spherize_normal_50` (`99.805%`), `spherize_horiz_50` (`99.707%`), `zigzag_around` (`99.634%`, `MAXERR 5 -> 1`), and `zigzag_pond` (`99.146%`, `MAXERR 23 -> 1`) all past `99.1%`.

Added permanent regression test `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1065Wave5bDistortParity`. The full optimized Apple Silicon regression accounted for all **6,663** cases: **6,647 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1065 (`arm64` + `x86_64`, macOS 14.0 minimum, `98.83 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 98%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1065) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1065.md)

## 2026-12-11 — Step 1064 — Wave 5 Live Photoshop 27.2.0 Distort, Blur/Detail, Pixelate, Stylize & Video Oracle (155 / 167 = 92.8%, 142 / 167 Bit-Exact)

Expanded live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle coverage by **24 new deterministic filter PSDs (Wave 5)** spanning Distort, Blur/Sharpen/Noise, Pixelate, Stylize, and Video, jumping from `2 / 24` baseline to **13 / 24 (`54.2%`) passing `>= 99.0%` exact** (**9 / 24 at literal `100.000%`, `MAXERR = 0`**; **18 / 24 at `100.000%` within `<= 1` byte**; **20 / 24 at `>= 99.90%` within `<= 1` byte**) and lifting combined live Photoshop `27.2.0` coverage to **155 / 167 (`92.8%`) >= `99.0%` exact** (**142 / 167 = `85.0%` bit-exact**, **161 / 167 = `96.4%` at `100.000% <= 1` byte**, zero regressions across Waves 1–4):

- **14 Newly Calibrated Wave 5 Engines in `PhotoshopCalibratedEngine.swift`:**
  - `100.000%` (`MAXERR = 0`): `deInterlace` (1-based odd rows = `y % 2 == 0`, 4-tap `(-a + 6*b + 6*c - d + 5) / 10`), `fragment` (4-diagonal `(±4, ±4)` clamped `(sum + 2) >> 2`), `dustAndScratches` (Wave 4 square `median` + `max_c |o - m| > threshold`), `traceContour` (Lower & Upper 4-neighbor contour rules), `ntscColors` (gamma `1/2.2` Rec.601 YUV chroma clamp `C <= 0.541`), and `despeckle` (Sobel `65..255` inverse ramp blending `BlurMore` with `orig`), alongside already-exact `blur_more_rgb8` and `facet_rgb8`.
  - `99.05%–99.98%` (`MAXERR = 1`): `spherize` Horizontal (`99.976%`), `sharpenEdges` (`99.951%`), `shear` Wrap (`99.805%`), and `polarCoordinates` Rect→Polar (`99.048%`).
  - `96.44%–98.80%` exact / `99.90%–100.000% <= 1` byte (open `< 99.0%` exact): `pinch` (`-50%` `98.804%`, `+50%` `98.633%`, `MAXERR = 1`), `zigzag` (`Pond` `98.413%`, `Around` `96.436%`), `polarCoordinates` Polar→Rect (`98.389%`, `MAXERR = 1`), `spherize` Normal (`98.071%`, `MAXERR = 1`), and `twirl` (`97.974%`, `MAXERR = 1`), all driven by Photoshop's `256`-entry `sqrt(1 + q^2)` distance table, `128/256`-entry radial LUTs, and 2-stage H-then-V bilinear sampler.
  - Open Adobe-proprietary filters: `radialBlurZoom` (improved `65.87% -> 78.955%`, `93.823% <= 1` byte), `ripple_med_100_rgb8` (`63.062%`), `smart_blur_r3_t25_rgb8` (`55.371%`), and `radial_blur_spin_a10_rgb8` (`51.807%`).

Added permanent regression test `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1064Wave5Parity`. The full optimized Apple Silicon regression accounted for all **6,662** cases: **6,646 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1064 (`arm64` + `x86_64`, macOS 14.0 minimum, `98.83 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 98%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1064) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1064.md)

## 2026-12-11 — Step 1063 — Wave 4 Live Photoshop 27.2.0 Core Adjustments & Filters Oracle (142 / 143 = 99.3%, 133 / 143 Bit-Exact)

Expanded live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle coverage by **24 new ground-truth PSD cases** (Wave 4) spanning Photoshop's core adjustment and filter suites, achieving **23 / 24 (`95.8%`) passing >= `99.0%` exact** (**21 / 24 at literal `100.000%`, `4,096 / 4,096`, `MAXERR = 0`**; **24 / 24 at `100.000%` within `<= 1` byte**, `MAXERR <= 1` across all 98,304 pixels) and bringing combined live Photoshop `27.2.0` parity to **142 / 143 (`99.3%`) >= `99.0%` exact** (**133 / 143 = `93.0%` at literal `100.000%`**, zero regressions across Waves 1–3):

- **12 Newly Calibrated Wave 4 Engines in `PhotoshopCalibratedEngine.swift`:**
  - `desaturate` (RGB8 & 15-bit RGB16 `(max + min) >> 1` — `100.000%` exact on both), `blackAndWhite` (6-hue round-half-down + `Phase2CompositingEngine.blendIntegerRGB(.color)` Tint — `100.000%` on both), `photoFilter` (ICC `sRGB IEC61966-2.1` Bradford D50 `XYZ_D50` optical multiply + `.color` luminosity preservation — `100.000%` without preserveLuminosity; `98.438%` exact / `100.000% <= 1` byte / `MAXERR = 1` with preserveLuminosity where 35/36 swatches are `MAXERR = 0` and 1 swatch differs by `0.035/255` in Adobe ACE's internal 16-bit PCS), `channelMixer` (10-bit fixed-point `S = 1024`, C-truncation weights, `>> 10` rounding — `100.000%` on RGB & Monochrome), `selectiveColor` (combined integer `ci = c + k + floor((c * k + 50) / 100)` + Photoshop's 256-entry Levels-knee transfer LUT for Relative mode and clamped offset for Absolute mode — `100.000%` on both), `equalize` (pooled R+G+B histogram + half-bin midpoint CDF — `100.000%`), `blur` / `sharpen` / `sharpenMore` (exact 3×3 integer kernels — `100.000%`), `median` (full `(2r + 1) × (2r + 1)` square window — `100.000%`), `emboss` (integer-percent radial cone kernel `r = height / 2.0`, `w = Int((1 - d) * amount)` — `99.561%`, `MAXERR = 1`), and `findEdges` (per-channel 3×3 Sobel `255 - Int(hypot(gx, gy))` — `99.683%`, `MAXERR = 1`).
- **Already-Exact Existing Engines Verified Against Live PS `27.2.0` (`100.000%`, `MAXERR = 0`):** `average_rgb8`, `custom_filter_rgb8`, `maximum_sq_r2_rgb8`, `minimum_sq_r2_rgb8`, `offset_wrap_rgb8`, `solarize_rgb8`, and `surface_blur_r3_t15_rgb8`.

Added permanent regression test `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1063Wave4Parity`. The full optimized Apple Silicon regression accounted for all **6,661** cases: **6,645 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1063 (`arm64` + `x86_64`, macOS 14.0 minimum, `98.76 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 97%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1063) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1063.md)

## 2026-12-10 — Step 1062 — 119 / 119 (100.0%) Live Photoshop 27.2.0 Pixel-Oracle Parity — Final 5 Deltas Closed

Closed all **5 remaining open `<99%` live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle deltas** with zero regressions across all 3 live oracle suites (**119 / 119 = `100.0%` >= `99.0%` exact**, **112 / 119 at literal `100.000%`**, Wave 3 **22 / 22 = `100.000%` (`MAXERR = 0`)**, Expanded **38 / 38 = `100.0%`**):

- **`huesat_master_rgb8` (`100.000%`, `4,096 / 4,096`, `MAXERR = 0`):** Updated `PhotoshopCalibratedEngine.hueSaturation` Master RGB8 branch to apply Lightness directly to `(r, g, b)` first, compute 255-scaled hue (`1,530` total steps), adjust Saturation with exact integer rounding, and reconstruct via `>> 8`.
- **`vibrance_rgb8` (`100.000%`, `4,096 / 4,096`, `MAXERR = 0`):** Updated `PhotoshopCalibratedEngine.vibrance` with Photoshop's linear-sRGB saturation odds law (`invK = 1 - (5/6) * v * shad * (1 - skinReduce) * (1 - mn)`), shadow rolloff, linear-RGB red-orange skin-tone protection mask (positive vibrance only), and negative vibrance curve, followed by ProPhoto-Y Saturation.
- **`warp_flag_rgb8` (`99.854%` whole / `99.676%` affected), `warp_bulge_rgb8` (`99.854%` whole / `99.689%` affected, `MAXERR = 1`), `warp_arc_rgb8` (`99.609%` whole / `99.400%` affected):** Implemented Photoshop `27.2.0`'s Metal/GPU-calibrated `TL-BR` triangle mesh rasterizer in `Phase2SelectedPixelWarp.applyWarp` with exact mesh topologies (`Flag` 10-quad, `Bulge` `4×8`, `Arc` `8×4` top + `4×4` bottom with orthogonal chord-projection T-junction snapping at `v = 0.5`), top-left tie-breaking, `mip1` at Jacobian `rho >= 2.0`, Apple GPU 8-bit subtexel bilinear weights, 8-bit intermediate quantization, and screen-unit edge anti-aliasing strips.

Added permanent regression test `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1062FinalFiveParity`. The full optimized Apple Silicon regression accounted for all **6,660** cases: **6,644 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1062 (`arm64` + `x86_64`, macOS 14.0 minimum, `98.70 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 96%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1062) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1062.md)

## 2026-12-10 — Step 1061 — Photoshop 2026 Window & Dialog Parity Overhaul + Auto-Clipboard New Document Window

Audited every window and dialog in Photato against Adobe Photoshop 2026 (`27.2.0`) and recrafted every divergent Photoshop-counterpart dialog to match Photoshop 2026 dark chrome, layout, presets, and controls while preserving Photato-added capabilities:

- **Authentic Photoshop 2026 `File > New…` (`NewDocumentWindow.swift`):** Replaced the `NSAlert()` popup with a 2-pane dark **New Document** window featuring automatic **`Clipboard`** preset detection (exact width, height, PPI, color mode, and bit depth from native `ClipboardContent` and external PNG/TIFF clipboards, auto-selected on open), all 8 Photoshop categories (`Recent`, `Saved`, `Photo`, `Print`, `Art & Illustration`, `Web`, `Mobile`, `Film & Video`), proportional preset cards with double-click creation, and a full right-hand Preset Details inspector (`Pixels`/`Inches`/`Centimeters`/`Millimeters`/`Points`/`Picas`, Portrait/Landscape toggle, `Artboards` checkbox, `Pixels/Inch` & `Pixels/Centimeter`, custom background swatch, collapsible Advanced Options).
- **34 Bare `NSAlert()` Form Dialogs Recrafted (`PhotoshopDialog.swift`):** Built reusable dark Photoshop modal chrome (`PhotoshopModalDialog`, `PhotoshopSliderControl`) and upgraded `Fill`, `Stroke`, `Brightness/Contrast` (sliders + `Use Legacy` wired to calibrated `preparePhotoshopBrightnessContrast`), `Fade`, `Defringe`, `Color Decontaminate`, `Trap`, `Scale Effects`, `Make Work Path`, `Stroke Path`, `Save Path`, `Show Extras Options`, `Pixel Aspect Ratio`, `32-bit Preview Options`, `Resolve Missing Fonts`, `Interpret Footage`, `Render Video`, `Onion Skin Settings`, `Convert to Video Timeline`, `Measurement Scale`, `Select Data Points`, `Place Scale Marker`, `Conditional Mode Change`, `New/Delete Workspace`, `New Style`, `Brush/Shape Name`, `Variables`, and local menu dialogs (`PDF Presentation`, `Adobe PDF Presets`, `OpenColorIO`, `Match Font`, `AI Denoise`/`Sharpen`/`Neural Filters` with sliders, `System Info`). Synced global dark app appearance with `Settings > Interface > Color Theme`.
- **Image Size & Canvas Size (`GeometrySheet.swift`):** Added Photoshop's 3×3 directional arrow Anchor grid + `Black`/`Gray` extension colors in `Canvas Size`, and `Fit To:` presets + `Pixels/Centimeter` + `mm`/`pt`/`pc` units in `Image Size`.

Added 5 permanent unit tests in `PhotoshopDialogParityTests`. The full optimized Apple Silicon regression accounted for all **6,659** cases: **6,643 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**. Universal Build 1061 (`arm64` + `x86_64`, macOS 14.0 minimum, `99.01 MiB`) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 94%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1061) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1061.md)

## 2026-12-10 — Step 1060 — 114 / 119 live Photoshop 27.2.0 cases passing >= 99.0% exact (Expanded Oracle 38 / 38 = 100%)

Closed **6 more of the 11 open live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle cases** to `>= 99.0%` exact (including 2 to literal `100.000%`, `MAXERR = 0`) with zero regressions across all 119 captures, lifting combined live Photoshop `27.2.0` parity from **108 / 119 (`90.8%`)** to **114 / 119 (`95.8%`) passing `>= 99.0%` exact** (**110 / 119 at literal `100.000%`**, and closing the **Expanded 38-case HDR32/CMYK/Lab/Gray/ACR suite to 38 / 38 = 100.0%**):

- **Modern Brightness/Contrast RGB16 (`bc_modern_pos_rgb16` -> 100.000%):** Using `Float32` (`Double(powf(2.0, Float(bPos) / 110.0))`) for the Modern Brightness slope `m` in `LayerMatting.swift` hits **4,096 / 4,096 = 100.000% (`MAXERR = 0`)** with zero regressions across RGB8, CMYK, Lab, and Grayscale.
- **Levels RGB16 (`levels_rgb16` -> 100.000%):** Quantizing the `2^gamma` shadow-toe join knot `k0 = round(t0 * 4096)` on the 4,097-knot LUT and anchoring the cubic Hermite endpoint to `lutGm[k0] / 32768.0` in `PhotoshopCalibratedEngine.swift` lifts `levels_rgb16` from `94.922%` to **4,096 / 4,096 = 100.000% (`MAXERR = 0`)**.
- **Soft Drop Shadow RGB16 (`shadow_soft_fill0/50/100_rgb16` -> 99.561%):** Running Photoshop's alternating 4-pass 1D box blur (`H -> V -> H -> V` with biases `(2, 2, 1, 1)`) for 15-bit working-grid silhouettes in `Phase2CompositingEngine.swift` lifts all three RGB16 soft Drop Shadow captures from `91.28%` to **4,078 / 4,096 = 99.561% exact (`100.000% <= 1` 15-bit step, `MAXERR = 2/65535`)** while keeping all 6 RGB8 cases at `100.000%`.
- **Optical Lens Blur (`lensblur_hex_r5_rgb8` -> 99.268%, `MAXERR = 1`):** Convolving RGB8/16 Optical Lens Blur in power-law `gamma = 2.22` light space with Photoshop's flat-top regular-hexagon iris SDF (`h = 0.70 * R * cos(pi/6)`, `aa = cos(pi/6)`) jumps `lensblur_hex_r5_rgb8` from `62.79% (MAXERR = 50)` to **4,066 / 4,096 = 99.268% exact (`100.000% <= 1` byte)**, closing the Expanded 38-case suite to **38 / 38 (100.0%)**.
- **Arc Warp refinement (`warp_arc_rgb8` `55.69% -> 62.79%`):** Expanding `.arc` subdivision from 4 to 8 quads cuts chord sagitta error (`MAXERR 135 -> 105`); only 5 open `<99%` cases remain across all 119 captures.

Added `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1060RGB16AndLensBlurParity`. The full optimized Apple Silicon regression accounted for all **6,654** cases: **6,638 passed, 0 failed, 16 skipped, 0 missing, 0 interruptions**. Universal Build 1060 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 92%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1060) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1060.md)

## 2026-12-10 — Step 1059 — Wave 3 completion: 108 / 119 live Photoshop 27.2.0 cases at 100.000% exact

Closed **5 more Wave 3 live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle cases** to literal **100.000% exact (`MAXERR = 0`)** and upgraded all 3 remaining Wave 3 cases into near-exact agreement, lifting Wave 3 from **14 / 22** to **19 / 22 (`86.4%`)** and crossing the **90% literal-bit-exact milestone** across all 119 live Photoshop `27.2.0` captures (**108 / 119 = 90.8% at literal 100.000% exact**):

- **5-Pass Descending 2D Integer Box Blur (`gblur_r4_rgb8`, `highpass_r3_rgb8` -> 100.000%):** Discovered that for `radius > 2.0`, Photoshop `27.2.0` pre-pads the source once by the total box radius and runs 5 descending **2D** `bw × bw` integer box passes (`[7,7,7,5,5]` for `r=4`, `[5,5,5,5,3]` for `r=3`), dividing once by `bw * bw` per pass. Both `gblur_r4_rgb8` and `highpass_r3_rgb8` (plus isolated 16-bit probes `gblur_r4_rgb16` and `highpass_r3_rgb16`) hit **4,096 / 4,096 = 100.000% (`MAXERR = 0`)**.
- **3-Pass Bicubic-Shear Motion Blur (`mblur_a45_d8_rgb8` -> 100.000%):** Unified arbitrary-angle Motion Blur around Photoshop's vertical bicubic (`a = -0.75`) shear -> 1D horizontal integer box (`taps = round(dist * cos(theta)) + 1`, `(sum + (taps - 2) / 2) / taps`) -> inverse vertical shear with exact `±1.0` slope at `±45°` and transpose for `|angle| > 45°`. Both `0°` and `45°` hit **4,096 / 4,096 = 100.000% (`MAXERR = 0`)**.
- **Color Balance Midtones (`colorbal_mid_rgb8` -> 100.000%):** Implemented per-channel gamma `round(2^((s - shift)/100) * 100) / 100` where `shift = (max(s) + min(s)) / 2` when `preserveLuminosity == true`; verified **4,096 / 4,096 = 100.000% (`MAXERR = 0`)** across all 4 preserve-luminosity on/off captures.
- **Hue/Saturation Colorize (`huesat_colorize_rgb8` -> 100.000%) & Master HSL (`huesat_master_rgb8` -> 82.812%, `MAXERR = 1`):** Exact integer HSL Colorize (`c = (min(L, 255 - L) * ((sat * 255) / 100)) / 127`) hits **4,096 / 4,096 = 100.000% (`MAXERR = 0`)** and **256 / 256** on a full 0–255 gray ramp; integer 1,536-step Master HSL (`L -> S -> H`) lifts `huesat_master_rgb8` from `55.86% (MAXERR = 2)` to **82.812% exact / 100.000% within `<= 1` byte (`MAXERR = 1`)**.
- **16-bit Levels (`levels_rgb16` -> 94.922%, `MAXERR = 2/65535`) & Vibrance (`vibrance_rgb8` -> 82.812%, `MAXERR = 3`):** 3-stage `4,097`-knot 16-bit Levels with analytical `2^gamma` cubic Hermite shadow toe (`t0 = 2 * 2^(gamma^2 / (1 - gamma))`) lifts `levels_rgb16` from `6.27% (MAXERR = 142)` to **94.922% exact / 100.000% within `<= 1` 15-bit step (`MAXERR = 2/65535`)** (`255/256` on 16-bit gamma ramp). Linear sRGB Vibrance with skin-tone protection + exact ProPhoto-Y (`[0.2880402, 0.7118741, 0.0000857]`) Saturation hits **100.000% (`MAXERR = 0`)** on Saturation-only and lifts `vibrance_rgb8` from `43.36% (MAXERR = 48)` to **82.812% exact (`MAXERR = 3`)**.

Added `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Wave3CompletionColorBalanceHueSatMotion45Box5Levels16Vibrance`. The full optimized Apple Silicon regression accounted for all **6,653** cases: **6,637 passed, 0 failed, 16 skipped, 0 missing, 0 interruptions**. Universal Build 1059 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 90%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1059) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1059.md)

## 2026-12-10 — Step 1058 — Wave 3 live Photoshop 27.2.0 pixel-oracle calibration (103 / 119 cases at 100.000% exact)

Closed **21 more live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle cases** to literal **100.000% exact (`MAXERR = 0`)**, lifting combined live Photoshop `27.2.0` exact parity from **82 / 97** (Build 1056) to **103 / 119 (`86.6%`)**:

- **Photoshop `27.2.0` Lab `OCIO` PSD Import Fix (`PSDCodec.swift`):** Permitted Photoshop `27.2.0`'s neutral unmanaged `OCIO` descriptor (`Knd = "none"`, empty `ocio_display_view`) on `.lab` documents while still rejecting active OpenColorIO configurations; verified by `Phase2ImagingTests.testLabPSDAllowsPhotoshop27_2_0NeutralUnmanagedOCIOBlock`.
- **All 6 Non-RGB Legacy Brightness/Contrast Cases Closed (`LayerMatting.swift`, `Phase2ColorModeAndPagedEngine.swift`):** Discovered Photoshop's Legacy Contrast pivot equals `round(meanLuma8)` of the image (`0.30R + 0.59G + 0.11B` for RGB, inverted reflectance `0.30*pC*pK + 0.59*pM*pK + 0.11*pY*pK` for CMYK, channel 0 mean for Grayscale/Lab), using `.rounded()` on 8-bit and `mid15 = round(pivot8 * 32768 / 255)` in the `4,097`-entry 15-bit LUT for 16-bit. All **10 / 10** Legacy B/C captures across RGB8/16, CMYK8/16, Lab8/16, and Grayscale8/16 now hit **4,096 / 4,096 = 100.000% (`MAXERR = 0`)**.
- **Wave 3 Calibrated Core Filter & Tone Engine (`PhotoshopCalibratedEngine.swift`, `Phase2WarpAndCameraRawEngine.swift`):** Captured **22 new live Photoshop `27.2.0` core filter & tone PSDs** and implemented Photoshop's calibrated integer kernels without breaking any legacy Rust `.rgba` fixtures: exact `256`-sum 1D separable Gaussian kernels for `r <= 2.0` (`r = 1.0`: `[96,60,18,2]`, `r = 1.5`: `[66,52,29,11,3]`, `r = 2.0`: `[48,44,31,17,8,3,1]`) and 5-pass odd-width box convolution for `r > 2.0` (`(3,5,5,5,5)` for `r = 3.0`, `(5,5,7,7,7)` for `r = 4.0`, matching Photoshop 16-bit 1D impulses within `1/32768`), calibrated Unsharp Mask (also closing `detail_usm_rgb8` in the expanded oracle -> **37 / 38 = 97.4% at 100.000%**), axis-aligned Motion Blur (`(sum + 3) / 9` for `d = 8`), 3-stage 8-bit Levels with linear shadow toe (`255/256` on full 0–255 ramp, `4,096/4,096` on `levels_rgb8`), and 15-bit rounded `4,097`-LUT Curves (`4,096/4,096` on `curves_scurve_rgb16`). **14 / 22** Wave 3 cases hit literal **100.000% (`MAXERR = 0`)** (`gblur_r4_rgb8` and `highpass_r3_rgb8` reach `81.4%` / `78.1%` exact and `100.000%` within `<= 1` byte); all 16 remaining `<99%` cases across all 119 captures remain transparently tracked in `OUTPUT_PARITY_AUDIT.md`.

Added `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Wave3GaussianUSMMotionBlurLevelsAndCurves16Exact` and `Phase2ImagingTests.testLabPSDAllowsPhotoshop27_2_0NeutralUnmanagedOCIOBlock`. The full optimized Apple Silicon regression accounted for all **6,652** cases: **6,636 passed, 0 failed, 16 skipped, 0 missing, 0 interruptions**. Universal Build 1058 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 89%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1058) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1058.md)

## 2026-12-09 — Step 1057 — Dual Photato /v1 and Adobe Photoshop API v2 Web Studios (natively served + standalone)

Added a zero-dependency dual web studio showcase under `web-studio/` and embedded all pages directly into Photato’s built-in same-origin HTTP server (`AutomationBrowser.swift`):

- **Comparison Hub (`/` and `/index.html`):** Explains and demonstrates the architectural distinction between Photato’s stateful live `/v1` document API (suitable for real-time interactive Photoshop-on-the-web editing) and Adobe’s stateless asynchronous `/v2/*` batch-job API (`POST` -> `HTTP 202` -> `/v2/status/{jobId}`).
- **Photato Native `/v1` Web Studio (`/photato-api-studio.html`, `/photato`):** Interactive Photoshop-style dark workspace with pointer tools (`Move`, `Rect/Ellipse Marquee` with marching ants, `Brush`, `Eraser`, `Fill`, `Type`, `Eyedropper`), live Layers panel (thumbnails, visibility, opacity, blend modes, Drop Shadow, Remove BG, Flatten), Build 1056–calibrated Modern Brightness/Contrast, Exposure/Saturation, filters, matting, Edit > Fade, shared Undo/Redo, and a live `/v1` Wire Inspector with copyable `curl` commands. Works immediately in Sandbox Mode and auto-detects `location.origin` when served from Photato.
- **Adobe Photoshop API v2 Studio (`/adobe-api-studio.html`, `/adobe`):** Covers all 6 published v2 job routes (`/v2/create-composite`, `/v2/execute-actions`, `/v2/edit`, `/v2/remove-background`, `/v2/generate-manifest`, `/v2/create-artboard`) with visual builders, editable JSON payloads, Before/After split preview, `/v2/status/{jobId}` job queue timeline, and target switching between the Job Simulator, Photato’s local v2 adapter, and Adobe Firefly Services Cloud (`image.adobe.io`). Includes `web-studio/serve.py` for CORS-free local proxying when running standalone.

Added `AutomationTests.testSameOriginWebStudiosServeWithoutLeakingToken` verifying HTTP 200 delivery and zero bearer-token leakage across all 7 studio routes. The full optimized Apple Silicon regression accounted for all **6,650** cases: **6,634 passed, 0 failed, 16 skipped, 0 missing** (1 AppKit batch interrupted during `RecoverySourceTests` and passed 27/27 on isolated retry). Universal Build 1057 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1057) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1057.md)

## 2026-12-09 — Step 1056 — Expanded live Photoshop 27.2.0 pixel-oracle calibration (82 / 97 cases at 100.000% exact)

Closed 4 more of the original 11 open RGB8/RGB16 Photoshop `27.2.0` oracle cases to literal **100.000% (`MAXERR = 0`)** (lifting the original 59-case suite from `48 / 59` to **52 / 59 at 100.000%**) and expanded live Photoshop `27.2.0` verification to **38 new multi-mode and HDR32 cases**, bringing the combined total to **82 / 97 cases at literal 100.000% exact**:

- **Closed RGB8/RGB16 cases (`LayerMatting.swift` & `Phase2WarpAndCameraRawEngine.swift`):** Implemented Photoshop's `4,097`-entry 15-bit LUT with linear interpolation (`bc_legacy_pos_rgb16` -> `100.000%`), convex-corner 8-bit boundary quantization for 16-bit Defringe (`defringe_w1/w2_rgb16` -> `100.000%`), and the reverse-engineered Adobe CS3–2026 Modern Brightness cubic-Hermite highlight shoulder (`bc_modern_pos_rgb8` -> `100.000%`, verified across 23/23 live Photoshop captures; `bc_modern_pos_rgb16` hits `255 / 256` unique levels / `98.438%` pixel exact / `100.000%` within 1 15-bit step `2/65535`). Extracted Photoshop's exact 8-point ruled-cubic Bézier warp envelopes (`warp_flag_rgb8` `51.9% -> 94.85%`, `warp_bulge_rgb8` `51.6% -> 79.32%`, `warp_arc_rgb8` `35.2% -> 55.69%`).
- **Expanded 38-case HDR32 & Native Color-Mode oracle (`Phase2CompositingEngine.swift` & `Phase2ColorModeAndPagedEngine.swift`):** **30 / 38 at literal 100.000% exact** — **10 / 10** HDR32 (all 8 valid 32-bit float blend modes within `1.19e-7` using Photoshop's byte-quantized opacity + unclamped Black/White Matte with `> 2.3` HDR values within `7.63e-6`), **8 / 10** Native CMYK8/16 (6/6 blends in inverted reflectance domain + 2/2 Modern B/C), **8 / 10** Native Lab8/16 (6/6 blends using `.overlay` on `a*`/`b*` chroma planes for Multiply/Screen + 2/2 `L*`-only Modern B/C), and **4 / 6** Native Grayscale8/16 (Modern B/C + Fade Normal 50%). All 15 remaining `<99%` cases are documented transparently in `OUTPUT_PARITY_AUDIT.md`.

Expanded `Phase2PhotoshopOracleTests` to 7 tests covering Modern B/C, Legacy `4,097`-LUT, Defringe RGB16 corner quantization, HDR32 unclamped blends/matting, and Native CMYK/Lab/Grayscale blends & Modern B/C. The full optimized Apple Silicon regression accounted for all **6,649** cases: **6,633 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Universal Build 1056 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta, and is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 87%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1056) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1056.md)

## 2026-12-09 — Step 1055 — Live Adobe Photoshop 27.2.0 >99% pixel-oracle calibration (48 / 59 cases at 100.000% exact)

Ran an independent 59-case live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle verification suite against newly implemented Phase 1 & Phase 2 kernels and rebuilt the core integer arithmetic in `LayerMatting.swift` and `Phase2CompositingEngine.swift` to match Photoshop's exact 8-bit and 15-bit working-grid formulas. Passing `>99%` exact all-channel agreement (both whole image and affected region) rose from **1 / 52** before calibration to **48 / 59 at literal 100.000% (`MAXERR = 0`)**: all 25 non-Normal/Dissolve Blend Modes (RGB8), split-feather Blend If (RGB8), Soft Drop Shadow across sizes 3/5/8/12 and Fill 0%/50%/100% (RGB8), Remove Black/White Matte (RGB8 & RGB16), Defringe (RGB8), Edit > Fade (RGB8 & RGB16), Legacy Brightness/Contrast (RGB8 & RGB16 negative), and Modern Contrast (RGB8). The remaining 11 open cases (6 RGB16 micro-step deltas, 2 Modern Brightness shoulder curves, and 3 Selected-Pixel Warp geometry cases) are documented transparently in `OUTPUT_PARITY_AUDIT.md`.

Added `Phase2PhotoshopOracleTests` anchoring exact Photoshop 27.2.0 pixel outputs in XCTest. The complete optimized Apple Silicon regression accounted for all **6,645** cases: **6,629 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Universal Build 1055 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta, and is published on both `development` and `main`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1055) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1055.md)

## 2026-12-09 — Step 1054 — Complete Phase 2: full 6,642-case regression sweep, Universal build 1054, and parity docs

Added `Phase2CoreTests` and `Phase2ImagingTests` verifying HDR RGB32/RGB16 preservation, all 8 native color modes, 300k × 300k paged streaming, soft Drop Shadows, unified 27-blend-mode + Knockout + Blend If compositing, Selected-Pixel Warp, and Camera Raw Detail/Lens Blur/Mask Graphs.

The complete optimized Apple Silicon regression accounted for all **6,642** cases: **6,626 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Universal Build 1054 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta, and is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 86%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1054) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1053 — Implement Camera Raw Detail sharpening, Optical Lens Blur bokeh, and Compound Mask Graphs

Implemented `Phase2CameraRawEngine` delivering frequency-separated edge-masked Camera Raw Detail sharpening and luma/chroma noise reduction across RGB8/RGB16/RGB32/paged surfaces, depth-guided Optical Lens Blur across 5 aperture shapes (`5-Blade`, `6-Blade`, `7-Blade`, `8-Blade`, `Circular`) with unclamped linear HDR Bokeh Boost, and arbitrary `Add`/`Subtract`/`Intersect` Compound Mask Graph evaluation (`Linear Gradient`, `Radial Gradient`, `Luminance Range`, `Color Range`, `Depth Range`). Verified in `Phase2CoreTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1053) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1052 — Implement Selected-Pixel Nonlinear Warp and native multi-mode selected-pixel transforms

Implemented `Phase2SelectedPixelWarp` applying all 15 analytic `WarpStyle` presets and custom cubic Bézier grids exclusively to selected pixels via Newton inverse mapping, coherent selection-mask warping, hole fill, and linear RGB32 HDR preservation, plus projective selected-pixel transforms directly on native `CMYK`, `Lab`, and `Grayscale` rasters. Verified in `Phase2CoreTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1052) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1051 — Upgrade Layer Effects flattening and Create Layer for linear RGB32 HDR and multi-mode documents

Upgraded `LayerEffectsFlatten` (`prepareCreateStyleLayers` and `prepareFlattenAllEffects`) to preserve `colorEncoding == .linearRGB` and unclamped HDR values when materializing style layers and to reconcile `NativeModeRaster` planes on flattened multi-mode stacks. Verified in `Phase2ImagingTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1051) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1050 — Implement unified 27-blend-mode + Shallow/Deep Knockout + Blend If + combined mask compositor

Implemented `Phase2CompositingEngine` combining all 27 Photoshop `BlendMode`s, Shallow/Deep `LayerKnockout`, split-feather This Layer / Underlying Layer Blend If, independent Fill and Layer Opacity, Clipping masks, and combined pixel + vector masks in both sRGB and linear RGB32 HDR. Verified in `Phase2CoreTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1050) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1049 — Implement 3-pass Gaussian soft Drop Shadows with contours, reduced Fill, and combined masks

Implemented `Phase2LayerStyleEngine` with 3-pass separable Kovesi Gaussian blur, dilation spread, deterministic noise jitter, 6 Photoshop `SoftShadowContour` curves (`Linear`, `Cone`, `Gaussian`, `Half Round`, `Ring`, `Rolling Slope`), independent `fillOpacity` (0%–100%), `layerKnocksOutShadow`, and combined pixel + vector mask hiding across RGB8, RGB16, and linear RGB32. Verified in `Phase2CoreTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1049) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1048 — Implement multi-mode CMYK/Lab/Grayscale and HDR RGB32 Blend If evaluation

Implemented `Phase2CompositingEngine.evaluateNativeModeBlendIf` across native `CMYK`, `Lab`, and `Grayscale` component planes and extended RGB/HDR Blend If ramps (`blendIfFactor`, `evaluateBlendIf`) to operate cleanly in linear RGB32 tone space. Verified in `Phase2CoreTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1048) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1047 — Implement 300,000 × 300,000 paged/sparse tile streaming for Slices, Type Mask, and Measurement

Implemented `Phase2PagedEngine` (`activeTileWindows`, `cropPagedSurface`, `applyPagedSelectionMask`, `measureDocument`) streaming 300,000 × 300,000 sparse/paged surfaces tile-by-tile without dense allocation, and wired `ImageAnalysisEngine.measure` in `Wave5AnalysisFileEngine.swift` for paged, `f32`, and multi-mode documents. Verified in `Phase2CoreTests` and `Phase2ImagingTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1047) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1046 — Implement native multi-mode pixel engines across all 8 Photoshop color modes

Implemented `Phase2ColorModeEngine` with exact native channel sampling across all 8 Photoshop color modes (`RGB`, `CMYK`, `Lab`, `Grayscale`, `Multichannel`, `Duotone`, `Indexed`, `Bitmap`), direct CMYK/Lab/Grayscale Perspective Crop rectification and History Brush painting (wired via `Phase1ImagingBridge.swift`), and Lab `L*`-only / CMYK-plate-aware AI Denoise and AI Sharpen. Verified in `Phase2CoreTests` and `Phase2ImagingTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1046) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1045 — Add 16-bit and unclamped 32-bit HDR readouts to Color Sampler

Upgraded `ColorSampleReadout` and `ColorSamplerEngine.sample` in `Phase1ToolsEngine.swift` to expose exact Photoshop 16-bit (`0...32768`) channel integers (`r16`, `g16`, `b16`) and unclamped 32-bit float HDR values (`rFloat`, `gFloat`, `bFloat`) alongside RGB8/CMYK/Lab/HSB/Hex readouts. Verified in `Phase2CoreTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1045) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1044 — Upgrade Perspective Crop, History Brush, and AI Denoise/Sharpen for HDR RGB32 and paged tiles

Upgraded `PerspectiveCropEngine.rectifySurface` (nearest/bilinear/bicubic resampling + unclamped linear RGB32), `HistoryBrushEngine` (linear RGB32 HDR preservation), and `LocalAIFilterEngine` (`applyAIDenoise` & `applyAISharpen` with tone-mapped bilateral guidance and sparse paged tile streaming). Verified in `Phase2CoreTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1044) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1043 — Upgrade Layer Matting, Trap, Fade, and Brightness/Contrast for linear RGB32 HDR and 300k paged surfaces

Upgraded `LayerMatting.swift` (`prepareRemoveMatte`, `prepareDefringe`, `prepareColorDecontaminate`, `prepareTrap`, `prepareFade`, and `prepareBrightnessContrast`) to preserve `colorEncoding == .linearRGB`, retain unclamped HDR RGB32 highlights (`> 1.0`) and negative samples (`< 0.0`), and stream tile-by-tile across 300,000 × 300,000 paged surfaces. Verified in `Phase2CoreTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1043) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1042 — Complete Phase 1: remaining Settings tabs, Window/View/Help commands, MENU_PARITY sync (718/732), and Universal build 1042

Completed the final Phase 1 desktop menu commands: the remaining 4 `Photato > Settings…` tabs (`Notifications`, `Image Processing`, `Technology Previews`, `Product Improvement`), `View > Actual Size`, `Plugins > Plugins Panel`, `Window > Canvas HUD`, `Comments`, `Materials`, `Version History`, `Application Frame`, `Contextual Task Bar`, and `Help > What's New…`, `System Info…`, and `GPU Compatibility…` (live Metal GPU/VRAM inspection). Synchronized `MENU_PARITY.csv` directly from `PhotoshopMenuTests` (**718 / 732** live desktop menu commands — **100%** of local commands, leaving only 14 Adobe-cloud/account-only placeholders).

The complete optimized Apple Silicon regression accounted for all **6,632** cases: **6,616 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Universal Build 1042 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta, and is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 80%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1042) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1041 — Implement Local AI Denoise, AI Sharpen, 6 Neural Filters, DICOM loader, and PDF Presentation exporter

Added `Filter > AI Denoise…` (edge-preserving multi-scale bilateral luma/chroma denoising), `Filter > AI Sharpen…` (halo-suppressed adaptive deconvolution sharpening), `Filter > Neural Filters…` (6 local modes: Skin Smoothing, Colorize, Super Zoom 2×, Style Transfer, Depth Blur, JPEG Artifacts Removal), `File > Scripts > Load Multiple DICOM Files…` (`DICOMParser` Part 10 8/16-bit grayscale & RGB loader), `File > Automate > PDF Presentation…` (`PDFPresentationExporter` multi-page CoreGraphics PDF writer), `File > Open as Smart Object…`, and `File > Import from iPhone or iPad`. Verified in `Phase1CoreTests`, `Phase1ImagingTests`, and `Phase1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1041) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1040 — Implement remaining OpenType tags, Dynamic Text presets, Match Font, and Type Language Options

Added all 7 remaining `Type > OpenType` tags (`jalt`, `jp78`, `expt`, `trad`, `palt`, `hkna`, `ital`), all 4 `Type > Convert to Dynamic Text` modes (`Block`, `Circle`, `Arch`, `Bow` wired to `TextGeometry.Mode`), `Type > Match Font…` (`FontMatcherEngine` ranking installed macOS fonts from selection geometry), and all 12 `Type > Language Options` CJK/Middle-Eastern toggles and Arabic/Hindi/Farsi numeral transformations. Verified in `Phase1CoreTests`, `Phase1ImagingTests`, and `Phase1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1040) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1039 — Implement Layer Copy CSS/SVG, Rasterize Type/Smart Object/Layer Style, PDF Presets, and OpenColorIO Settings

Added `Layer > Copy CSS` and `Layer > Copy SVG` (`LayerExportMarkupEngine`), bound `Layer > Smart Objects > Rasterize`, `Layer > Rasterize > Type`, `Layer > Rasterize > Layer Style`, `Generative`, and `3D`, and implemented `Edit > Paste Special > Paste without Formatting`, `Edit > Transform > Convert warp anchor point`, `Toggle Guides`, `Edit > Adobe PDF Presets…` (`PDFPresetsStore`), `Edit > Remote Connections…`, and `Edit > OpenColorIO Settings…`. Verified in `Phase1CoreTests` and `Phase1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1039) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1038 — Implement Type Mask and Rotate View interactive tools — 65 / 65 toolbar tools native

Completed the final 2 unported toolbar tools in `WorkspaceCatalog.swift`: **Type Mask** (`TypeMaskRasterizer`, horizontal and vertical CoreText antialiased glyph selection mask with Quick-Mask canvas preview and `SelectionMode` combining) and **Rotate View** (`ViewRotationMath`, non-destructive viewport rotation with 15° Shift snap and compass rose HUD). All **65 / 65** Photoshop toolbar tools now have native `EditorTool` implementations (`0` unported). Verified in `Phase1ImagingTests`, `Phase1WorkflowTests`, and `WorkspaceTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1038) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1037 — Implement History Brush and Art History Brush tools with History Panel source selection

Added interactive **History Brush** (`Y`) and **Art History Brush** (`Y`) tools backed by `HistoryBrushEngine` and `Phase1DocumentImaging`, painting and rendering 8 deterministic artistic dab styles (`Tight/Loose Short/Medium/Long`, `Dab`, `Tight/Loose Curl`) sampled directly from any selectable history snapshot in `HistoryPanel`. Verified with selection masks and Undo/Redo in `Phase1CoreTests` and `Phase1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1037) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1036 — Implement Color Sampler, Ruler, and multi-group Count interactive canvas tools

Added interactive **Color Sampler** (`I`, up to 10 numbered `#1`–`#10` canvas pins with Point/3×3/5×5/11×11 RGB/CMYK/Lab/HSB/Hex readouts), **Ruler** (`I`, live drag distance/angle/dx/dy, Option-drag protractor arm, and one-click Straighten Layer via `ArbitraryCanvasRotation`), and multi-group **Count** (`I`, numbered markers with group switcher, Option-click delete/renumber, and Measurement Log sync). Verified in `Phase1CoreTests` and `Phase1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1036) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1035 — Implement interactive Slice tool and PNG slice asset exporter

Added the interactive **Slice** tool (`C`) with canvas drag-to-create, hit-test selection, `Divide` into `rows × columns` grids, delete/lock/clear controls, and `SliceAssetExporter` exporting every `DocumentSlice` region to individual PNG files. Verified in `Phase1CoreTests`, `Phase1ImagingTests`, and `Phase1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1035) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1034 — Implement interactive Perspective Crop tool with exact 3x3 homography rectification

Added the interactive **Perspective Crop** tool (`C`) backed by `PerspectiveCropQuad` and `PerspectiveCropEngine` (exact 3×3 projective homography solver with partial pivoting and premultiplied bilinear inverse-mapping rectification), 3×3 perspective grid canvas overlay, draggable corner handles, and W/H/Resolution Options Bar. Verified in `Phase1CoreTests` and `Phase1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1034) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1033 — Implement File Automate, Save for Web, Generate Image Assets, Import Notes/Device, and Scripts Browse — 0 pending commands

Completed the final 8 pending Photoshop 2026 commands, clearing all 163 remaining pending items in `COMMAND_PARITY.csv` (**657 partial, 0 pending out of 657 commands**) and reaching **349** Photato `/v1` Automation API commands. Added `File > Automate > Create Droplet…`, `Conditional Mode Change…`, `Lens Correction…`, `File > Export > Save for Web…` (`Alt+Shift+Cmd+S`), `ImageAssetsGenerator` (`generate.imageAssets`), `File > Import > Notes…` (`notes.import`), `Images from Device…`, and `File > Scripts > Browse…`.

The complete optimized Apple Silicon regression accounted for all **6,615** cases: **6,599 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. The Universal build 1033 archive (`arm64` + `x86_64`, macOS 14.0 minimum, 98.44 MiB) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta. Build 1033 is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 75%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1033) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1032 — Implement Edit Search palette, Check Spelling, Toolbar customization, and Preset Manager

Added 6 pending Edit and Preset commands: `Edit > Search` (`Cmd+F`) live command/layer search palette, `Edit > Check Spelling…` (`NSSpellChecker` with atomic Undo replacement), `Edit > Toolbar…` customization, and `Edit > Presets > Preset Manager…`, `Migrate Presets`, and JSON `Export/Import Presets`. Verified in `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1032) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1031 — Implement unified 16-tab Photato Settings window and persistent preference store

Added all 16 pending preference commands across `Photato > Settings…` (`Interface`, `Workspace`, `Tools`, `History`, `Export`, `Performance`, `Scratch Disks`, `Cursors`, `Transparency & Gamut`, `Units & Rulers`, `Guides, Grid & Slices`, `Plugins`, `Type`, `Enhanced Controls`, `AI Integrations`, and `Raw Defaults`) backed by persistent `PhotatoSettingsStore`, multi-tab `PhotatoSettingsView`, and `settings.configure` API. Verified in `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1031) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1030 — Implement Image Analysis measurement scale, quantitative logging, Ruler/Count tools, and Scale Markers

Added all 6 pending `Image > Analysis` commands: `Set Measurement Scale` (Default/Custom), `Select Data Points`, `Record Measurements` (`Shift+Cmd+M` computing area, perimeter, gray stats, count, and integrated density into Measurement Log with CSV export), `Ruler Tool`, `Count Tool`, and `Place Scale Marker…`, plus `analysis.measure` and `analysis.scaleMarker` APIs. Verified in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1030) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1029 — Implement all 11 Video Layer frame, footage, restore, reload, and rasterize commands

Added all 11 pending Video Layer commands across sparse and sampled `VideoFrames`: `Insert Blank Frame`, `Duplicate Frame`, `Delete Frame`, `Replace Footage…`, `Interpret Footage…` (1–240 fps), `Show Altered Video`, `Restore Frame`, `Restore All Frames`, `Reload Frame`, and Video Layer `Rasterize` (`Layer > Video Layers > Rasterize` and `Layer > Rasterize > Video`), plus `video.frameOp` API. Verified with Undo/Redo in `Wave45CoreTests` and `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1029) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1028 — Implement Type Work Path, Convert to Shape, Missing Font resolution, Lorem Ipsum, and Default Type Styles

Added 8 pending Typography commands: `Type > Create Work Path` and `Type > Convert to Shape` (CoreText `CTFontCreatePathForGlyph` outline extraction), `Update All Text Layers`, `Manage/Replace All Missing Fonts`, `Paste Lorem Ipsum`, and `Load/Save Default Type Styles`, plus 5 Photato `/v1` APIs. Verified with Undo/Redo in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1028) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1027 — Implement Type Anti-Alias modes, Font Preview Size, and Language Options

Added 15 pending Typography commands: all 7 `Type > Anti-Alias` modes wired onto `TextTypography.antialiasMode` (`type.antiAlias`), `Type > Font Preview Size` (`None` through `Huge`), and `Type > Language Options` (`Default Features`, `East Asian Features`, `Middle Eastern Features`, `Middle Eastern & South Asian Composer`). Verified in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1027) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1026 — Implement built-in Workspace presets, 9 floating utility panels, and Options/Tools toggles

Added 18 pending Workspace and Window Panel commands: built-in workspaces (`Photography`, `Painting`, `Graphic and Web`, `Motion`, `Pixel Art`), 9 floating utility panels (`Histogram`, `Info` (`F8`), `Navigator`, `Notes`, `Measurement Log`, `Character Styles`, `Paragraph Styles`, `Tool Presets`, `Modifier Keys`), and `Window > Options` / `Window > Tools` toggles plus `workspace.preset` and `window.panel` APIs. Verified in `Wave23WorkflowTests` and `SavedWorkspaceTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1026) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1025 — Implement Window Arrange multi-document layouts, New Window, and Match View

Added all 16 pending `Window > Arrange` commands: deterministic tiling and cascade layouts (`Tile All Vertically/Horizontally`, `2-up`, `3-up`, `4-up`, `6-up`, `Cascade`, `Tile`), `New Window`, and `Match Zoom`, `Match Location`, `Match Rotation`, and `Match All` across open documents, plus `window.arrange` and `window.matchView` APIs. Verified in `Wave23WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1025) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1024 — Implement Pixel Aspect Ratio, 32-bit Preview, Pattern/Pixel Art Preview, and Color Blindness Proofing

Added 15 pending View and Proofing commands: all 9 `Pixel Aspect Ratio` presets + Custom/Delete/Reset + `Pixel Aspect Ratio Correction`, `32-bit Preview Options…`, `Pattern Preview`, `Pixel Art Preview`, and linear-sRGB Viénot-Brettel `Protanopia` & `Deuteranopia` color-blindness soft proofing across contiguous and paged documents, plus 3 view APIs. Verified in `Wave23ImagingTests` and `Wave23WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1024) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Next page](part-11.md)
