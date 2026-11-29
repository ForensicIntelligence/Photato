# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **889** · The 10 most recent entries, newest first.

## 2026-11-29 — Step 889 — Refocus each photo when copying Lens Blur settings

Camera Raw can detect the subject separately in each recipient when copying Lens Blur or synchronizing the RAW filmstrip. The Photato API carries the same option. A RAW batch commits in one Undo step after all recipients have been prepared. A recipient without usable subject depth leaves the batch unchanged.

The native Debug build and 15 focused checks passed. All 685 selected optimized checks passed on each architecture, including 89 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,845,040 bytes with SHA-256 `37b1b3c7f00bf19b2e75a886e7d850a6066382c0fcb85e8a5400b20555d63718`.

An on-device check placed 5,464 of 6,013 confidently segmented subject samples inside the recomputed focus range. The donor range included none of those samples. Live interaction with the new controls and exact Adobe output comparison remain open.

**Development progress.** 24d 2h 30m 34s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-889) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_889.md).

## 2026-11-29 — Step 888 — Transfer Lens Blur settings between Camera Raw photos

Copy and paste Lens Blur or synchronize it across the RAW filmstrip. Recipient photos retain their own depth maps and refinements. The optional on-device model creates depth when the recipient has none. The Photato API uses the same portable controls and batch Undo.

The native Debug build and 14 focused checks passed. All 684 selected optimized checks passed on each architecture, including 88 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,819,477 bytes with SHA-256 `3cdb4822045101d1c3a1ceeb7d7ccd6e1ae246e3504240e1452059d33bc04a03`.

The first Adobe Camera Raw neutral HEIC comparison had zero exact RGB pixels out of 614,400 at 16-bit sRGB. This measures source decoding before Lens Blur. A separate native VideoToolbox prototype lowered the mean RGB16 difference from 241.44 to 33.76 on the same chart. Exact pixels remain below the 99% acceptance floor. Matched Adobe exports with Lens Blur enabled and manual desktop validation of the refinement brushes remain open.

**Development progress.** 24d 2h 18m 51s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-888) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_888.md).

## 2026-11-29 — Step 887 — Add Subject Focus and refinement brushes to Lens Blur

Subject Focus uses Apple Vision to select the focus range from the visible subject. Focus and Blur refinement brushes keep their strokes editable in native documents. The authenticated Photato API exposes subject focus, refinement and reset. This checkpoint’s changes are included in Universal build 888.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-887) · [Qualification](PhotoCraftSwift/docs/CAMERA_RAW_LENS_REFINEMENT_887.md).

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
