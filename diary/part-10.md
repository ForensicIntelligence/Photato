[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Previous page](part-11.md) · [Next page](part-09.md)

## 2026-11-29 — Step 901 — Preserve exact pixels when Smart Filters are hidden

Hiding a Smart Filter stack or fully masking it now preserves the exact unfiltered Smart Object composite. The filters and mask stay editable and can be restored without reapplying them.

On the 1,280-pixel translucent reference, both controls match the stored Photoshop RGB8 and alpha samples across the full image. Build 900 already matched those stored samples. The new build also preserves all 1,280 internal Float32 pixels, up from 1,232. Visible Blur More and bypassing its black mask both remain below the output threshold.

The Xcode Debug build and all 764 selected optimized tests passed on Apple Silicon and translated Intel. Each architecture passed 127 recent checks, including the new identity test and the two checks that failed in build 900. The two separate strict Shape Blur triangle comparisons still fail. The signed Universal macOS 14+ ZIP passed extraction and both offscreen launch checks. SHA-256 `3a43e2b4942c2e9276161a281cd5ccde01cab01400183cd9d82c6198acab60cb`.

**Development progress.** 24d 10h 24m 31s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-901) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_901.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 900 — Match the Shape Blur footprint for non-square presets

Custom Shape Blur now maps the filled bounds of a preset onto both axes of its kernel. The asymmetric test trapezoid and the concave L match every Photoshop RGB8 pixel for the tested radii. The concave L also matches the editable RGB32 layer and the merged RGB samples saved to a PSD.

Photoshop stores distinct Float32 samples in the editable layer and the merged preview. Extracting both showed that their difference came from the merged-image matte rounding. The tested Photato PSD has a fourth, fully opaque merged plane. Photoshop’s copy has three.

The Xcode Debug build and 13 focused tests passed. Of 745 selected optimized tests, 743 passed on each architecture, including the new custom Shape Blur pixel checks. Two broader tests reproduced failures seen in build 899. The original triangle’s two exact tests still fail on both slices and were recorded separately. The signed Universal macOS 14+ ZIP passed extraction and both offscreen launch checks. SHA-256 `04f1b66c1fe886008ee7de38a25297c86743b35822a7a0fa9e9e871b15262eca`.

**Development progress.** 24d 9h 25m 58s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-900) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_900.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 899 — Customize application menu visibility and colors

Edit › Menus can hide or color application commands. Save named menu sets and switch back to Defaults to restore their initial visibility. Hidden commands still accept their assigned shortcuts. Show All Menu Items brings back hidden commands for one opening.

An isolated run used a hidden Zoom In shortcut, then selected Zoom In from Show All Menu Items. The ordinary View menu hid it again after the popup closed. Panel menu appearance and capture of menu sets in saved workspaces remain open.

The Xcode Debug build and 36 focused tests passed. All 721 optimized tests passed on Apple Silicon and translated Intel, including 125 selected recent checks on each architecture. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `c20f02e3a21059475a75135ebda5c6965041fb99ef60e8ac51323ed6530fa072`.

**Development progress.** 24d 8h 30m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-899) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_899.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 898 — Customize Layers and Channels panel shortcuts

The Panel Menus category in Edit › Keyboard Shortcuts covers 28 implemented commands in Layers and Channels. New Layer and other commands shared with the application menu use one assignment. The Channels shortcuts act on the active document, including when the Channels panel is hidden.

The native test exercised a custom New Channel shortcut and observed one alpha channel. The API lists the shared assignment IDs and rejects conflicting entries in one update. Other panel menus, Neural Filters shortcuts, and menu visibility settings remain open.

The Xcode Debug build and 32 focused tests passed. All 714 selected optimized tests passed on Apple Silicon and translated Intel, including 118 recent tests on each architecture. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `4ac9d6e6668a88be46a09bd392ccb85e1523cbcceed13e6228e358ce8c3d4135`.

**Development progress.** 24d 7h 18m 43s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-898) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_898.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 897 — Customize shortcuts inside Select and Mask and Content-Aware Fill

The Taskspaces category in Edit › Keyboard Shortcuts covers available commands in Select and Mask and Content-Aware Fill. Each workspace has its own bindings. The focused canvas uses the active shortcut set and restores the original preview when the hold key is released.

The live test assigned K to Refine Edge in Select and Mask and to Lasso in Content-Aware Fill. Both commands worked from their own canvas. The authenticated Photato API uses the same validated sets and leaves document history intact. Panel Menus and Neural Filters shortcuts remain open.

The Xcode Debug build and nine focused tests passed. All 708 selected optimized tests passed on each architecture, including 112 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `14b199fa21b2a7d4e1b6bd26c6ba2ccdd680e7347fb074a5076ff9c421156dea`.

**Development progress.** 24d 6h 15m 33s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-897) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_897.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 896 — Add the native Keyboard Shortcuts editor

Open Edit › Keyboard Shortcuts to change shortcuts for available application menu commands and tools. Search for a command, record its shortcut, and choose whether to reassign a conflict. Save named sets, restore factory shortcuts, or export an HTML reference.

The native editor and permissioned Photato API share the same shortcut settings and conflict checks. The live keyboard test opened the editor with ⌥⇧⌘K and confirmed that a new Zoom In shortcut changed canvas zoom from 76.83% to 100%. Panel menus, taskspaces and the separate menu visibility editor remain open.

The Xcode Debug build and four focused tests passed. All 705 selected optimized tests passed on each architecture, including 109 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `e369e32bcb359a05d57b1802a2d4c6672d3392a5e90d6721b757567abcf07106`.

**Development progress.** 24d 5h 56m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-896) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_896.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 895 — Match RGB16 and grayscale PNG transparency imports

Photato now matches Photoshop's 16-bit PNG import for explicit opacity in RGB and grayscale. The desktop and Photato API share this behavior. PNGs with a 16-bit transparency key open opaque in both editors.

The RGB and grayscale charts match every decoded sample, including all 65,536 possible 16-bit opacity inputs. The RGB16 reopen and both transparency-key cases also match. PNG container bytes and profile tags remain separate checks.

The Xcode Debug build and 19 focused checks passed. All 701 selected optimized tests passed on each architecture, including 105 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `b34c1728910e49ffa7aa5adb747159da1e15f4c60feff34ec51545fd3220a76c`.

The first Intel run stalled inside a Workflow Guide menu-tracking test. The test passed in its own AppKit process. The rerun validated all 701 checks against the same optimized executable.

**Development progress.** 24d 5h 41m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-895) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_895.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 894 — Match opaque RGB16 PNG imports to Photoshop samples

Opening an opaque RGB16 PNG now uses the measured Photoshop working sample conversion. The desktop and authenticated Photato import route share the native decoder.

The full-range test matches all 65,536 pixels in the unedited PNG, the 90° clockwise rotation and a TIFF copy. Separate checks found remaining RGB16 transparency and oblique rotation differences.

The Xcode Debug build and 14 focused checks passed. All 698 selected optimized tests passed on each architecture, including 102 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `b34445c25f9ec23f670df1a42d2e7081cd73634560cd1060e18d03aabbf81728`.

**Development progress.** 24d 5h 1m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-894) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_894.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 893 — Add arbitrary canvas rotation and audit RGB16 output

The Arbitrary canvas rotation sheet accepts an angle and direction, previews the expanded size and commits one undoable edit. The native API and Actions use the same rotation. Quarter turns preserve existing pixel positions without interpolation.

The native Debug build and seven focused checks passed. All 696 selected optimized tests passed on each architecture, including 100 recent checks. The signed Universal macOS 14+ ZIP passed extraction, signature and both launch checks. SHA-256 `3c7864e674a5c28071a76896cc45891d781fe562b2977f02d60fea12b0865453`.

Three oblique RGB16 references match the Photoshop canvas dimensions and fall below the exact output threshold. The full-range RGB16 PNG chart also exposed an import-to-output working-sample difference even when the edit only permutes pixels. Unedited Photoshop and Photato each preserve their own output samples across the exact quarter turn.

**Development progress.** 24d 4h 45m 28s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-893) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_893.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 892 — Refine Lens Blur defocus and expand the output audit

New Camera Raw Lens Blur recipes use a narrower aperture. Defocus grows more gradually away from the focus range. Earlier recipes retain their appearance. The desktop and authenticated API preserve the model when copying settings.

The native Debug build and 16 targeted checks passed. All 689 selected optimized checks passed on each architecture, including 93 recent checks. Intel ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. SHA-256 `0e895a5352f6ae94b73972b85839c0f05d97c7645cacba12db26493ae533c7b6`.

At matched inputs the new renderer lowers mean RGB16 error across all four original active references. The whole HEIC-to-output comparisons remain below the exact threshold. On the holdout, Adobe’s active Amount 0 matches its neutral render exactly. Amount 1 matches just 5,255 of 614,400 unchanged baseline pixels. The audit now includes exact reference replays for saved selections and the Field Blur mask.

**Development progress.** 24d 4h 0m 33s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-892) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_892.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 891 — Open HEIC in Camera Raw at 16-bit working depth

Choose Camera Raw as the open format for a HEIC photo. Its workspace can use the file’s embedded device depth. Supported SDR HEIC images retain higher colour precision through native plane decoding. The same opt-in open format is available through authenticated HTTP import.

The native Xcode Debug build and all 18 focused checks passed. All 688 selected optimized checks passed on each architecture, including 92 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,692,118 bytes with SHA-256 `742ced60c384333feb6e0d394949de6e42075a6cec7635b25690ff071b634898`.

Neutral RGB16 error fell from 241.44 to 33.76 levels on the calibration chart. The holdout had a mean error of 33.48. All four active Lens Blur exports fell below the 99% exact agreement floor. Even with the same unblurred RGB16 pixels, the Amount 50 comparisons matched 0.22% and 0.15% across the two whole images. Both comparisons matched fewer than 0.001% of affected pixels. Lens Blur output remains open.

**Development progress.** 24d 3h 27m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-891) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_891.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-29 — Step 890 — Set Camera Raw Bokeh Boost to 50

New Camera Raw Lens Blur recipes start at Bokeh Boost 50. Saved recipes retain their existing value. Photoshop Camera Raw 18.1.1 showed the same defaults for Circle bokeh, Blur Amount and Cat Eye on the owned device-depth chart. The native Debug build and 15 focused checks passed for this step. Build 891 includes this change.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-890) · [Qualification](../PhotoCraftSwift/docs/BUILD_890_VALIDATION.md).

## 2026-11-29 — Step 889 — Refocus each photo when copying Lens Blur settings

Camera Raw can detect the subject separately in each recipient when copying Lens Blur or synchronizing the RAW filmstrip. The Photato API carries the same option. A RAW batch commits in one Undo step after all recipients have been prepared. A recipient without usable subject depth leaves the batch unchanged.

The native Debug build and 15 focused checks passed. All 685 selected optimized checks passed on each architecture, including 89 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,845,040 bytes with SHA-256 `37b1b3c7f00bf19b2e75a886e7d850a6066382c0fcb85e8a5400b20555d63718`.

An on-device check placed 5,464 of 6,013 confidently segmented subject samples inside the recomputed focus range. The donor range included none of those samples. Live interaction with the new controls and exact Adobe output comparison remain open.

**Development progress.** 24d 2h 30m 34s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-889) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_889.md).

## 2026-11-29 — Step 888 — Transfer Lens Blur settings between Camera Raw photos

Copy and paste Lens Blur or synchronize it across the RAW filmstrip. Recipient photos retain their own depth maps and refinements. The optional on-device model creates depth when the recipient has none. The Photato API uses the same portable controls and batch Undo.

The native Debug build and 14 focused checks passed. All 684 selected optimized checks passed on each architecture, including 88 recent checks. The Intel tests ran under Rosetta. The Universal macOS 14+ ZIP passed signature, extraction and both launch checks. It contains 104,819,477 bytes with SHA-256 `3cdb4822045101d1c3a1ceeb7d7ccd6e1ae246e3504240e1452059d33bc04a03`.

The first Adobe Camera Raw neutral HEIC comparison had zero exact RGB pixels out of 614,400 at 16-bit sRGB. This measures source decoding before Lens Blur. A separate native VideoToolbox prototype lowered the mean RGB16 difference from 241.44 to 33.76 on the same chart. Exact pixels remain below the 99% acceptance floor. Matched Adobe exports with Lens Blur enabled and manual desktop validation of the refinement brushes remain open.

**Development progress.** 24d 2h 18m 51s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-888) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_888.md).

## 2026-11-29 — Step 887 — Add Subject Focus and refinement brushes to Lens Blur

Subject Focus uses Apple Vision to select the focus range from the visible subject. Focus and Blur refinement brushes keep their strokes editable in native documents. The authenticated Photato API exposes subject focus, refinement and reset. This checkpoint’s changes are included in Universal build 888.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-887) · [Qualification](../PhotoCraftSwift/docs/CAMERA_RAW_LENS_REFINEMENT_887.md).

## 2026-11-29 — Step 886 — Develop Camera Raw photos with editable Lens Blur

Camera Raw Lens Blur uses depth from a matching device photo or the optional local depth model. Point or Area Focus, depth visualization and five bokeh shapes work in the native preview. The authenticated Photato API prepares editable depth recipes for RAW and RGB workflows. The comparison with Photoshop’s optical rendering is still open.

All 679 selected optimized checks passed on each architecture, including 83 recent checks. The Intel lane ran under Rosetta. The Universal macOS 14+ ZIP passed the signature, extraction and both launch checks. It contains 104,658,437 bytes with SHA-256 `de108ac2ac1cd4f2813d429b76f8432e2b52c79f804e52a6f8d14ebbd3cfac43`.

**Development progress.** 24d 2h 5m 51s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The project estimate moves to 55% desktop workflow parity. An operation must meet 99% exact output agreement with the same Photoshop 2026 operation. Operations below that threshold go back for implementation work and another comparison. For images, a pixel counts only when every channel matches. We report both whole-image and affected-area agreement.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-886) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_886.md).

## 2026-11-29 — Step 885 — Reduce excess fine-texture sharpening at wide Camera Raw radii

Camera Raw now reduces excess fine-texture sharpening at larger Radius settings. On an independent Nikon D70s file, the mean sharpening-response error at Radius 3 fell from 151.63 to 54.61 RGB16 levels. On the held-out RGB8 chart, the Radius 3 error fell from 1.991 to 0.906. Dense and file-backed output matched across 45 depth and scale cases. Full RAW colour and demosaicing still differ.

The 15 focused Debug checks and 673 optimized checks per architecture passed. The Intel lane ran under Rosetta. The signed Universal macOS 14+ ZIP passed both launch checks and contains 104,394,088 bytes with SHA-256 `ed7273f5d598d592748394d44c87b9af23823f5a39d8a7087d1d076dcaacb255`.

**Development progress.** 24d 0h 57m 03s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-885) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_885.md).

## 2026-11-29 — Step 884 — Improve Camera Raw sharpening across the Radius range

Global sharpening changes smoothly with Radius. Sixteen measured settings moved closer to Adobe Camera Raw across two owned charts. At Radius 3, mean error on the held-out chart fell from 4.890 to 1.991 RGB8 levels. The established positive local sharpening response remained byte-identical on the two measured cases. The widest settings still amplify some fine textures too strongly.

The 15 focused Debug checks and 673 optimized checks per architecture passed. The Intel lane ran under Rosetta. The signed Universal macOS 14+ ZIP passed both launch checks. It contains 104,391,737 bytes with SHA-256 `740cb339cc20cdbd44faf875add2f0acd61cdc8929082aeedeb2cd33c1279591`.

**Development progress.** 24d 0h 15m 14s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-884) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_884.md).

## 2026-11-29 — Step 883 — Improve Camera Raw edge masking during sharpening

The Detail renderer responds more gradually as Masking increases. Six RGB8 comparisons moved closer to Photoshop 2026 Camera Raw on two owned charts. On the held-out chart, the mean error at Masking 40 fell from 1.376 to 0.987 RGB8 levels. Dense and paged output agreed at eight and sixteen bits. Edge profiles and color reconstruction still differ from the Adobe references.

The 66 selected Debug checks and 670 optimized checks per architecture passed. The Intel tests ran under Rosetta. Both variants passed the packaged launch checks. The signed macOS 14+ Universal ZIP contains 104,374,632 bytes with SHA-256 `4658f3a9bed5c83375bf9e8eca801f47b641f2e51b27afc5a1a7f5eac805d510`.

**Development progress.** 23d 23h 24m 38s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

A checkout test reproduced a missing-file error in the initial publication. The reference folder now matches the test's lookup, and the same native regression passed from the corrected checkout.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-883) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_883.md).

## 2026-11-29 — Step 882 — Improve Camera Raw sharpening at common Amount settings

Photato improves detail at common sharpening strengths and limits the strongest corrections on edges. Mean RGB8 error on the independent chart fell from 1.252 to 0.695 at Amount 42 and from 3.024 to 1.372 at Amount 85. The Radius 1.4, Detail 60 and Masking 40 result still needs work. Mean error on that case rose from 1.312 to 1.331.

The 75 selected Debug checks and 669 optimized checks per architecture passed. The Intel lane ran under Rosetta. The Workflow Guide test now waits for the existing menu layout to find the highlighted row. The signed Universal macOS 14+ ZIP contains 104,374,070 bytes with SHA-256 `2c6251c5e20f27fa58d6a68822530f6c89d2265f0294a19692f8e324227fc03a`.

**Development progress.** 23d 22h 38m 06s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-882) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_882.md).

## 2026-11-29 — Step 881 — Calibrate local sharpening and softening

The next renderer pooled overlapping masks, suppressed global sharpening to −50, and added softening below −50. Thirteen of 15 local mask comparisons improved. A 36.04-megapixel render retained seven stored tiles after the sparse-storage repair. Optimized Apple Silicon passed 668 selected checks. The Intel runs each recorded 667 of 668 because the Workflow Guide menu highlight could miss the test's fixed sampling time.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-881).

## 2026-11-29 — Step 880 — Test signed Sharpness in native Camera Raw masks

The native workspace, XMP and API carried signed local Sharpness. Initial output softened too early and kept too much global sharpening inside negative masks. Adobe references exposed both errors.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-880).

## 2026-11-29 — Step 879 — Keep large Camera Raw masks sparse

A narrow Camera Raw gradient can edit part of a large image while the rest stays in its original compact storage. Completely off-frame single linear gradients skip their correction. The same change covers desktop Camera Raw, editable Smart Filters, and the authenticated Photato API.

On a 36.14-megapixel RGB16 test, all 289,120,000 output bytes matched build 878. The layer retained 19 explicit tiles instead of 9,144. Mapped backing for the result fell from 599,261,184 bytes to 1,245,184. The comparison covers the Photato storage change. Photoshop local adjustment output differences remain open.

Xcode built the app and all 52 selected Debug methods passed. Both optimized builds passed 664 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,324,567 bytes with SHA-256 `2198e50a74c2fec760b242c73234823ab27e88d05289c0e869a84026713337a4`.

**Development progress.** 23d 20h 54m 06s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-879) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_879.md).

## 2026-11-29 — Step 878 — Add Texture, Clarity, and Dehaze to Camera Raw masks

Texture, Clarity, and Dehaze now work inside an editable Camera Raw mask on an original-backed RAW photo or a rendered RGB layer. Photato's API uses the same rendering and Undo behavior. Supported Adobe XMP can carry the new settings. Native archives with those editable fields require version 114.

A preset authored in Photoshop 2026 27.2.0 / Camera Raw 18.1.1 set Texture +24, Clarity −31 and Dehaze +47 on an owned gradient chart. Photato preserved all 82,944 RGB channel values outside the mask. The comparison found mean RGB8 differences of 9.01 levels in the fully covered band and 3.44 levels through the feather, with peaks of 26 and 95. Independent single-effect references and equivalent affected pixels remain open. Adobe Photoshop API v2 has no counterpart for this local mask payload.

Xcode built the app and all 51 selected Debug methods passed. Both optimized builds passed 663 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,318,192 bytes with SHA-256 `61ef1b4d112a7882ce9abb0f9c813862636b984fdb7de8dcc6774311372c4cf0`.

**Development progress.** 23d 20h 34m 32s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-878) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_878.md).

## 2026-11-29 — Step 877 — Improve positive Camera Raw Dehaze

Positive Dehaze now uses both estimated atmospheric color and the surrounding image color. The stronger settings retain more direct attenuation in channels with a weaker signal. The desktop and authenticated Photato API use the same filter command.

Photato and Adobe output still differ. The external comparison covers global adjustments on owned synthetic sRGB charts. Adobe RAW sensor and local-mask fidelity plus physical display pacing remain open.

Both optimized builds passed 661 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,316,296 bytes with SHA-256 `358cbf0e6acb4c2f82f03a5378d506a949a65efed45e8d05b2679e4703d32bb7`.

**Development progress.** 23d 20h 19m 24s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-877) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_877.md).

## 2026-11-29 — Step 876 — Test the first positive Dehaze response

The first positive Dehaze response separated color and luminance. The independent daybreak chart improved at +45. At +70 the peak error went from 74 to 85 channel levels, and build 876 stayed local.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-876).

## 2026-11-29 — Step 875 — Improve negative Camera Raw Dehaze

Negative Dehaze now lifts lower channel values toward the estimated atmospheric color. The native editor and authenticated Photato API use the same filter command.

Photoshop output differences remain. The comparisons cover global adjustments on synthetic sRGB images. Adobe RAW sensor output, local masking and physical frame pacing remain open.

Both optimized builds passed 660 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,310,969 bytes with SHA-256 `e42db4815e02e389046be3cdc802fd1d2315937332c7c3ccb45fbdd94169e3ba`.

**Development progress.** 23d 19h 55m 20s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-875) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_875.md).

## 2026-11-29 — Step 874 — Test a neutral negative Dehaze curve

The first negative Dehaze curve lifted the RGB channels toward white. Four references improved. On the new warm scene, the 99th-percentile error rose from 36 to 40 codes and the peak rose from 41 to 42. Build 874 stayed local.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-874).

## 2026-11-29 — Step 873 — Speed up spatial Camera Raw previews

Dehaze uses a sliding minimum to compute scene transmission. The Swift renderer retains the original edge clipping and the first value in a tie. Camera Raw and the Photato API share the same renderer.

Photoshop 27.2.0 and Camera Raw 18.1.1 produced different RGB output at all ten nonzero settings on three owned sRGB charts. The saved PNG references and native channel comparisons document the gap. Physical frame pacing remains open.

Both optimized builds passed 659 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,311,738 bytes with SHA-256 `09d63a1432edd9121934e66d6238ed374aefa27a04c5b244c940bc45cdc4c100`.

**Development progress.** 23d 19h 32m 27s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-873) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_873.md).

## 2026-11-29 — Step 872 — Reuse self-guided Camera Raw statistics

The self-guided Camera Raw filter reuses one local mean and second moment for tonal and detail work. The RGB8, RGB16 and linear RGB32 checks matched the prior renderer. [Self-guided measurements](../PhotoCraftSwift/docs/CAMERA_RAW_SPATIAL_OVERVIEW_REFERENCE_872.json).

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-872).

## 2026-11-29 — Step 871 — Speed up dense Camera Raw Smart Filter previews

Camera Raw evaluates eligible pointwise RGB8 and RGB16 Smart Filter overview stages in one pass. The overview retains each stage's stored precision, filter order, blend mode and group mask. Full-resolution Apply continues to use the full-resolution renderer.

The fused path covers independent light adjustments and uses the established preview path for HDR and spatial filters. Dense spatial timing, physical frame pacing, VoiceOver and Adobe output equality remain open.

Both optimized builds passed 658 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,311,816 bytes with SHA-256 `f42563f85c6acc4725e13b2fd54d8ad6874cf6aa16fd038fda300118cb9a6946`.

**Development progress.** 23d 19h 13m 26s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-871) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_871.md).

## 2026-11-29 — Step 870 — Parallelize dense area reduction

Dense area reduction uses four row bands, with source samples accumulated in the original order for each output pixel. The synthetic raster took 2.27 seconds in Debug, down from 8.36 seconds. All 3,727,360 output channel words matched. [Area-reduction measurements](../PhotoCraftSwift/docs/RASTER_OVERVIEW_REFERENCE_870.json).

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-870).

## 2026-11-29 — Step 869 — Preview large Camera Raw Smart Filter stacks

Camera Raw uses a 1,280-pixel overview for eligible large raster Smart Object stacks. The preview reuses the placed image and preceding filters, then applies the edited filter, the following filters, and the group mask. Apply evaluates the full-resolution stack. Automatic masking uses the original placed input, and the desktop and authenticated API copy actions both report the placed dimensions.

The overview approximates spatial effects and is limited to eligible affine raster Smart Object stacks. Full dense spatial-filter timing, physical frame pacing, VoiceOver and Adobe output equality remain open.

Both optimized builds passed 653 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,283,075 bytes with SHA-256 `4f6886da395c570a7c51628d2a5d4bf5305791bdfe582e47533dd9bb29ebad11`.

**Development progress.** 23d 18h 52m 21s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-869) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_869.md).

## 2026-11-29 — Step 868 — Prototype the Camera Raw Smart Filter overview

The desktop Camera Raw window gained a bounded preview for large affine raster Smart Objects. The macOS QA app edited the middle of three filters on a 536,870,912-pixel fixture, applied Exposure 0.85, reopened it, and undid it to 0.15. The Debug timing probe showed a sparse-image slowdown, so build 868 was held.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-868).

## 2026-11-29 — Step 867 — Match the observed Camera Raw Filter size limit

Camera Raw Filter accepts eligible RGB layers up to 65,000 pixels per axis and 536,870,912 pixels total. Large pixel layers show a reduced overview, with full-resolution Apply. Smart Filters retain their editable recipe and original content. The authenticated Photato API uses the same limits and renderer.

Dense spatial-filter performance, natural-image workloads and large Smart Filter preview speed still need measurement. The sample equivalence tests compare Photato builds. Exact output against Adobe remains open.

Both optimized builds passed 651 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,243,028 bytes with SHA-256 `e9f89e2953cbdfe826e41ba9477775f26bc0c84c97c9948b3478872c3388380d`.

**Development progress.** 23d 18h 18m 38s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-867) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_867.md).

## 2026-11-29 — Step 866 — Develop a paged path for large Camera Raw Filter layers

The internal build lifted the shared 8,388,608-pixel restriction for RGB layers. Native and authenticated Apply, editable Smart Filters, undo and bounded overview display worked on sparse 512-million-pixel layers. Both optimized test runs passed 650 methods. A fully populated synthetic 512-million-pixel layer passed a global Exposure and Temperature probe on Apple Silicon. Adobe's live plug-in opened a larger document, so the larger-layer work was held for the measured limit in build 867.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-866).

## 2026-11-29 — Step 865 — Improve positive Camera Raw Exposure on RGB color

Local positive Exposure in rendered RGB layers now uses a calibrated color response and a gradual transition for saturated warm highlights. The native workspace and authenticated Photato editing commands share the renderer.

The Adobe references still differ in some color and neutral samples. Other profiles, high dynamic range and physical interactive frame-rate qualification remain open.

Both optimized builds passed 642 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,210,188 bytes with SHA-256 `8061dab12c623dac2d4f93944fb47adca42e090ab2bfaf20abe7781cec9ad680`.

**Development progress.** 23d 17h 40m 12s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-865) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_865.md).

## 2026-11-29 — Step 864 — Export editable Adobe Camera Raw detector presets

Adobe Camera Raw Mask Preset exports supported detector masks from RGB layers. The authenticated conversion command can produce the same XMP, including group and component identifiers, mask edits and rectangle cues.

People, brush Objects, combined Landscape components and unsupported color samples require Photato settings. The preset carries recipes and the recipient recalculates coverage. Adobe model and pixel output parity remain open.

Both optimized builds passed 641 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,206,946 bytes with SHA-256 `a29045788349dd92b3e357c3671483b3d42024602f008a90c595036b9a738e58`.

**Development progress.** 23d 17h 24m 51s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-864) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_864.md).

## 2026-11-29 — Step 863 — Preserve existing masks when loading Adobe XMP presets

Camera Raw Filter loads supported Adobe detector masks from XMP and recalculates them on an RGB layer. It merges by default, keeps current masks when the file disables merging, and honors explicit clear presets. Reloading a matching mask updates it in place.

Supported detector recipes cover Subject, Sky, Background, seven Landscape categories and rectangular Objects. People and brush Objects recipes, Adobe detector export and pixel fidelity remain open.

Both optimized builds passed 639 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive was extracted and rendered offscreen on both slices. The archive contains 104,197,931 bytes with SHA-256 `6ce91d182d2d230450184a30316805506d895bd9fbf3e97976058dc6cfffb38e`.

**Development progress.** 23d 17h 19m 39s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-863) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_863.md).

## 2026-11-29 — Step 862 — Decode detector recipes from Adobe Camera Raw XMP

The internal build read eleven Adobe mask recipes from the owned RGB landscape reference. The on-device probe recalculated seven masks and retained four named groups with unavailable coverage. Both optimized builds passed 638 selected methods. Publication was held when live Adobe testing showed that Load Settings merges existing masks. Build 863 includes the decoder and the corrected mask behavior.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-862).

## 2026-11-29 — Step 861 — Copy editable Camera Raw masks between RGB layers

Copy Selected Edit Settings can carry Camera Raw masks from one RGB layer to another. Paste can merge or replace masks and recalculates automatic coverage on the recipient layer. A missing feature keeps its editable group and shows a warning. One Undo restores the previous settings.

The fixed-order Exposure calculation produced identical output across the two architectures on 4,423,680 tested 16-bit channel values. Adobe model coverage, direct Adobe detector XMP import and byte-identical Adobe exposure remain open.

Both optimized builds passed 636 selected methods. The Intel slice ran under Rosetta. The live workspace completed Copy Selected Edit Settings, Merge, Replace, Undo and Cancel with unchanged input files. The signed Universal macOS 14+ archive contains 104,201,802 bytes with SHA-256 `5125c7a2085e2b3433a9c19dd4712987a6da7aab7b1e7852bfd15f12f3e9bda3`.

**Development progress.** 23d 16h 38m 47s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-861) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_861.md).

## 2026-11-29 — Step 860 — Detect Camera Raw masks on rendered RGB layers

Camera Raw Filter can detect Subject, Sky, Background, Objects, Landscape and People on rendered RGB layers. The authenticated API returns the editable mask recipe for the target layer. In the installed Adobe Camera Raw Filter, G starts a Linear Gradient and J starts a Radial Gradient. Photato now uses those keys in its rendered filter.

Photato missed Snow in the landscape reference where Adobe offered it. Byte-identical detector coverage and direct Adobe Mask/Image interchange remain open. Local Exposure can differ by one 16-bit code between native slices.

Both optimized builds passed 633 selected methods. The Intel slice ran under Rosetta. The live test activated the two gradient shortcuts and created separate Architecture and Mountains masks on a rendered JPEG. The signed Universal macOS 14+ archive contains 104,066,258 bytes with SHA-256 `28d48b462ddc93765f95f4b1142b626001bb2d1fe379defa8ed03d6346443e05`.

**Development progress.** 23d 16h 25m 38s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-860) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_860.md).

## 2026-11-29 — Step 859 — Edit Camera Raw masks on RGB layers

Camera Raw Filter supports Brush, linear and radial gradient, Color Range and Luminance Range masks on rendered RGB layers. Masks use the layer’s coordinates and remain editable in Smart Filters and XMP settings. The authenticated filter command applies the same recipe.

An Adobe gradient test image showed a lower pixel error with the new local Exposure renderer. Its largest error at the 8-bit layer depth fell from 23 to 4 code values. The exported PNG preserved every unmasked RGB sample from the input. The RGB/16 reference confirmed lower exposure error at signed one-stop settings and a held-out quarter stop.

Adobe pixel equality remains open. Automatic detector creation, pasting masks in the filter and Amount field gating remain incomplete. Profile-aware HDR rendering, saturated-color response, mixed adjustment order and exposure outside the calibration range need separate matching.

Both optimized builds passed 630 selected methods. The Intel slice ran under Rosetta. The live native test imported the Adobe XMP, applied the edit, exported a PNG and undid it without changing the original. The signed Universal macOS 14+ archive contains 104,023,819 bytes with SHA-256 `602dfb42cd72f19f16db3969922c8473cdb6aa0e5a69c268e81bfa985d758b6f`.

**Development progress.** 23d 16h 6m 29s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-859) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_859.md).

## 2026-11-29 — Step 858 — Automatically show Camera Raw mask coverage before adjustments

Camera Raw shows a new mask’s coverage and hides it when local adjustments begin. Resetting the adjustments restores the neutral preview. Y can bring coverage back during an edit.

Compared the neutral, adjusted and manual-preview states against Adobe Camera Raw 18.1.1. Verified the same transitions and the option to disable automatic visibility in the live native app.

Both optimized builds passed 627 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,953,737 bytes with SHA-256 `a654033d60589fca8a9c37806764bc8deec40a0cfd8b0f0846ba4b0d882004f0`.

**Development progress.** 23d 15h 4m 07s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-858) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_858.md).

## 2026-11-29 — Step 857 — Select Camera Raw mask components on the photo

Click a pin in Camera Raw to switch to its editable mask component. The Show Unselected Mask Pins preference includes pins from other groups. V hides pins and handles while leaving the coverage overlay independent.

Compared six Adobe gradient and single-dab Brush pin locations on a disposable Bayer DNG made from a public-domain NASA portrait. Verified native pin switching, preference persistence and Undo in the live app. A controlled mixed-mask deletion also matched the surviving Adobe Subtract component and its operation.

Both optimized builds passed 626 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,947,447 bytes with SHA-256 `6d1bbe8a322f4d5b24f1aecda1429a561a975f385bd25aad661551dcb6dd3c59`.

**Development progress.** 23d 14h 46m 01s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-857) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_857.md).

## 2026-11-29 — Step 856 — Delete an editable Camera Raw mask component or group

Press Delete in Camera Raw Masking to remove the selected component or group. The group keeps its adjustments after its last component is removed. Photato's API can perform either edit, and both edits support Undo.

In Camera Raw 18.1.1, deleting the selected duplicate returned focus to its group. Deleting the final component left an empty group and exported a clear-masks flag. The native walkthrough verified both contextual Delete actions, both Undo steps, and ordinary Delete in the name field.

Both optimized builds passed 623 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,895,241 bytes with SHA-256 `e2a4cb2f1e0a8af8ba027b089ec796960c08259f9c0980429070681fe9ef1f69`.

**Development progress.** 23d 14h 25m 34s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-856) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_856.md).

## 2026-11-29 — Step 855 — Copy an editable component within its Camera Raw mask

Choose Duplicate Component in Component Actions to copy a Brush, gradient, or range inside its current mask group. The copy has a fresh identifier, and Undo restores the original group. Photato's API exposes the same action.

In Adobe Camera Raw 18.1.1, gradient and Brush duplicates moved 56 preview points right and down at both tested zoom levels. The luminance copy retained the same range. Photato's exported live gradient measured 56 points on both axes. The selected checks cover the observed off-photo placement, rotated preview geometry, editable XMP and the authenticated edit.

Both optimized builds passed 621 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,879,450 bytes with SHA-256 `e3cc738110b4021ab142920aea0d160916ed2408a97ca8535c761b1dfb11566b`.

**Development progress.** 23d 13h 54m 50s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-855) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_855.md).

## 2026-11-29 — Step 854 — Invert and duplicate editable Camera Raw mask groups

Open Mask Actions to invert, duplicate, or duplicate and invert the selected group. Option-X inverts the whole group while X inverts its selected component. The Photato API applies the same group actions with revision checks and Undo.

Adobe's saved XMP confirmed that inversion keeps the two gradient components and their coordinates. Photato now reads Adobe's MaskValue 0 on subtract components and accepts shared component IDs across groups. A duplicated group keeps its own group ID. In the live Photato test, Duplicate and Invert selected an independent copy, and Undo restored the source group. A native DNG reopened with the same Photato RGB.

Both optimized builds passed 619 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,858,729 bytes with SHA-256 `060468b589da03075662b67f409d3f84ccf751405db159a831292528bf76e6cc`.

**Development progress.** 23d 13h 37m 47s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-854) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_854.md).

## 2026-11-29 — Step 853 — Inspect Camera Raw mask coverage separately from guides

Press Y to show mask coverage and V to show gradient handles or brush outlines. Mask Overlay Options includes six views, a tint and opacity, and an unaffected-area view. Photato’s Camera Raw preferences API reads and updates the persistent preview settings.

The installed Adobe Camera Raw 18.1.1 confirmed separate coverage and guide shortcuts. This release keeps L and R for gradients and G for Grid as specified by Adobe’s current shortcut guide. The older installed version used G and J for gradients. Live Photato showed a continuous feather in White on Black after replacing its stepped gradient display with actual coverage samples.

Both optimized builds passed 616 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,835,061 bytes with SHA-256 `7b468a3c1ae8471cd01204925df901a084ea3c607677f2f6291e44292858de8e`.

**Development progress.** 23d 13h 15m 13s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-853) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_853.md).

## 2026-11-29 — Step 852 — Synchronize People masks and repeat mask tools in Camera Raw

Copy a People mask across Camera Raw photos to detect the face on each recipient. A recipient with no detected person keeps the editable correction and leaves the image unchanged. Press N to make a new mask with the current tool. In People, N reopens the selected person’s options with Entire Person checked.

Photato and Adobe adjusted the same visible face in two measured group transfers. The affected-pixel overlap was 0.32915 on the mirrored group and 0.53198 on the crop, measured by intersection over union at a 256-code threshold in 16-bit RGB exports. The native no-person transfer preserved exact RGB. All three edited DNGs reopened with the same Photato RGB as before saving. Adobe and Photato rendered different RGB.

Both optimized builds passed 614 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,778,521 bytes with SHA-256 `b8f915fa03d3c72e55c8c336ac50205d7dfd360cdd9255d1ef463136262bb110`.

**Development progress.** 23d 12h 52m 54s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-852) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_852.md).

## 2026-11-29 — Step 851 — Adjust people and facial features in Camera Raw

Choose People in Camera Raw Masking, select a person or All People, then select the detected features. Combine regions into one mask or create separate masks. The Photato API lists people and creates the same editable components. Synchronizing a solo portrait mask onto a group photo detects the recipient again.

Adobe’s synchronized Teeth adjustment affected two crew faces at the measured threshold. The same Photato workflow also affected three additional faces. At a 256-code threshold in 16-bit RGB exports, the edit-footprint IoU was 0.35779 for the portrait and 0.20204 for the crew. Adobe and Photato differ in their RGB output. Native DNG reopening reproduced the original Photato edit exactly.

Both optimized builds passed 611 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,764,656 bytes with SHA-256 `54fda9913a561610a9a172f167e199344b5a448c774e0132b81921d81767ac60`.

**Development progress.** 23d 12h 23m 15s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-851) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_851.md).

## 2026-11-29 — Step 850 — Select Landscape features in Camera Raw

Choose Landscape in Camera Raw Masking, select the regions found in the photo, and create separate masks or one mask with editable components. The Photato API can list the detected regions and create the same masks. Photato recalculates Landscape coverage when synchronizing to another photo.

On the same sunset photo, a −1 EV separate Sky edit overlapped Adobe’s edit footprint at IoU 0.93870. The combined Sky and Water edit reached 0.78924. The comparison used a 256-code threshold in 16-bit sRGB exports. Both complete RGB arrays differ from Adobe’s. Water coverage and broader scene testing remain open.

Both optimized builds passed 603 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,522,325 bytes with SHA-256 `998198bc9cdae39b6a4dfa3d96a0a3e415f066b24faa4932852119c1827434c6`.

**Development progress.** 23d 11h 38m 58s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-850) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_850.md).

## 2026-11-28 — Step 849 — Mask the sky in Camera Raw

Choose Sky in Camera Raw Masking to adjust the sky independently. Refine the mask with Add, Subtract or Intersect. Photato runs its bundled Core ML model locally. The authenticated API uses the same detector. When synchronizing masks, Photato recalculates the sky on each recipient.

On two real photos, Adobe and Photato edit footprints overlapped at IoU 0.93870 for the sunset and 0.47895 for the annotated street scene. Adobe changed 6,828 pixels of the indoor coffee control. Photato reported no sky and made no edit. These comparisons use −1 EV and a 256-code threshold on 16-bit sRGB exports. The complete RGB samples differ. The model still misses much of a procedural warm sky and misidentifies a procedural indoor scene.

Both optimized builds passed 600 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 84,123,778 bytes with SHA-256 `91f9e88e4141f85d4759d10d24254104c9db7653da45782a3044befb2d34e922`.

**Development progress.** 23d 10h 58m 43s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-849) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_849.md).

## 2026-11-28 — Step 848 — Select objects in Camera Raw

Brush over an area of interest or use Rectangle Select on one or more objects in Camera Raw. The Objects tool supports add, subtract, intersect and local adjustments. Undo revises the mask or the edit. The authenticated Photato API accepts the same normalized guides.

On an owned two-object DNG, Adobe and Photato edit footprints had intersection-over-union of 0.73133 for Brush, 0.74679 for the partial rectangle and 0.96782 for the rectangle enclosing both objects. The comparison used −1 EV edits, each app’s unedited control and a 256-code threshold on 16-bit sRGB samples. Whole-image RGB differed by 5,856.45, 5,970.77 and 5,837.38 codes on average.

Both optimized builds passed 587 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 81,952,157 bytes with SHA-256 `72f012b3b6034030e9425ff9aac0dcd5a2998d9634c664af1642179671df88d7`.

**Development progress.** 23d 10h 23m 56s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-848) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_848.md).

## 2026-11-28 — Step 847 — Synchronize Camera Raw masks across photos

Choose Masking in Camera Raw’s Synchronize Settings or Copy Selected Settings. Automatic Subject and Background selections recalculate on each recipient. Choose Merge to keep its other masks or Replace to use the donor’s masks. Undo restores the prior batch settings. The authenticated Photato API uses the same engine.

On two identical mirrored recipients, Adobe recalculated the mask while retaining the donor component ID and local −1 EV setting. Photato also recalculated coverage. The normalized center shifted from 0.49062 to 0.50955 and both Photato recipients produced identical RGB. With the unmasked TIFF as a reference and a 256-code change threshold, Adobe and Photato edit footprints overlapped at IoU 0.97043. The whole TIFF RGB samples differ by 4,118.58 codes and the local edit delta by 1,261.73 codes on average.

Both optimized builds passed 584 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 81,877,074 bytes with SHA-256 `e79ce96023848465f0ea179d6fb86a41af8c0574e72a18061afed83ac22508d7`.

**Development progress.** 23d 10h 7m 33s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-847) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_847.md).

## 2026-11-28 — Step 846 — Add Subject and Background masks to Camera Raw

Camera Raw can find a photo’s subject on the Mac. Choose Subject or Background in Masking and adjust Exposure, Color or the other local controls. Invert swaps the affected area. Add, Subtract and Intersect combine the result with existing components. The optional Photato API uses the same mask engine and history.

Captured Adobe Camera Raw 18.1.1 Subject and Background recipes on identical owned 768 × 768 linear DNGs. Compared local −1 EV edits using RGB samples from sRGB 16-bit TIFFs. For pixels with an edit above 256 codes, the edit footprints had intersection-over-union scores of 0.97056 (Subject) and 0.96922 (Background). The whole RGB outputs differed by 4,142.34 and 4,370.68 mean absolute 16-bit codes respectively. The unmasked baseline differed by 4,043.41 codes. That comparison measures rendered changes on one scene and leaves Adobe mask alpha and raw byte-equivalence open.

Both optimized builds passed 582 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes because grouped runs crashed in builds 844 and 845. The signed Universal macOS 14+ ZIP contains 81,792,493 bytes with SHA-256 `d996e7598fbd471cb0afb8199f23224e8b1821622657175d185d7a38683bc74d`.

**Development progress.** 23d 9h 41m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-846) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_846.md).

## 2026-11-28 — Step 845 — Align Camera Raw shortcuts and refine Auto Mask

L and R open Linear and Radial Gradient masks. Shift-L adds a Linear Gradient and Shift-U creates a Luminance Range in Masking. W toggles Auto Mask during Brush editing. Command-brackets and Shift-Command-arrow keys rotate the original. The Camera Raw workspace leaves text editing alone.

Auto Mask matches the measured reference coverage more closely on the held-out path. The local change in the rendered pixels is closer as well. The whole TIFF remains different and its mean error increased slightly. The RAW preview reuses validated geometry and produced the same draft coverage checksums in the benchmark.

Both optimized builds passed 579 selected tests, including the two new checks and the expanded projective suites. The Intel build ran under Rosetta. Both slices passed their offscreen checks in the extracted signed Universal macOS 14+ package. The ZIP contains 81,711,189 bytes with SHA-256 `e6b3e09a1ee9f29a75f131470480e518df34f4b7171ec647431cf0b5c45fcf56`.

**Development progress.** 23d 9h 16m 01s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-845) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_845.md).

## 2026-11-28 — Step 844 — Paint and erase Camera Raw masks

Press K in Camera Raw to paint a mask. Set Size, Feather, Flow and Density in Masking, or turn on Auto Mask to limit painting by source color. Erase has its own tip settings. Option temporarily switches paint and erase, and Shift-K adds a Brush component to the selected mask. One Undo removes one stroke. Brush strokes stay editable in version 103 native archives, supported XMP, and the Photato API.

A bounded overlay updates during a drag. The full RAW renderer commits the stroke after release. The tested Photoshop references still differ, especially for Auto Mask. End-to-end display cadence and physical tablet behavior remain open.

Both optimized builds passed 538 selected tests, including all five new Brush methods. The Intel build ran under Rosetta. The extracted Universal macOS 14+ ZIP passed signature and offscreen checks on both slices. The ZIP contains 81,694,234 bytes with SHA-256 `edc279d0dabd4055f0b8bbb9cb34ede8e2439a2435fa05f205df2fccab2b23e2`.

**Development progress.** 23d 8h 56m 31s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-844) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_844.md).

## 2026-11-28 — Step 843 — Sample colors with Camera Raw Color Range

Color Range can sample points and areas on an original RAW photo. Shift adds samples, and Option-click removes a marked sample. Refine changes the width of the selected range. A range can be added, subtracted or intersected with another component. Native archives preserve the recipe in version 102, and the API uses the same coverage as the preview.

The native test verified Shift-C, two samples, removal, Undo and an intersecting area. Cancel preserved the DNG checksum. The native archive and XMP retain editable samples. Photato writes its own XMP fields when newly created samples lack an Adobe color model.

Adobe Camera Raw accepted the corrected Photato point, area, and two-point XMP records. Adobe-rendered differences against the matching Adobe-authored recipes averaged 0.37–0.64 channel codes. All twelve native 16-bit TIFFs still differ from Adobe pixel output. [Validation](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_843.md).

Both optimized builds passed 533 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 8h 6m 36s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-843) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_843.md).

## 2026-11-28 — Step 842 — Preview RAW Exposure while dragging

Camera Raw displays a provisional frame when dragging the Light panel’s Exposure slider on an original RAW. The workspace combines rapid slider updates and keeps the preview visible while it develops the full file. A drag records one Undo entry. Done and Open become available after the final render. The API uses the same exact full-source result as before.

A live test on an owned 37.7-megapixel Bayer ramp visibly darkened the preview before full development completed. One Undo restored zero Exposure, and Cancel preserved the original DNG checksum. In a separate benchmark, the preview stage generated 47 warm frames at a 0.93 ms median. Full UI frame rate and optimized full-image times remain open.

Both optimized builds passed 530 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 7h 51m 52s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-842) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_842.md).

## 2026-11-28 — Step 841 — Apply global RAW Exposure before tone mapping

The Light panel’s global Exposure control now works in the RAW decoder’s linear stage. Global and local mask exposure share the same gain. When their combined EV reaches zero, the decoded samples are retained exactly. Older RAW recipes with a nonzero global Exposure can render differently when redeveloped. The separate Sensor Exposure control and the rendered Camera Raw Filter keep their existing behavior.

Adobe Camera Raw exported twelve 16-bit TIFFs from owned gray and chromatic Bayer fixtures. The change reduced mean absolute channel error on all ten adjusted renders, from 1,670.04–6,575.33 to 405.63–1,516.38 codes. Both unedited Photato controls matched build 840 byte for byte. Adobe pixels still differ.

In a live Camera Raw session, a drag to −1.01 EV darkened the preview and changed the histogram. One Undo restored the original exposure. The editable range kept its limits and no longer exposed an empty spatial overlay to assistive tools. A searchable Photato Help article covers Luminance Range.

Both optimized builds passed 528 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 7h 28m 50s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-841) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_841.md).

## 2026-11-28 — Step 840 — Select brightness bands with Camera Raw Luminance Range

Luminance Range now works as a standalone mask and as a component of a compound mask. The native workspace can sample a point or area, adjust the four brightness limits, invert the range, and display its luminance map. Camera Raw uses the same exposure-neutral samples for the preview, original RAW development, and Photato API.

An owned Adobe-authored DNG reopened with its original brightness limits. The live test sampled a different band, exercised Undo and Redo, and intersected it with a Linear Gradient. Implied rotation and crop remain aligned with the scene. Native archives preserve the editable range and positions in version 101.

Forty-eight Adobe TIFFs document the range response on grayscale and colored scenes. The native render confirms stable coverage while global exposure changes. Adobe output still differs. The largest difference on these inputs follows the global Exposure stage and is recorded separately from the luminance mask. [Validation and measurements](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_840.md).

Both optimized builds passed 527 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 6h 55m 27s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-840) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_840.md).

## 2026-11-28 — Step 839 — Edit Camera Raw compound gradient masks

Camera Raw can add, subtract, or intersect ordered Linear and Radial Gradients inside a mask. Each component can be edited, inverted, enabled, arranged, and removed. The preview and Photato API share the same coverage rules. Native archives use version 100 only when the document requires it, so older readers cannot silently lose a compound-mask recipe.

Live checks drew a subtractive Linear Gradient over an imported radial mask and then added an intersecting Radial Gradient. Undo and Redo preserved the two-component state. The authenticated API check covered duplicate IDs, rotated and cropped source editing, archive download and reopen, and exact retention of the original DNG.

Eight Adobe TIFF comparisons measured 19.16–172.64 mean absolute codes. Independent native and Adobe exposure controls explain most of the largest error on the test image. Exact Adobe pixels remain open. [Validation and measurements](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_839.md).

Both optimized builds passed 524 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 6h 13m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-839) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_839.md).

## 2026-11-28 — Step 838 — Apply masked exposure before the Camera Raw tone curve

Camera Raw applies the combined exposure from active gradient masks in the RAW decoder’s linear stage. Bounded image tiles keep the unmodified sensor cache available for subsequent edits. Where the combined EV is zero, Photato keeps the original decoded samples. The same processing is used in the native preview, Smart Objects and `raw.develop`.

Against three Adobe 16-bit sRGB TIFFs, average absolute channel error was 20.70–35.23 codes. Build 837 measured 191.60–335.49 on the same files. All 234,457 exterior pixels matched the unmasked Photato reference exactly. Exact Adobe pixels still differ across the tested images. [Validation and measurements](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_838.md).

In the live editor, the imported Feather 63 mask darkened at −1 EV and brightened at +1 EV. Undo restored the original setting. Debug checks also covered overlapping opposite exposures, mixed adjustments, orientation and source reuse. The 37.7-megapixel edit stayed file-backed, retained the original DNG and preserved the untouched patches byte for byte.

Both optimized builds passed 509 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 5h 45m 00s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-838) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_838.md).

## 2026-11-28 — Step 837 — Calibrate Camera Raw Radial Gradient feather

The Radial Gradient’s soft edge now extends past the editable ellipse. The native overlay and `raw.develop` share the new curve. Feather 0 keeps a hard edge, and Invert Gradient complements the mask.

Camera Raw 18.1.1 exported controlled 16-bit sRGB TIFFs from a flat Bayer DNG. Positive and negative exposure steps supplied separate calibration curves. The six held-out images compared 233,889 inferred coverage samples. The measured error fell from 0.0571–0.1090 RMSE to 0.0015–0.0045 in the compiled Swift implementation. The test includes rotated and small ellipses and intermediate Feather values. [Reference measurements](../PhotoCraftSwift/docs/CAMERA_RAW_RADIAL_FEATHER_837.json).

The live app reopened an Adobe mask at Feather 63 and displayed its soft and inverted overlays. Feather 0 produced a hard edge. Xcode built the app and 97 focused Debug tests passed. Direct 16-bit TIFF comparisons still found different RGB values in the baseline and masked outputs. The full RAW rendering pipeline and compound masks remain open.

Both optimized builds passed 506 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 5h 10m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-837) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_837.md).

## 2026-11-28 — Step 836 — Open the Workflow Guide from the toolbar and fit each step

Click the lightbulb immediately to the left of Export As to show or hide the Workflow Guide. Its tooltip is “Workflow Guide,” and Window › Workflow Guide opens the same panel. Help and the read-only capabilities catalogue list the toolbar entry.

The guide keeps its current width and fits the height of the current suggestions or step to the screen. Longer steps can scroll while Back, Show Me, Next and End Guide stay in a separate footer. An active cue stays clear of the larger panel when space allows.

The Xcode Debug app displayed the lightbulb in the requested position. It measured 245 pixels tall for layer suggestions, 265 for the first step, 249 for the next step and 265 again after Back. The live lesson used text and symbols. Ten Workflow Guide and two Help Debug tests passed, including the added screen-edge sizing test.

Both optimized builds passed 505 selected tests on Apple Silicon and translated Intel. The Universal ZIP was extracted, its signature was verified, and the app rendered an offscreen smoke image on both architectures.

**Development progress.** 23d 4h 32m 44s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-836) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_836.md).

## 2026-11-28 — Step 835 — Radial Gradient, Welcome Tour and searchable Help

Photato asks whether you’re coming from Photoshop the first time it opens. The switching tour shows the workspace, keyboard shortcuts and PSD handoff. The beginner tour opens a practice image and guides you from the first edit to export. Help › Hands-on Tutorials opens the tour again.

Help › Photato Help has 25 linked task articles, keyboard shortcut and keyword search, and a reference for the installed menus and tools. Start an eligible Workflow Guide lesson from an article to see its first step in the editor.

Camera Raw adds J for Radial Gradient. Draw, move, resize or rotate the ellipse, set Feather, and press X to invert. An edit saved to DNG kept 253,440 original sensor bytes and rendered in Adobe Camera Raw 18.1.1. Adobe's feather response extends beyond Photato's current approximation.

Both tour paths and Help were checked live on Apple Silicon. Xcode built the app and 112 focused Debug checks passed across the Camera Raw, Help and Workflow Guide runs. Both optimized builds passed all 504 selected tests on Apple Silicon and translated Intel, including six new tests. The ad-hoc signed Universal ZIP was extracted and verified, and the app rendered an offscreen smoke image on both architectures.

**Development progress.** 23d 4h 16m 54s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-835) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_835.md).

## 2026-11-28 — Step 834 — Add editable Camera Raw Linear Gradient masks

Press M to open Masking on an original-backed RAW image. Draw and move a Linear Gradient, drag its handles, and adjust exposure or color inside its editable coverage. The name commits with Return or Tab. A DNG or XMP can carry the mask.

Photato imported Adobe’s −1.25 EV mask. Adobe Camera Raw 18.1.1 reopened the Photato-written −1 EV DNG and displayed the gradient. The final native save retained 253,440 original sensor bytes and reopened with the name and endpoints intact. The Adobe fixture’s complete bytes stayed the same.

97 focused Debug tests passed at this step.

`raw.develop`, `raw.inspect` and `cameraRaw.settings.convert` share the typed mask recipe. The round trip currently covers supported single-component Linear Gradients. Compound, brush, radial and adaptive masks, Adobe-side editing and exported byte comparisons remain open.

See [Adobe Camera Raw masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html) and [Adobe shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Both optimized architectures passed all 489 selected tests, including the three new mask tests. Intel ran under Rosetta. Both Universal slices rendered offscreen and the extracted signature verified. The macOS 14+ ZIP contains 80,971,430 bytes with SHA-256 `ba4d80e4f8e6dc3b968b8d68b94b823180f91bb955cca7fb95ab95ac76ed4a9f`.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-834) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 833 — Transfer Guided Upright across RAW orientations

The filmstrip, clipboard and `raw.synchronize` transfer editable guides and projection into the target’s axes while retaining its TIFF orientation.

Adobe references covered four orientations, two constrain states and a tilted crop. Eight Photato results retained 2,084,464 original payload bytes. The largest normalized crop-coordinate difference was 0.0000013. In Photato’s renderer, 906,036 of 1,540,088 Float32 words matched across the two sets.

94 focused Debug tests passed at this step.

Geometry-only transfer retains the target’s crop. Full Adobe rendering, manual geometry and lens combinations remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-833) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 832 — Copy and paste Camera Raw edits

Command-C captures the default groups. Option-Command-C selects groups. Command-V applies the recipe to one photo or the filmstrip selection as one Undo step.

The native clipboard transferred +0.85 EV and a separately selected 7 by 4 crop. Both donor files stayed byte-identical. The four saved targets retained 1,308,824 original payload bytes.

91 focused Debug tests passed at this step.

The optional `raw.settings.copy` operation returns the recipe, including original sensor dimensions when needed. Apply it using `raw.synchronize`. Interchange with Adobe’s clipboard remains open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-832) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 831 — Synchronize Camera Raw crop and geometry

Option-S opens the filmstrip’s Synchronize controls. Option-Shift-S repeats the last choices. Crop & Geometry is unchecked by default, and a batch has one Undo step.

The measured Adobe transfer kept each target’s orientation and scaled the crop by the ratio of sensor diagonals. Photato matched the recorded crop coordinates within one millionth of the frame and retained 654,412 original payload bytes.

88 focused Debug tests passed at this step.

`raw.synchronize` accepts Crop & Geometry and also retains Geometry-only compatibility. The tested sample geometry matched across differently sized sensors. Independent RGB development in Adobe remains open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-831) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 830 — Keep custom Camera Raw crop ratios in DNG and XMP

Camera Raw stores the ratio in sensor axes, displays it in the photo’s current orientation, and keeps the four crop coordinates when the ratio is unlocked.

Adobe Camera Raw 18.1.1 stored a 7 by 4 ratio using CropWidth, CropHeight and CropUnit 3. Photato reproduced the measured dimensions and the crop fields. Adobe showed the ratio after reopening Photato’s rotated DNG. The comparison retained 763,710 original payload bytes. Using the same Photato pipeline to reopen the tested output retained 741,468 Float32 RGBA words.

85 focused Debug tests passed at this step.

The optional API takes `settings.crop.aspectRatio` through `raw.develop`. Physical-size units and independent Adobe color and resampling remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-830) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_834.md).

## 2026-11-28 — Step 829 — Rotate and flip selected Camera Raw photos

Rotate or flip a selection in the Camera Raw filmstrip or Grid. Each photo turns relative to its own orientation and keeps its crop and adjustments. The selection changes in one Undo step, and thumbnails reflect the new orientation immediately.

Adobe Camera Raw rotated an upright DNG from TIFF orientation 1 to 6 and a mirrored DNG from 2 to 7 in the same selection. The unselected DNG kept its original bytes and 12.50° crop. Photato matched both orientation changes and the exact native permutation across 1,013,760 Float32 RGBA words. The two DNG writes retained 515,128 original payload bytes.

Adobe Camera Raw 18.1.1 supplied the three-photo reference. The native workspace verified selected-photo rotation and Undo. [Adobe Camera Raw keyboard shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Xcode built the app. All 83 focused Debug tests passed. Both optimized architectures passed all 475 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Crop preset interchange, full Adobe RAW color and resampling, uncommon legacy geometry and orientation combinations, and physical-platform qualification remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-829) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_829.md).

## 2026-11-28 — Step 828 — Rotate and flip Camera Raw originals

Camera Raw can rotate a photo 90° left or right and flip it horizontally or vertically. The crop remains editable, including its Straighten angle. Undo restores the previous orientation.

Adobe Camera Raw stored horizontal flip as TIFF orientation 2 and clockwise rotation as 6. The latter retained the four crop coordinates and the separate 12.50° angle. Photato read both Adobe DNGs and wrote matching orientation metadata. Its native comparisons checked 590,980 exact Float32 RGBA words and 515,392 retained original payload bytes. Adobe reopened the Photato crop copy at 12.50°.

R, L and both Command bracket shortcuts were verified in the native workspace. Both native flip controls were exercised on the owned Bayer photo. [Adobe Camera Raw keyboard shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Xcode built the app. All 81 focused Debug tests passed. Both optimized architectures passed all 473 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Complete Adobe RAW color and resampling equivalence, crop preset interchange, synchronized multi-photo orientation, legacy non-upright Geometry combinations, and supported physical platforms remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-828) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_828.md).

## 2026-11-28 — Step 827 — Add Camera Raw Crop and Straighten

Camera Raw can draw, move and resize an editable crop. The native pane includes aspect presets, a lock, Straighten, angle and position controls, arrow-key nudging and Reset Crop. The original sensor data stays available, and Undo restores the previous frame.

Adobe Camera Raw 18.1.1 reopened the tested Photato DNG at 12.50° and 145 × 145 px. Photato also reopened Adobe’s crop at that size. Saving and reopening the Photato DNG preserved 254,570 original payload bytes and 84,100 native RGBA values. The independent Adobe and Photato 16-bit sRGB TIFFs measured 145 × 145 px, with 2,259 exact matches across 63,075 linear RGB components and a mean absolute difference of 0.01513.

The native app accepted C, drawing, moving, resizing, nudging, aspect presets, straightening, Reset, Undo and Cancel on an owned Bayer photo. [Adobe Camera Raw crop controls](https://helpx.adobe.com/ca/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/rotate-crop-retouch-images-camera.html).

Xcode built the app. All 79 focused Debug tests passed. Both optimized architectures passed all 471 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Exact Adobe resampling and color output, crop preset interchange, 90° Rotate and Flip in the Crop workspace, interactions with Upright, the revised lock control’s final live recheck, and physical-platform and latency checks remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-827) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_827.md).

## 2026-11-28 — Step 826 — Add automatic Camera Raw Upright modes

The Camera Raw Geometry panel offers Auto, Level, Vertical and Full. Photato estimates perspective from long edges in the sensor image. The corrected preview, manual Geometry controls and Constrain Crop share the same renderer. Choose Recalculate Upright to analyze the photo again.

Adobe Camera Raw 18.1.1 stored four distinct mode settings. On the 360 × 352 grid the saved transforms were all identity. The larger architecture grid yielded Adobe corrections in every mode. Photato retained the imported matrices, while its independently computed projections differed. Each Photato DNG retained its original sensor samples and reopened with the same correction and raster. A second analytical fixture confirmed that Full can correct both axes independently of Vertical.

Captured the installed Adobe panel and XMP results on two project-owned synthetic Bayer photos. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

Xcode built the app. All 77 focused checks passed. Both optimized architectures passed all 469 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Adobe and Photato estimate different transforms on the measured reference. Broader scene analysis, exact rendered output, guide loupe, rotated RAW crops and physical-platform checks remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-826) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_826.md).

## 2026-11-28 — Step 825 — Keep automatic Camera Raw crops in DNG and XMP

The Camera Raw Save Settings command, DNG export and RAW sidecars save the crop calculated by Constrain Crop. A Photato export reopens with an automatic crop that updates when Geometry changes. External changes to the crop or geometry retain the portable crop when the file comes back.

The production DNG opened at 299 × 292 in Adobe Camera Raw with Constrain Crop selected. Photato reopened it at 299 × 292 with an identical raster and the original sensor payload. An Adobe edit on a disposable copy opened in Photato at 215 × 231 with all four guides. Its crop rectangle took precedence over the unchanged Photato marker.

Camera Raw 18.1.1 read and edited the crop written by Photato. The file retained the portable control state through both opens. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

Xcode built the app. All 73 focused checks passed. Both optimized architectures passed all 465 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The measured crop round trip matches dimensions and saved bounds. Adobe pixel output still differs. Automatic Upright modes, guide loupe, rotated RAW crops, and physical hardware tests remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-825) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_825.md).

## 2026-11-28 — Step 824 — Preserve editable Photato guides in Adobe Camera Raw

Photato-authored Guided Upright corrections now include the projection context in editable DNG and XMP. Saving older Photato guide metadata adds the missing fields. An unchanged imported correction retains its existing context.

Adobe Camera Raw 18.1.1 reopened the four guides from the DNG produced by Photato’s build. Dragging one endpoint changed the projected preview. The attempted edit was cancelled, preserving the test export. The original Bayer payload remained unchanged and Photato rendered its separate Adobe reference exactly as in build 823.

Twelve DNG variants isolated the evaluation context needed to apply the guide transform. The complete context worked alongside Photato’s original precise coefficients and XMP encoding. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

Xcode built the app. All 66 focused checks passed. Both optimized architectures passed all 462 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Adobe Camera Raw opened the Photato DNG with the guided projection and a full 360 × 352 frame. Photato’s automatic constrained crop was 299 × 292. A control with explicit bounds opened at 299 × 292 in Adobe and kept the same Photato raster. Automatic crop export, automatic Upright modes, guide loupe, exact Adobe pixel output and physical-platform tests remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-824) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_824.md).

## 2026-11-28 — Step 823 — Straighten RAW photos with Guided Upright

Draw up to four horizontal or vertical guides on a Camera Raw photo. The preview applies a correction after the second guide. Drag endpoints or edit their values in Geometry, hide the overlays, and clear or undo the correction. The original sensor image remains editable.

In the live app, two drawn guides straightened the sides of the test grid. Moving an endpoint updated its values. Clear Guides and Undo restored both guides, and Cancel preserved the source. The rendered TIFFs from the Adobe guide settings both measured 272 × 266. The mean absolute difference across 217,056 linear RGB components was 0.02449, with no uncovered Photato pixels.

Camera Raw 18.1.1 saved four guides and a normalized projective transform on a project-owned Bayer fixture. The saved transform aligns both vertical and both horizontal reference lines. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

Xcode built the app. All 65 focused checks passed. Both optimized architectures passed all 461 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Adobe and Photato output pixels still differ. Automatic Upright modes, the guide loupe, Adobe reopening of Photato-authored guides, and physical-platform tests remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-823) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_823.md).

## 2026-11-28 — Step 822 — Add manual Camera Raw Geometry

Camera Raw can correct Vertical and Horizontal perspective, Rotate, change Aspect and Scale, and move the photo with Offset X and Offset Y. Constrain Crop trims geometry borders within the photo aspect. The native workspace saves the original sensor data and can Undo the corrections.

The native panel imported the seven Adobe XMP values. Editing Offset X to 11.25 and pressing Undo restored 7.5. Reset Geometry restored the neutral values. The Adobe and Photato TIFFs both measured 325 × 318. The mean absolute difference across 310,050 linear RGB components was 0.02608.

Camera Raw 18.1.1 exported eleven controlled transformations of an owned Bayer photo. Its saved crop constrained the photo at its original aspect ratio. [Adobe Camera Raw Geometry controls](https://helpx.adobe.com/in/camera-raw/desktop/edit-and-enhance-images/crop-rotate-and-geometry/automatic-perspective-correction-camera-raw.html).

Xcode built the app. All 62 focused checks and the separate authenticated interchange workflow passed. Both optimized architectures passed all 458 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The manual renderer uses a projective approximation. Adobe geometry and file bytes still differ. The automatic and Guided Upright tools, RAW Crop workspace and physical-platform checks remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-822) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_822.md).

## 2026-11-28 — Step 821 — Retain JPEG XL transparency in Camera Raw DNG imports

Camera Raw restores transparent edges from tiled 8-bit JPEG XL masks in supported panorama DNGs. Image I/O decodes the original grayscale samples. The full mask uses mapped scratch storage.

The desktop RAW engine reopened a 6,135 × 4,509 Adobe panorama. All 27,662,715 alpha samples matched the reconstructed transparency plane. An additional 735 × 402 test retained all 295,470 samples through both authenticated API interfaces.

The large reference came from Camera Raw 18.1.1 and used thirty 1,024 × 912 JPEG XL mask tiles. The Photato build before this change read the five sampled points as opaque. The new DNG import preserves their stored alpha. [Adobe DNG specification](https://helpx.adobe.com/camera-raw/desktop/dng-and-file-formats/digital-negative.html).

Xcode built the app. All 58 focused checks passed, plus the two-interface API workflow. Both optimized architectures passed all 454 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Image I/O cleared the trailing sample of some small odd-size fixtures. The current decoder rejects odd-size tiles below 65,536 pixels. The current evidence covers opacity. Adobe color, crop, RAW encoding and physical Intel and macOS 14 qualification remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-821) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_821.md).

## 2026-11-28 — Step 820 — Fill edges on full-resolution Camera Raw panoramas

Camera Raw Fill Edges works on panoramas above the previous 4 MP limit, including results from HDR Panorama. Large scenes estimate donor patches from a bounded overview and sample the original detail into the gaps. The merge preview clears and disables Auto Crop while Fill Edges is on.

The Camera Raw filmstrip merged two 4,320 × 4,224 exposures. It filled 1,406,976 transparent or partly transparent pixels and preserved 26,910,720 covered pixels at exact Float32 RGB values. The 170,001,420-byte desktop DNG matched the authenticated download byte for byte. Both originals kept their hashes. Six small Fill Edges DNGs matched the previous build.

Adobe Camera Raw 18.1.1 cleared Auto Crop when Fill Edges was enabled and left it unchecked when the control became available again. Adobe merged the same sources at 6,142 × 4,606 and reopened the Photato DNG at 6,144 × 4,609. [Adobe Camera Raw panorama workflow](https://helpx.adobe.com/camera-raw/desktop/hdr-and-advanced-output/create-panoramas.html).

Xcode built the app. All 70 focused checks passed, plus the large desktop and HTTP workflow. Both optimized architectures passed all 453 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The full-size comparison covers one pair of owned sources. Adobe geometry, patch placement, color and compressed DNG bytes still differ. The advertised ceiling and physical Intel and macOS 14 operation need further qualification.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-820) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_820.md).

## 2026-11-28 — Step 819 — Stitch full-resolution Camera Raw panoramas

Camera Raw panorama registration keeps its reduced feature analysis while projection, stitching and Boundary Warp process the original samples in disk-backed bands. Panoramas preserve full-canvas transparency and editable Auto Crop in DNG.

The native filmstrip merged two 4,320 × 4,224 exposures. Its 198,322,378-byte DNG matched the authenticated Photato download byte for byte. Reset Crop recovered the scene and sampled opacity. Both originals kept their hashes. Six small DNG controls matched the previous build across all three projections and both warp settings. A separate native engine probe fused four 18 MP exposures and reopened a 6,145 × 4,608 HDR panorama.

Adobe Camera Raw 18.1.1 merged the same exposures using Perspective, Boundary Warp 35, Auto Crop and Apply Auto Settings. Adobe displayed a 6,129 × 4,005 crop. Photato produced 6,144 × 4,093. Adobe Camera Raw reopened the Photato DNG with editable settings. [Adobe Camera Raw panorama workflow](https://helpx.adobe.com/camera-raw/desktop/hdr-and-advanced-output/create-panoramas.html).

Xcode built the app. All 69 focused checks passed, plus the large desktop and HTTP workflow. Both optimized architectures passed all 452 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The Camera Raw working limits are 96 MP per input and output and 384 MP across source positions. Fill Edges remains limited to 4 MP. The Adobe Fill Edges control reached 6,142 × 4,606. Adobe geometry, auto tone, compressed tiles, file equality and physical-platform performance remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-819) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_819.md).

## 2026-11-28 — Step 818 — Merge high-resolution Camera Raw HDR brackets

Camera Raw HDR Merge now uses disk-backed raster bands for large brackets and processes deghost coverage in scratch storage. The authenticated command streams its DNG in bounded chunks. Opening the result in the filmstrip retains editable tone settings.

The native filmstrip merged three 8,192 × 5,120 exposures with alignment and High deghosting. Its 251,753,964-byte DNG matched the authenticated Photato download byte for byte. All three originals kept their hashes. Four small DNG controls matched the previous engine byte for byte across the deghost settings.

Adobe Camera Raw 18.1.1 merged the same three exposures using Align, Auto Settings and High deghosting. Both files retained 8,192 × 5,120 raw sample dimensions. Adobe stored a compressed tiled image and an 8,179 × 5,112 display crop. Adobe Camera Raw reopened Photato’s uncompressed full-size DNG and read its +0.52 Exposure adjustment. [Adobe Camera Raw limits](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/introduction-camera-raw.html).

Xcode built the app. All 58 focused tests and one large native and HTTP workflow check passed. Both optimized architectures passed all 432 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The working limits are 96 MP per exposure and 384 MP across the bracket. The large test covered 41.94 MP per exposure. Larger RAW panoramas, resource limits on other Mac configurations, Adobe alignment and deghost fidelity, and Adobe file equality remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-818) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_818.md).

## 2026-11-28 — Step 817 — Merge bracketed RAW photos into HDR panoramas

Use Merge to HDR Panorama from the Camera Raw filmstrip. Photato finds complete brackets in capture order, fuses each position onto the same scene-linear exposure scale, then stitches the panorama. The editable DNG retains highlight values, transparency, crop and optional automatic tone settings.

The nine-photo test grouped three exposures per position and preserved 444 pixels above reference white, reaching a peak scene sample of 1.956. In the fixed-order Perspective reference, Photato developed a 733 × 364 crop and Adobe produced 731 × 363. The mean absolute linear RGB difference was 0.0535 over their overlapping opaque crop with the same Apple decoder.

Adobe Camera Raw 18.1.1 accepted three brackets with equal exposure offsets and different base exposures. The live Photato menu merged the same nine originals into a tenth filmstrip photo. Adobe reopened the saved Photato DNG and showed its editable exposure. All nine original files retained their hashes. [Adobe Camera Raw panorama workflow](https://helpx.adobe.com/camera-raw/desktop/hdr-and-advanced-output/create-panoramas.html).

Xcode built the app. All 54 focused application and imaging checks passed, including three added tests. Both optimized architectures passed all 429 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Larger brackets, real camera and moving-subject comparisons, and exact Adobe pixel and projection fidelity remain open. The working limits are 16 MP per exposure, 32 MP per bracket, 32 MP across the fused positions and 16 MP for the panorama.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-817) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_817.md).

## 2026-11-28 — Step 816 — Stitch Camera Raw panoramas with an editable crop

Select overlapping RAW photos and press Command-M to preview a Spherical, Cylindrical or Perspective panorama. Boundary Warp and Fill Edges refine the edges. Auto Crop records an editable setting and retains the full stitched scene and transparency. Command-Shift-M goes to the save step with the remembered options.

Three owned RAW inputs registered with 173 matches. Adobe and Photato produced a 733 × 364 crop in the fixed-order perspective comparison. Both files were developed through the same Apple decoder for the comparison. Their mean absolute linear RGB difference was 0.0368. Photoshop Camera Raw also opened a separate Photato-saved DNG from the live workflow, with its 735 × 364 crop and the editable settings in place.

The native filmstrip opened Command-M, applied Perspective with Command-3, saved a fourth photo from three originals, and verified Reset Crop and Undo. Adobe Camera Raw 18.1.1 reopened the saved DNG. [Adobe Camera Raw panorama workflow](https://helpx.adobe.com/camera-raw/desktop/hdr-and-advanced-output/create-panoramas.html).

Xcode built the app and 51 focused application and imaging checks passed, including four added checks. Both optimized architectures passed all 426 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

HDR Panorama, larger brackets and exact Adobe projection, edge synthesis and rendered samples remain open. Photo registration supports 16 MP per source, 32 MP combined and a 16 MP result. Fill Edges supports up to 4 MP. Photato reads its standard 8-bit uncompressed transparency plane. Adobe’s compressed transparency planes still need qualification.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-816) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_816.md).

## 2026-11-28 — Step 815 — Apply editable HDR automatic tone and color

Apply Auto Settings in Camera Raw HDR Merge now writes Exposure, Contrast, Highlights, Shadows, Whites, Blacks, Vibrance and Saturation into the output DNG as editable Camera Raw settings. The dialog preview uses the same settings.

Across six owned scenes, mean Exposure error against Adobe fell from 0.73 to 0.26 stops. The other seven sliders averaged 10.5 points from Adobe, down from 31.5. The DNG sensor payload was byte-identical with Auto on and off in all six Photato scenes. Adobe also retained its compressed sensor payload with Auto on and off in the textured scene.

Adobe Camera Raw 18.1.1 wrote recipes for six owned 512 × 384 DNG brackets, including a terrace scene withheld while designing the adjustments. The independently read XMP and encoded sensor hashes are linked below. [Adobe Camera Raw HDR shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Xcode built the app and all 47 focused application and imaging checks passed, including four added checks. Both optimized architectures passed all 422 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

On the withheld terrace scene, the seven slider values improved on average, and Exposure diverged by 0.77 stops where the previous Exposure was 0.06 stops off. These results measure XMP settings and sensor payload preservation. Adobe-rendered pixels, real-world scenes, larger brackets and deghosting remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-815) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_815.md).

## 2026-11-28 — Step 814 — Fuse scene-linear HDR exposure brackets

Camera Raw merges linear sensor samples using shutter time, aperture and ISO. The middle exposure supplies the reference frame and white balance. Reliable samples recover highlight detail while the deghost mask can restore the reference where subjects move.

On one stationary synthetic bracket, the mean decoded RGB difference from Adobe fell from 0.08634 to 0.04297. On a textured bracket with known translations and motion, it fell from 0.08420 to 0.06289, and the merge corrected both known translations. A separate test confirmed that alignment keeps the stationary bracket stationary.

Adobe Camera Raw 18.1.1 produced the two reference DNGs from owned synthetic input. Decode comparison used the same Apple 8.dng decoder for both outputs. [Adobe Camera Raw HDR shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Xcode and 43 focused application and imaging tests passed, including the existing HDR Pro cases and three new radiance, alignment and deghost cases. Both optimized architectures passed all 418 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The tested Adobe files and decoded pixels still differ. The shifted fixture tests translation rather than perspective changes. Adobe deghost masks, the full Auto Settings recipe and higher-capacity HDR merges remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-814) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_814.md).

## 2026-11-28 — Step 813 — Merge Camera Raw exposures into editable HDR DNGs

Select two or more RAW brackets and use Merge to HDR. The preview supports alignment, automatic exposure, three deghost strengths and an overlay. The result returns to the filmstrip as an editable DNG.

Option–M opened the preview on three owned brackets, and Option–Shift–M opened the destination picker. The regular merge added a fourth photo and preserved all source bytes. Adobe Camera Raw rendered a Photato-generated linear DNG and allowed exposure edits. Native and authenticated API DNG downloads matched byte for byte with identical inputs and settings.

Adobe Camera Raw 18.1.1 confirmed Align Images and Apply Auto Settings as initial defaults, with Deghost Off. [Adobe Camera Raw shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Xcode and forty focused application and imaging tests passed, including the ten existing HDR merge workflow cases. Both optimized architectures passed all 415 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The merge kernel reuses Photato’s photographic HDR engine. Automatic settings currently embed a single calculated exposure adjustment. Adobe’s result used JPEG XL and multiple tone adjustments. The tested decoded RGB samples and complete file bytes differ from Adobe’s result. RAW-specific fusion, larger brackets and exact render parity remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-813) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_813.md).

## 2026-11-28 — Step 812 — Hide and reveal photos in Camera Raw sessions

Use the Photo menu or a thumbnail’s contextual menu to hide photos, isolate a selection, or reveal hidden photos. The filmstrip and Grid share visibility. A new Camera Raw session starts with every photo visible.

In the native app, Show Only This Photo isolated one of three test DNGs in both views. Hide Photo emptied Grid, and its empty-state button restored all three. Cancel preserved the source bytes.

Commands follow Adobe’s documented session visibility workflow. [Hide photos in Camera Raw](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/hide-photos-during-a-camera-raw-session.html).

Xcode built the app and all twenty-four focused application tests passed, including returning hidden photos with their filters and saving edits to a hidden DNG. Both optimized architectures passed all 401 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The current installed Adobe Camera Raw predates these commands. Native controls were tested on owned files, with the Adobe documentation as the reference. Stacks and automatic grouping remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-812) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_812.md).

## 2026-11-28 — Step 811 — Save deselected Camera Raw edits when closing with Done

Done saves the changed photos across the Camera Raw session, including photos currently deselected or filtered out. Photato leaves files with unchanged settings and marks untouched.

Adobe Camera Raw 18.1.1 wrote a four-star rating and a red label to an owned DNG after a different photo was selected. The selected, unedited original was byte-identical. A Photato test reproduced those XMP values when a filter left no visible selection and verified the original sensor payload and unedited file bytes.

The live Adobe comparison tested Done and inspected both file hashes and XMP fields after closing the dialog. [Adobe Camera Raw save workflow](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/navigate-open-save-images-camera.html).

Xcode built the app and all twenty-two focused application tests passed. Both optimized architectures passed all 399 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

Open Image and Open as Object have their existing selected-photo behavior. Adobe’s persistence rules for deselected photos when opening images, and the dedicated Hide Photo controls, still need separate qualification.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-811) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_811.md).

## 2026-11-28 — Step 810 — Refresh Camera Raw thumbnails from developed photos

The filmstrip and Grid can show a thumbnail from the developed preview. Selecting a DNG with no usable embedded thumbnail fills both views after preview rendering. Thumbnails for the active draft update after an adjustment.

A synthetic DNG whose red label was written in Adobe Camera Raw previously displayed a placeholder. The native Photato window now showed the image in both the filmstrip and Grid. Cancel left the original bytes intact.

Camera Raw’s thumbnail browsing workflow is documented by Adobe. [Adobe Camera Raw Grid](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/navigate-open-save-images-camera.html).

Xcode built the app and all twenty-one focused application tests passed. The new case checks bounded preview size, pixel change after an exposure edit, fallback after Undo and an exact source file. Both optimized architectures passed all 398 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The current photo’s render refreshes its thumbnail. Other photos use their embedded thumbnail until viewed or edited as the active photo. Automatic refresh of every non-active photo in a batch remains open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-810) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_810.md).

## 2026-11-28 — Step 809 — Browse and edit photos in Camera Raw Grid

Press G to switch the Camera Raw preview to Grid. Double-click a thumbnail to return to Loupe. Both views share selection, ratings, labels, filters and sorting. Grid keeps the adjustments and source information available.

In the native macOS window, three owned DNGs populated Grid. Option–Plus increased the thumbnail size and period hid cell information. Shift-click selected two photos. A 0.75 sensor exposure edit was still present on the second photo after opening it in Loupe.

Grid behavior follows the published Adobe Camera Raw browsing workflow. [Adobe Camera Raw Grid](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/navigate-open-save-images-camera.html).

Xcode built the app and all twenty focused application tests passed. Both optimized architectures passed all 397 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The live comparison covered Photato’s camera-raw window and the documented Adobe workflow. Developed thumbnails, Stacks, virtual copies, and a live comparison against a Grid-capable Adobe build remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-809) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_809.md).

## 2026-11-28 — Step 808 — Inspect and sort Camera Raw photo metadata

Camera Raw can show a photo’s filename, format, size, camera, lens, capture time, caption and copyright. Sort by capture date, file type, camera or lens without changing the selected photos.

The native workspace sorted two owned DNGs by their actual capture instants across different time zones. Their displayed wall times run in the opposite order. Both originals remained byte-identical after inspection and sorting.

The field list follows Adobe’s Photo Info documentation. [Adobe Camera Raw overview](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/introduction-camera-raw.html).

Xcode built the app. All eighteen focused application tests passed. Both optimized architectures passed all 395 selected tests. Intel ran under Rosetta. Both Universal slices rendered offscreen.

The tests used owned DNGs and the authenticated HTTP endpoint. Photo Info’s layout and sorting were not compared against Adobe’s newer full Grid workspace. Grid, Stacks and Adobe renderer comparisons remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-808) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_808.md).

## 2026-11-28 — Step 807 — Rate and filter Camera Raw photos

The Camera Raw filmstrip can rate, label, sort and filter its photos. Number keys assign stars and color labels. A rating or label can use the existing XMP sidecar or an embedded DNG packet. Rating-only saves preserve Camera Raw adjustments.

Adobe Camera Raw 18.1.1 stored four stars and Red on both selected DNGs. Photato’s native window displayed those marks and filtered out the unmarked photo. A separate embedded DNG round trip wrote the same XMP values and preserved the sensor payload and every developed Photato sample.

The tested XMP values agree with the live Adobe reference. [Adobe Camera Raw keyboard shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

Xcode built the app. All sixteen focused application tests passed. The new cases cover filtering, Undo and Redo, clearing an inherited label, retaining unrelated metadata, and the authenticated source-settings save. Both optimized architectures passed all 393 selected cases. Intel ran under Rosetta. Both signed Universal slices rendered offscreen.

The native test checked reopening and filtering. The embedded save was verified separately through the native RAW engine. Grid, Stacks and the full Adobe renderer and export-byte comparison remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-807) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_807.md).

## 2026-11-28 — Step 806 — Save multiple developed Camera Raw images

Save Images exports selected photos from the Camera Raw filmstrip to TIFF, JPEG, PNG or PSD. It uses each photo’s saved draft, the current Camera Raw output and the native encoding settings.

Command-S opened the native Save Developed Images chooser. The selected owned RAWs produced two 512 × 384 RGB16 TIFFs. The existing TIFF kept its bytes and the new file received a numbered name. The two original DNGs kept their hashes.

The format bytes were compared with separately encoded Photato files. [Adobe Camera Raw processing and export workflow](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/navigate-open-save-images-camera.html).

Xcode built the app. Thirteen focused application checks passed. The new cases verify collision-safe desktop output and byte-for-byte TIFF comparisons between the authenticated download and separately encoded outputs. Both optimized architectures passed all 390 selected cases. Intel ran under Rosetta. Both signed Universal slices rendered offscreen.

RAW filmstrip ratings, Grid, Stacks and Adobe output comparisons remain open. The authenticated ZIP uses the advertised transfer budget. Desktop export stages each file on disk.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-806) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_806.md).

## 2026-11-28 — Step 805 — Open and synchronize multiple Camera Raw photos

Select several Camera RAW files in File → Open to edit them together. The filmstrip keeps an independent settings draft for each source, applies changed controls to the selection, and copies chosen settings groups from the active photo.

Command-A selected the three owned DNGs. Option-S opened Synchronize Settings, and Command-Option-O opened three editable RGB16 Background tabs. The RAWs and existing sidecar kept their original hashes. The focused tests also check selected-copy pixels, Undo and Redo, and atomic API validation.

The selected and active controls follow the documented Adobe multi-image editing workflow. [Adobe Camera Raw filmstrip](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/navigate-open-save-images-camera.html).

Xcode built the app. All eleven focused application tests passed. Both optimized architectures passed all 388 selected cases, including the filmstrip and authenticated API checks. Intel ran under Rosetta. Both signed Universal slices rendered offscreen.

The filmstrip opens when every selected file is Camera RAW. Batch developed-image export, rating and stacking controls, and the direct Adobe pixel comparison remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-805) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_805.md).

## 2026-11-28 — Step 804 — Apply Dehaze to full-size Camera Raw images

Camera Raw Dehaze now applies to supported sensor images above 36 megapixels. All existing Photato spatial Camera Raw controls have a paged path in this build.

The production RAW development command applied Dehaze to the owned 8,192 × 5,120 DNG with contrast and returned 10,240 mapped tiles. Five inspected RGB samples changed, including adjacent rows across a band boundary. The sampled alpha and all source-file bytes were retained. Using the same native decoder and opening path, a separate build 801 Debug probe retained the full 16,000 × 10,000 sensor and original bytes of a canonical DNG.

The exact comparisons use the existing Photato renderer. Adobe Dehaze and RAW output comparisons remain open.

Xcode built the app. All seven focused core tests passed. The new case verifies every stored sample of positive and negative Dehaze in RGB16 and linear Float32, including a combination with local tone and Detail. Both optimized architectures passed all 386 selected cases, including authenticated capability discovery. Intel ran under Rosetta. Both signed Universal slices rendered offscreen.

The camera and RAW layout must be supported at full size by the Apple decoder. The 65,000-pixel side and 512-megapixel area are admission bounds. The installed decoder does not return full-size rasters for the tested canonical DNGs at those two bounds.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-804) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_804.md).

## 2026-11-28 — Step 803 — Apply local tone to full-size Camera Raw images

Camera Raw can adjust Highlights, Shadows, Texture and Clarity on supported sensor images above 36 megapixels. The native processor uses the full image dimensions to choose the filter radii.

The production RAW development command applied all four controls to the owned 8,192 × 5,120 DNG and returned 10,240 mapped tiles. Five inspected RGB samples changed, including adjacent rows across a band boundary. The sampled alpha and all source-file bytes were retained.

The output comparisons use the existing Photato renderer. Adobe tone and RAW output comparisons remain open.

Xcode built the app. All six focused core tests passed. The new test covers RGB16 and linear Float32 with partial alpha, both with and without Detail sharpening. Each stored sample matches the dense Photato renderer. Both optimized architectures passed all 385 selected cases, including authenticated capability discovery. Intel ran under Rosetta. Both signed Universal slices rendered offscreen.

Dehaze still has a 36-megapixel limit in this build. The maximum RAW sensor dimensions depend on the Apple decoder.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-803) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_803.md).

## 2026-11-28 — Step 802 — Sharpen and reduce noise in full-size Camera Raw images

The Camera Raw Detail controls can sharpen and reduce luminance and color noise in eligible images above 36 megapixels. The app filters native Float32 scratch planes on disk, using the same edge handling as the dense renderer.

An offscreen run through the RAW development command processed the owned 8,192 × 5,120 DNG with all three Detail controls into 10,240 mapped tiles. Five inspected RGB samples changed, including adjacent rows across a band boundary. The sampled alpha and all source-file bytes were retained. Apple Silicon Release processed the adjustments in 23.46 seconds and reproduced every inspected Debug sample.

The exact comparisons use Photato’s dense renderer as the reference. Adobe comparison remains open.

Xcode built the app. All five focused core tests passed. The new cases compare filter-stage Float32 words and every stored sample of the RGB16 and linear Float32 result. Both optimized architectures passed all 384 selected cases, including authenticated capability discovery. Intel ran under Rosetta. Both signed Universal slices rendered offscreen.

Shadows, highlights, clarity, texture and dehaze still use the 36-megapixel limit. The source must be supported at full size by the Apple decoder. Adobe output sharpening is separate from the Detail Sharpening control.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-802) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_802.md).

## 2026-11-28 — Step 801 — Apply vignette and grain to full-size Camera Raw images

Camera Raw can apply Post Crop Vignetting and Grain to images above 36 megapixels. The workspace and Photato API use the same adjustment pipeline.

An offscreen run through the RAW development command processed the owned 8,192 × 5,120 DNG into 10,240 mapped tiles. It changed each of five inspected points, including adjacent rows across a band boundary. The inspected alpha and all original sensor file bytes were preserved.

This change compares the two Photato rendering paths. Direct Adobe comparison still needs controlled vignette and grain references.

Xcode built the app. All three focused core tests passed. The new case compares every sample of paged and dense output for all three vignette styles with grain and partial alpha in RGB16 and linear Float32. Both optimized architectures passed all 382 selected cases. Intel ran under Rosetta. Both signed Universal slices rendered offscreen.

Sharpening, noise reduction, shadows, highlights, clarity, texture and dehaze still use the 36-megapixel limit in this build. Camera compatibility and full-resolution admission depend on the Apple decoder.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-801) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_801.md).

## 2026-11-28 — Step 800 — Open and retain large Camera Raw originals

Photato now opens larger camera RAW files and keeps their sensor pixels in disk-backed tiles. Local originals above 64 MiB are snapshotted into a mapped private file. Camera Raw keeps a reduced overview for the dialog and the full sensor data for Open, Place Embedded and edits.

Photato opened both the uncompressed and packed versions of the 8,192 × 5,120 synthetic DNG. The uncompressed source retained all 83,886,726 original bytes. The signed app opened the same file in Camera Raw at full sensor dimensions. The synthetic archive test round-tripped the RAW Smart Object and matching edit samples.

Adobe Camera Raw 18.1.1 opened the owned 42-megapixel reference. Adobe documents a 65,000-pixel side limit and a 512-megapixel area limit. [Adobe Camera Raw limits](https://helpx.adobe.com/in/camera-raw/desktop/get-started/overview-and-setup/introduction-camera-raw.html).

Xcode built the app. All four new focused checks and twelve related checks passed. The tests covered mapped storage, large RAW Smart Object persistence, exact pointwise edit samples, bounded DNG XMP writes API discovery and rejection of reduced decoder output. Both optimized architectures passed all 381 selected tests. Intel ran under Rosetta. Both Universal preview slices rendered offscreen.

The 65,000-pixel and 512-megapixel admission bounds still depend on the decoder. The signed app was verified at 41,943,040 pixels. At the published boundaries, Apple reported reduced dimensions for the canonical synthetic DNGs. Photato now rejects those reduced outputs. Spatial Camera Raw adjustments still use the 36-megapixel limit. Adobe RAW pixel and file-byte parity remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-800) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_800.md).

## 2026-11-28 — Step 799 — Apply ISO-adaptive Camera Raw defaults

Camera Raw can use an XMP preset that varies supported numerical adjustments with the source photo’s ISO. Select it as the master or a camera override. The Sensor panel shows the recorded ISO when available.

Adobe Camera Raw 18.1.1 generated the reference with Exposure 0 at ISO 400 and +2 at ISO 1600. Photato opened the synthetic ISO 800 DNG with Exposure +1. Adobe’s Load Settings command used the fixed top-level values on the Adobe reference. Photato keeps that fixed behavior in its separate Load Settings command.

Adobe documents a midpoint of 5 for Luminance Noise Reduction at ISO 800 when the endpoints are 0 at ISO 400 and 10 at ISO 1600. [Adobe ISO-adaptive preset documentation](https://helpx.adobe.com/lightroom-classic/desktop/help/iso-adaptive-presets.html).

Xcode built the app. All three new tests and nine related tests passed, covering EXIF ISO, endpoint clamping, the documented midpoint, fixed XMP overrides, validation and matching Photato raster samples. Both optimized architectures passed all 374 selected tests. Intel ran under Rosetta. Both Universal preview slices rendered offscreen.

Creating adaptive presets from a Photato filmstrip, adaptive categorical adjustments, and byte-identical Adobe RAW output remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-799) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_799.md).

## 2026-11-28 — Step 798 — Set Camera Raw defaults by camera model and body

Camera Raw Settings can apply Photato Default, Camera Settings or an XMP preset to new RAWs. Rules can match a model or a specific body serial number. Open and Place use the saved choice. Existing sidecar and embedded adjustments take priority.

The signed native app added a camera model from the synthetic Bayer DNG, loaded an XMP preset and opened the RAW with Exposure +1.25. The Sensor panel showed the camera decoder’s 0.9 shadow boost. Cancelling kept the original DNG bytes and created no companion XMP.

Adobe Camera Raw’s documented Raw Defaults include master, model and body overrides, plus presets. Photato exposes the native decoder’s supported sensor defaults under Camera Settings. [Adobe Raw Defaults](https://helpx.adobe.com/camera-raw/desktop/dng-and-file-formats/acr-raw-defaults.html).

Xcode built the app. All three new focused tests and six related tests passed, covering RAW Open and Place raster equivalence, stored settings, revision conflicts and authenticated upload precedence. Both optimized architectures passed all 371 selected tests. Intel ran under Rosetta. Both Universal preview slices rendered offscreen.

Camera Settings still differs from the Adobe reference at 18,044,832 of 18,048,000 Nikon RGB16 samples. Both TIFFs use the same dimensions, RGB16 sRGB profile and 300 ppi and were exported without output sharpening.

ISO-adaptive presets, Adobe camera profiles and byte-identical Adobe RAW output remain open. The built-in batch import workspaces still use their existing import policy.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-798) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_798.md).

## 2026-11-28 — Step 797 — Save a developed image directly from Camera Raw

Command–S opens Save Image from the local Camera Raw source workspace. The same native format controls can save TIFF, JPEG, PNG or PSD with the current adjustments and output settings. The source stays open for further adjustment.

The signed native app saved a 512 × 384 RGB16 sRGB TIFF with Exposure set to +0.75. Cancelling a second save kept the adjustment visible. Closing Camera Raw preserved the DNG and left the directory without an XMP sidecar.

Adobe’s Camera Raw Save Options also exposed JPEG XL, AVIF and DNG. Photato keeps sensor-preserving DNG Copy in the existing settings menu.

Xcode built the app and the focused test verified all four file formats through the native encoder and authenticated API. Both optimized architectures passed all 368 selected tests. Intel ran under Rosetta. Both Universal preview slices rendered offscreen.

Rendered JPEG XL and AVIF destinations, output sharpening, installed ICC choices and Adobe RAW pixel and file-byte parity remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-797) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_797.md).

## 2026-11-28 — Step 796 — Speed up exact Camera Raw profile conversion

Photato packs the same opaque RGB input for ColorSync without copying the source raster tile by tile. Hidden RGB and source alpha survive conversion. Opaque output avoids a second pass to restore alpha.

The full Nikon RGB8 Display P3 conversion took 5.71 seconds, down from 11.91 seconds in three alternating arm64 Debug trials. The stored samples and RGBA8 bytes matched the prior Photato path.

Twelve lossless Adobe Camera Raw TIFFs captured the nine synthetic sharpening variants, their baseline, and a separate Nikon pair. An independent TIFF reader found 16,562,956 changed RGB samples in Adobe’s Nikon Screen Standard export. The unsharpened Photato and Adobe Nikon exports differed at 18,044,936 of 18,048,000 RGB samples with the same visible sRGB16, 300 ppi and sizing choices.

Xcode built the app and two focused imaging tests passed, covering historical samples, signed float values, and hidden color. Four workflow and five opening regressions also passed. Both optimized architectures passed all 367 selected tests. Intel ran under Rosetta. Both Universal preview slices rendered offscreen.

The timing covers profile conversion in Debug. The Adobe comparison leaves sensor development, sharpening and file-byte equivalence open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-796) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_796.md).

## 2026-11-28 — Step 795 — Set Camera Raw output profile, bit depth, resolution and size

The native Camera Raw panel applies five RGB color profiles, 8- or 16-bit output, independent PPI, and six aspect-ratio-preserving resize modes. The defaults preserve the source interpretation. The selected settings are saved for later opens.

Adobe Camera Raw 18.1.1 exposed those resize modes and separate resolution, color space and depth controls. The signed Photato app took the same 3,008 × 2,000 Nikon source to 1,504 × 1,000, RGB8 Display P3 and 300 ppi. Image Size confirmed 300 ppi in the opened copy. The original NEF and directory contents stayed intact.

Xcode built the app and four new focused Debug tests passed, along with the five earlier opening tests. Both optimized architectures passed all 365 selected tests. Intel ran under Rosetta. Both Universal preview slices rendered offscreen.

The recorded checks cover the resulting geometry, profile, depth and PPI. Output sharpening, installed and non-RGB ICC profiles, and byte-identical Adobe output remain open.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-795) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_795.md).

[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Previous page](part-11.md) · [Next page](part-09.md)
