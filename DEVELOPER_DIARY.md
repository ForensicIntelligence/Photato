# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **886** · The 10 most recent entries, newest first.

## 2026-11-29 — Step 886 — Develop Camera Raw photos with editable Lens Blur

Camera Raw Lens Blur uses depth from a matching device photo or the optional local depth model. Point or Area Focus, depth visualization and five bokeh shapes work in the native preview. The authenticated Photato API prepares editable depth recipes for RAW and RGB workflows. The comparison with Photoshop’s optical rendering is still open.

All 679 selected optimized checks passed on each architecture, including 83 recent checks. The Intel lane ran under Rosetta. The Universal macOS 14+ ZIP passed the signature, extraction and both launch checks. It contains 104,658,437 bytes with SHA-256 `de108ac2ac1cd4f2813d429b76f8432e2b52c79f804e52a6f8d14ebbd3cfac43`.

**Development progress.** 24d 2h 5m 51s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The project estimate moves to 55% desktop workflow parity. An operation must meet 99% exact output agreement with the same Photoshop 2026 operation. Operations below that threshold go back for implementation work and another comparison. For images, a pixel counts only when every channel matches. We report both whole-image and affected-area agreement.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-886) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_886.md).

## 2026-11-29 — Step 885 — Reduce excess fine-texture sharpening at wide Camera Raw radii

Camera Raw now reduces excess fine-texture sharpening at larger Radius settings. On an independent Nikon D70s file, the mean sharpening-response error at Radius 3 fell from 151.63 to 54.61 RGB16 levels. On the held-out RGB8 chart, the Radius 3 error fell from 1.991 to 0.906. Dense and file-backed output matched across 45 depth and scale cases. Full RAW colour and demosaicing still differ.

The 15 focused Debug checks and 673 optimized checks per architecture passed. The Intel lane ran under Rosetta. The signed Universal macOS 14+ ZIP passed both launch checks and contains 104,394,088 bytes with SHA-256 `ed7273f5d598d592748394d44c87b9af23823f5a39d8a7087d1d076dcaacb255`.

**Development progress.** 24d 0h 57m 03s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-885) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_885.md).

## 2026-11-29 — Step 884 — Improve Camera Raw sharpening across the Radius range

Global sharpening changes smoothly with Radius. Sixteen measured settings moved closer to Adobe Camera Raw across two owned charts. At Radius 3, mean error on the held-out chart fell from 4.890 to 1.991 RGB8 levels. The established positive local sharpening response remained byte-identical on the two measured cases. The widest settings still amplify some fine textures too strongly.

The 15 focused Debug checks and 673 optimized checks per architecture passed. The Intel lane ran under Rosetta. The signed Universal macOS 14+ ZIP passed both launch checks. It contains 104,391,737 bytes with SHA-256 `740cb339cc20cdbd44faf875add2f0acd61cdc8929082aeedeb2cd33c1279591`.

**Development progress.** 24d 0h 15m 14s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-884) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_884.md).

## 2026-11-29 — Step 883 — Improve Camera Raw edge masking during sharpening

The Detail renderer responds more gradually as Masking increases. Six RGB8 comparisons moved closer to Photoshop 2026 Camera Raw on two owned charts. On the held-out chart, the mean error at Masking 40 fell from 1.376 to 0.987 RGB8 levels. Dense and paged output agreed at eight and sixteen bits. Edge profiles and color reconstruction still differ from the Adobe references.

The 66 selected Debug checks and 670 optimized checks per architecture passed. The Intel tests ran under Rosetta. Both variants passed the packaged launch checks. The signed macOS 14+ Universal ZIP contains 104,374,632 bytes with SHA-256 `4658f3a9bed5c83375bf9e8eca801f47b641f2e51b27afc5a1a7f5eac805d510`.

**Development progress.** 23d 23h 24m 38s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

A checkout test reproduced a missing-file error in the initial publication. The reference folder now matches the test's lookup, and the same native regression passed from the corrected checkout.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-883) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_883.md).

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
