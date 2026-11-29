# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **882** · The 10 most recent entries, newest first.

## 2026-11-29 — Step 882 — Improve Camera Raw sharpening at common Amount settings

Photato improves detail at common sharpening strengths and limits the strongest corrections on edges. Mean RGB8 error on the independent chart fell from 1.252 to 0.695 at Amount 42 and from 3.024 to 1.372 at Amount 85. The Radius 1.4, Detail 60 and Masking 40 result still needs work. Mean error on that case rose from 1.312 to 1.331.

The 75 selected Debug checks and 669 optimized checks per architecture passed. The Intel lane ran under Rosetta. The Workflow Guide test now waits for the existing menu layout to find the highlighted row. The signed Universal macOS 14+ ZIP contains 104,374,070 bytes with SHA-256 `2c6251c5e20f27fa58d6a68822530f6c89d2265f0294a19692f8e324227fc03a`.

**Development progress.** 23d 22h 38m 06s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-882) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_882.md).

## 2026-11-29 — Step 881 — Calibrate local sharpening and softening

The next renderer pooled overlapping masks, suppressed global sharpening to −50, and added softening below −50. Thirteen of 15 local mask comparisons improved. A 36.04-megapixel render retained seven stored tiles after the sparse-storage repair. Optimized Apple Silicon passed 668 selected checks. The Intel runs each recorded 667 of 668 because the Workflow Guide menu highlight could miss the test's fixed sampling time.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-881).

## 2026-11-29 — Step 880 — Test signed Sharpness in native Camera Raw masks

The native workspace, XMP and API carried signed local Sharpness. Initial output softened too early and kept too much global sharpening inside negative masks. Adobe references exposed both errors.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-880).

## 2026-11-29 — Step 879 — Keep large Camera Raw masks sparse

A narrow Camera Raw gradient can edit part of a large image while the rest stays in its original compact storage. Completely off-frame single linear gradients skip their correction. The same change covers desktop Camera Raw, editable Smart Filters, and the authenticated Photato API.

On a 36.14-megapixel RGB16 test, all 289,120,000 output bytes matched build 878. The layer retained 19 explicit tiles instead of 9,144. Mapped backing for the result fell from 599,261,184 bytes to 1,245,184. The comparison covers the Photato storage change. Photoshop local adjustment output differences remain open.

Xcode built the app and all 52 selected Debug methods passed. Both optimized builds passed 664 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,324,567 bytes with SHA-256 `2198e50a74c2fec760b242c73234823ab27e88d05289c0e869a84026713337a4`.

**Development progress.** 23d 20h 54m 06s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-879) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_879.md).

## 2026-11-29 — Step 878 — Add Texture, Clarity, and Dehaze to Camera Raw masks

Texture, Clarity, and Dehaze now work inside an editable Camera Raw mask on an original-backed RAW photo or a rendered RGB layer. Photato's API uses the same rendering and Undo behavior. Supported Adobe XMP can carry the new settings. Native archives with those editable fields require version 114.

A preset authored in Photoshop 2026 27.2.0 / Camera Raw 18.1.1 set Texture +24, Clarity −31 and Dehaze +47 on an owned gradient chart. Photato preserved all 82,944 RGB channel values outside the mask. The comparison found mean RGB8 differences of 9.01 levels in the fully covered band and 3.44 levels through the feather, with peaks of 26 and 95. Independent single-effect references and equivalent affected pixels remain open. Adobe Photoshop API v2 has no counterpart for this local mask payload.

Xcode built the app and all 51 selected Debug methods passed. Both optimized builds passed 663 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,318,192 bytes with SHA-256 `61ef1b4d112a7882ce9abb0f9c813862636b984fdb7de8dcc6774311372c4cf0`.

**Development progress.** 23d 20h 34m 32s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-878) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_878.md).

## 2026-11-29 — Step 877 — Improve positive Camera Raw Dehaze

Positive Dehaze now uses both estimated atmospheric color and the surrounding image color. The stronger settings retain more direct attenuation in channels with a weaker signal. The desktop and authenticated Photato API use the same filter command.

Photato and Adobe output still differ. The external comparison covers global adjustments on owned synthetic sRGB charts. Adobe RAW sensor and local-mask fidelity plus physical display pacing remain open.

Both optimized builds passed 661 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,316,296 bytes with SHA-256 `358cbf0e6acb4c2f82f03a5378d506a949a65efed45e8d05b2679e4703d32bb7`.

**Development progress.** 23d 20h 19m 24s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-877) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_877.md).

## 2026-11-29 — Step 876 — Test the first positive Dehaze response

The first positive Dehaze response separated color and luminance. The independent daybreak chart improved at +45. At +70 the peak error went from 74 to 85 channel levels, and build 876 stayed local.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-876).

## 2026-11-29 — Step 875 — Improve negative Camera Raw Dehaze

Negative Dehaze now lifts lower channel values toward the estimated atmospheric color. The native editor and authenticated Photato API use the same filter command.

Photoshop output differences remain. The comparisons cover global adjustments on synthetic sRGB images. Adobe RAW sensor output, local masking and physical frame pacing remain open.

Both optimized builds passed 660 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,310,969 bytes with SHA-256 `e42db4815e02e389046be3cdc802fd1d2315937332c7c3ccb45fbdd94169e3ba`.

**Development progress.** 23d 19h 55m 20s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-875) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_875.md).

## 2026-11-29 — Step 874 — Test a neutral negative Dehaze curve

The first negative Dehaze curve lifted the RGB channels toward white. Four references improved. On the new warm scene, the 99th-percentile error rose from 36 to 40 codes and the peak rose from 41 to 42. Build 874 stayed local.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-874).

## 2026-11-29 — Step 873 — Speed up spatial Camera Raw previews

Dehaze uses a sliding minimum to compute scene transmission. The Swift renderer retains the original edge clipping and the first value in a tie. Camera Raw and the Photato API share the same renderer.

Photoshop 27.2.0 and Camera Raw 18.1.1 produced different RGB output at all ten nonzero settings on three owned sRGB charts. The saved PNG references and native channel comparisons document the gap. Physical frame pacing remains open.

Both optimized builds passed 659 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,311,738 bytes with SHA-256 `09d63a1432edd9121934e66d6238ed374aefa27a04c5b244c940bc45cdc4c100`.

**Development progress.** 23d 19h 32m 27s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-873) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_873.md).
