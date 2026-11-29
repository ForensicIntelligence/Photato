# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **873** · The 10 most recent entries, newest first.

## 2026-11-29 — Step 873 — Speed up spatial Camera Raw previews

Dehaze uses a sliding minimum to compute scene transmission. The Swift renderer retains the original edge clipping and the first value in a tie. Camera Raw and the Photato API share the same renderer.

Photoshop 27.2.0 and Camera Raw 18.1.1 produced different RGB output at all ten nonzero settings on three owned sRGB charts. The saved PNG references and native channel comparisons document the gap. Physical frame pacing remains open.

Both optimized builds passed 659 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,311,738 bytes with SHA-256 `09d63a1432edd9121934e66d6238ed374aefa27a04c5b244c940bc45cdc4c100`.

**Development progress.** 23d 19h 32m 27s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-873) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_873.md).

## 2026-11-29 — Step 872 — Reuse self-guided Camera Raw statistics

The self-guided Camera Raw filter reuses one local mean and second moment for tonal and detail work. The RGB8, RGB16 and linear RGB32 checks matched the prior renderer. [Self-guided measurements](PhotoCraftSwift/docs/CAMERA_RAW_SPATIAL_OVERVIEW_REFERENCE_872.json).

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-872).

## 2026-11-29 — Step 871 — Speed up dense Camera Raw Smart Filter previews

Camera Raw evaluates eligible pointwise RGB8 and RGB16 Smart Filter overview stages in one pass. The overview retains each stage's stored precision, filter order, blend mode and group mask. Full-resolution Apply continues to use the full-resolution renderer.

The fused path covers independent light adjustments and uses the established preview path for HDR and spatial filters. Dense spatial timing, physical frame pacing, VoiceOver and Adobe output equality remain open.

Both optimized builds passed 658 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,311,816 bytes with SHA-256 `f42563f85c6acc4725e13b2fd54d8ad6874cf6aa16fd038fda300118cb9a6946`.

**Development progress.** 23d 19h 13m 26s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-871) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_871.md).

## 2026-11-29 — Step 870 — Parallelize dense area reduction

Dense area reduction uses four row bands, with source samples accumulated in the original order for each output pixel. The synthetic raster took 2.27 seconds in Debug, down from 8.36 seconds. All 3,727,360 output channel words matched. [Area-reduction measurements](PhotoCraftSwift/docs/RASTER_OVERVIEW_REFERENCE_870.json).

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-870).

## 2026-11-29 — Step 869 — Preview large Camera Raw Smart Filter stacks

Camera Raw uses a 1,280-pixel overview for eligible large raster Smart Object stacks. The preview reuses the placed image and preceding filters, then applies the edited filter, the following filters, and the group mask. Apply evaluates the full-resolution stack. Automatic masking uses the original placed input, and the desktop and authenticated API copy actions both report the placed dimensions.

The overview approximates spatial effects and is limited to eligible affine raster Smart Object stacks. Full dense spatial-filter timing, physical frame pacing, VoiceOver and Adobe output equality remain open.

Both optimized builds passed 653 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,283,075 bytes with SHA-256 `4f6886da395c570a7c51628d2a5d4bf5305791bdfe582e47533dd9bb29ebad11`.

**Development progress.** 23d 18h 52m 21s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-869) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_869.md).

## 2026-11-29 — Step 868 — Prototype the Camera Raw Smart Filter overview

The desktop Camera Raw window gained a bounded preview for large affine raster Smart Objects. The macOS QA app edited the middle of three filters on a 536,870,912-pixel fixture, applied Exposure 0.85, reopened it, and undid it to 0.15. The Debug timing probe showed a sparse-image slowdown, so build 868 was held.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-868).

## 2026-11-29 — Step 867 — Match the observed Camera Raw Filter size limit

Camera Raw Filter accepts eligible RGB layers up to 65,000 pixels per axis and 536,870,912 pixels total. Large pixel layers show a reduced overview, with full-resolution Apply. Smart Filters retain their editable recipe and original content. The authenticated Photato API uses the same limits and renderer.

Dense spatial-filter performance, natural-image workloads and large Smart Filter preview speed still need measurement. The sample equivalence tests compare Photato builds. Exact output against Adobe remains open.

Both optimized builds passed 651 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,243,028 bytes with SHA-256 `e9f89e2953cbdfe826e41ba9477775f26bc0c84c97c9948b3478872c3388380d`.

**Development progress.** 23d 18h 18m 38s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-867) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_867.md).

## 2026-11-29 — Step 866 — Develop a paged path for large Camera Raw Filter layers

The internal build lifted the shared 8,388,608-pixel restriction for RGB layers. Native and authenticated Apply, editable Smart Filters, undo and bounded overview display worked on sparse 512-million-pixel layers. Both optimized test runs passed 650 methods. A fully populated synthetic 512-million-pixel layer passed a global Exposure and Temperature probe on Apple Silicon. Adobe's live plug-in opened a larger document, so the larger-layer work was held for the measured limit in build 867.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-866).

## 2026-11-29 — Step 865 — Improve positive Camera Raw Exposure on RGB color

Local positive Exposure in rendered RGB layers now uses a calibrated color response and a gradual transition for saturated warm highlights. The native workspace and authenticated Photato editing commands share the renderer.

The Adobe references still differ in some color and neutral samples. Other profiles, high dynamic range and physical interactive frame-rate qualification remain open.

Both optimized builds passed 642 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,210,188 bytes with SHA-256 `8061dab12c623dac2d4f93944fb47adca42e090ab2bfaf20abe7781cec9ad680`.

**Development progress.** 23d 17h 40m 12s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-865) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_865.md).

## 2026-11-29 — Step 864 — Export editable Adobe Camera Raw detector presets

Adobe Camera Raw Mask Preset exports supported detector masks from RGB layers. The authenticated conversion command can produce the same XMP, including group and component identifiers, mask edits and rectangle cues.

People, brush Objects, combined Landscape components and unsupported color samples require Photato settings. The preset carries recipes and the recipient recalculates coverage. Adobe model and pixel output parity remain open.

Both optimized builds passed 641 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,206,946 bytes with SHA-256 `a29045788349dd92b3e357c3671483b3d42024602f008a90c595036b9a738e58`.

**Development progress.** 23d 17h 24m 51s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-864) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_864.md).
