# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **895** · The 10 most recent entries, newest first.

## 2026-11-29 — Step 895 — Match RGB16 and grayscale PNG transparency imports

Photato now matches Photoshop's 16-bit PNG import for explicit opacity in RGB and grayscale. The desktop and Photato API share this behavior. PNGs with a 16-bit transparency key open opaque in both editors.

The RGB and grayscale charts match every decoded sample, including all 65,536 possible 16-bit opacity inputs. The RGB16 reopen and both transparency-key cases also match. PNG container bytes and profile tags remain separate checks.

The Xcode Debug build and 19 focused checks passed. All 701 selected optimized tests passed on each architecture, including 105 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `b34c1728910e49ffa7aa5adb747159da1e15f4c60feff34ec51545fd3220a76c`.

The first Intel run stalled inside a Workflow Guide menu-tracking test. The test passed in its own AppKit process. The rerun validated all 701 checks against the same optimized executable.

**Development progress.** 24d 5h 41m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-895) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_895.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 894 — Match opaque RGB16 PNG imports to Photoshop samples

Opening an opaque RGB16 PNG now uses the measured Photoshop working sample conversion. The desktop and authenticated Photato import route share the native decoder.

The full-range test matches all 65,536 pixels in the unedited PNG, the 90° clockwise rotation and a TIFF copy. Separate checks found remaining RGB16 transparency and oblique rotation differences.

The Xcode Debug build and 14 focused checks passed. All 698 selected optimized tests passed on each architecture, including 102 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `b34445c25f9ec23f670df1a42d2e7081cd73634560cd1060e18d03aabbf81728`.

**Development progress.** 24d 5h 1m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-894) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_894.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 893 — Add arbitrary canvas rotation and audit RGB16 output

The Arbitrary canvas rotation sheet accepts an angle and direction, previews the expanded size and commits one undoable edit. The native API and Actions use the same rotation. Quarter turns preserve existing pixel positions without interpolation.

The native Debug build and seven focused checks passed. All 696 selected optimized tests passed on each architecture, including 100 recent checks. The signed Universal macOS 14+ ZIP passed extraction, signature and both launch checks. SHA-256 `3c7864e674a5c28071a76896cc45891d781fe562b2977f02d60fea12b0865453`.

Three oblique RGB16 references match the Photoshop canvas dimensions and fall below the exact output threshold. The full-range RGB16 PNG chart also exposed an import-to-output working-sample difference even when the edit only permutes pixels. Unedited Photoshop and Photato each preserve their own output samples across the exact quarter turn.

**Development progress.** 24d 4h 45m 28s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-893) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_893.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 892 — Refine Lens Blur defocus and expand the output audit

New Camera Raw Lens Blur recipes use a narrower aperture. Defocus grows more gradually away from the focus range. Earlier recipes retain their appearance. The desktop and authenticated API preserve the model when copying settings.

The native Debug build and 16 targeted checks passed. All 689 selected optimized checks passed on each architecture, including 93 recent checks. Intel ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. SHA-256 `0e895a5352f6ae94b73972b85839c0f05d97c7645cacba12db26493ae533c7b6`.

At matched inputs the new renderer lowers mean RGB16 error across all four original active references. The whole HEIC-to-output comparisons remain below the exact threshold. On the holdout, Adobe’s active Amount 0 matches its neutral render exactly. Amount 1 matches just 5,255 of 614,400 unchanged baseline pixels. The audit now includes exact reference replays for saved selections and the Field Blur mask.

**Development progress.** 24d 4h 0m 33s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-892) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_892.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 891 — Open HEIC in Camera Raw at 16-bit working depth

Choose Camera Raw as the open format for a HEIC photo. Its workspace can use the file’s embedded device depth. Supported SDR HEIC images retain higher colour precision through native plane decoding. The same opt-in open format is available through authenticated HTTP import.

The native Xcode Debug build and all 18 focused checks passed. All 688 selected optimized checks passed on each architecture, including 92 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,692,118 bytes with SHA-256 `742ced60c384333feb6e0d394949de6e42075a6cec7635b25690ff071b634898`.

Neutral RGB16 error fell from 241.44 to 33.76 levels on the calibration chart. The holdout had a mean error of 33.48. All four active Lens Blur exports fell below the 99% exact agreement floor. Even with the same unblurred RGB16 pixels, the Amount 50 comparisons matched 0.22% and 0.15% across the two whole images. Both comparisons matched fewer than 0.001% of affected pixels. Lens Blur output remains open.

**Development progress.** 24d 3h 27m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-891) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_891.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 890 — Set Camera Raw Bokeh Boost to 50

New Camera Raw Lens Blur recipes start at Bokeh Boost 50. Saved recipes retain their existing value. Photoshop Camera Raw 18.1.1 showed the same defaults for Circle bokeh, Blur Amount and Cat Eye on the owned device-depth chart. The native Debug build and 15 focused checks passed for this step. Build 891 includes this change.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-890) · [Qualification](PhotoCraftSwift/docs/BUILD_890_VALIDATION.md).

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
