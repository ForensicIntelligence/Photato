# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **859** · The 10 most recent entries, newest first.

## 2026-11-29 — Step 859 — Edit Camera Raw masks on RGB layers

Camera Raw Filter supports Brush, linear and radial gradient, Color Range and Luminance Range masks on rendered RGB layers. Masks use the layer’s coordinates and remain editable in Smart Filters and XMP settings. The authenticated filter command applies the same recipe.

An Adobe gradient test image showed a lower pixel error with the new local Exposure renderer. Its largest error at the 8-bit layer depth fell from 23 to 4 code values. The exported PNG preserved every unmasked RGB sample from the input. The RGB/16 reference confirmed lower exposure error at signed one-stop settings and a held-out quarter stop.

Adobe pixel equality remains open. Automatic detector creation, pasting masks in the filter and Amount field gating remain incomplete. Profile-aware HDR rendering, saturated-color response, mixed adjustment order and exposure outside the calibration range need separate matching.

Both optimized builds passed 630 selected methods. The Intel slice ran under Rosetta. The live native test imported the Adobe XMP, applied the edit, exported a PNG and undid it without changing the original. The signed Universal macOS 14+ archive contains 104,023,819 bytes with SHA-256 `602dfb42cd72f19f16db3969922c8473cdb6aa0e5a69c268e81bfa985d758b6f`.

**Development progress.** 23d 16h 6m 29s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-859) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_859.md).

## 2026-11-29 — Step 858 — Automatically show Camera Raw mask coverage before adjustments

Camera Raw shows a new mask’s coverage and hides it when local adjustments begin. Resetting the adjustments restores the neutral preview. Y can bring coverage back during an edit.

Compared the neutral, adjusted and manual-preview states against Adobe Camera Raw 18.1.1. Verified the same transitions and the option to disable automatic visibility in the live native app.

Both optimized builds passed 627 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,953,737 bytes with SHA-256 `a654033d60589fca8a9c37806764bc8deec40a0cfd8b0f0846ba4b0d882004f0`.

**Development progress.** 23d 15h 4m 07s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-858) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_858.md).

## 2026-11-29 — Step 857 — Select Camera Raw mask components on the photo

Click a pin in Camera Raw to switch to its editable mask component. The Show Unselected Mask Pins preference includes pins from other groups. V hides pins and handles while leaving the coverage overlay independent.

Compared six Adobe gradient and single-dab Brush pin locations on a disposable Bayer DNG made from a public-domain NASA portrait. Verified native pin switching, preference persistence and Undo in the live app. A controlled mixed-mask deletion also matched the surviving Adobe Subtract component and its operation.

Both optimized builds passed 626 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,947,447 bytes with SHA-256 `6d1bbe8a322f4d5b24f1aecda1429a561a975f385bd25aad661551dcb6dd3c59`.

**Development progress.** 23d 14h 46m 01s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-857) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_857.md).

## 2026-11-29 — Step 856 — Delete an editable Camera Raw mask component or group

Press Delete in Camera Raw Masking to remove the selected component or group. The group keeps its adjustments after its last component is removed. Photato's API can perform either edit, and both edits support Undo.

In Camera Raw 18.1.1, deleting the selected duplicate returned focus to its group. Deleting the final component left an empty group and exported a clear-masks flag. The native walkthrough verified both contextual Delete actions, both Undo steps, and ordinary Delete in the name field.

Both optimized builds passed 623 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,895,241 bytes with SHA-256 `e2a4cb2f1e0a8af8ba027b089ec796960c08259f9c0980429070681fe9ef1f69`.

**Development progress.** 23d 14h 25m 34s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-856) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_856.md).

## 2026-11-29 — Step 855 — Copy an editable component within its Camera Raw mask

Choose Duplicate Component in Component Actions to copy a Brush, gradient, or range inside its current mask group. The copy has a fresh identifier, and Undo restores the original group. Photato's API exposes the same action.

In Adobe Camera Raw 18.1.1, gradient and Brush duplicates moved 56 preview points right and down at both tested zoom levels. The luminance copy retained the same range. Photato's exported live gradient measured 56 points on both axes. The selected checks cover the observed off-photo placement, rotated preview geometry, editable XMP and the authenticated edit.

Both optimized builds passed 621 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,879,450 bytes with SHA-256 `e3cc738110b4021ab142920aea0d160916ed2408a97ca8535c761b1dfb11566b`.

**Development progress.** 23d 13h 54m 50s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-855) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_855.md).

## 2026-11-29 — Step 854 — Invert and duplicate editable Camera Raw mask groups

Open Mask Actions to invert, duplicate, or duplicate and invert the selected group. Option-X inverts the whole group while X inverts its selected component. The Photato API applies the same group actions with revision checks and Undo.

Adobe's saved XMP confirmed that inversion keeps the two gradient components and their coordinates. Photato now reads Adobe's MaskValue 0 on subtract components and accepts shared component IDs across groups. A duplicated group keeps its own group ID. In the live Photato test, Duplicate and Invert selected an independent copy, and Undo restored the source group. A native DNG reopened with the same Photato RGB.

Both optimized builds passed 619 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,858,729 bytes with SHA-256 `060468b589da03075662b67f409d3f84ccf751405db159a831292528bf76e6cc`.

**Development progress.** 23d 13h 37m 47s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-854) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_854.md).

## 2026-11-29 — Step 853 — Inspect Camera Raw mask coverage separately from guides

Press Y to show mask coverage and V to show gradient handles or brush outlines. Mask Overlay Options includes six views, a tint and opacity, and an unaffected-area view. Photato’s Camera Raw preferences API reads and updates the persistent preview settings.

The installed Adobe Camera Raw 18.1.1 confirmed separate coverage and guide shortcuts. This release keeps L and R for gradients and G for Grid as specified by Adobe’s current shortcut guide. The older installed version used G and J for gradients. Live Photato showed a continuous feather in White on Black after replacing its stepped gradient display with actual coverage samples.

Both optimized builds passed 616 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,835,061 bytes with SHA-256 `7b468a3c1ae8471cd01204925df901a084ea3c607677f2f6291e44292858de8e`.

**Development progress.** 23d 13h 15m 13s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-853) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_853.md).

## 2026-11-29 — Step 852 — Synchronize People masks and repeat mask tools in Camera Raw

Copy a People mask across Camera Raw photos to detect the face on each recipient. A recipient with no detected person keeps the editable correction and leaves the image unchanged. Press N to make a new mask with the current tool. In People, N reopens the selected person’s options with Entire Person checked.

Photato and Adobe adjusted the same visible face in two measured group transfers. The affected-pixel overlap was 0.32915 on the mirrored group and 0.53198 on the crop, measured by intersection over union at a 256-code threshold in 16-bit RGB exports. The native no-person transfer preserved exact RGB. All three edited DNGs reopened with the same Photato RGB as before saving. Adobe and Photato rendered different RGB.

Both optimized builds passed 614 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,778,521 bytes with SHA-256 `b8f915fa03d3c72e55c8c336ac50205d7dfd360cdd9255d1ef463136262bb110`.

**Development progress.** 23d 12h 52m 54s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-852) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_852.md).

## 2026-11-29 — Step 851 — Adjust people and facial features in Camera Raw

Choose People in Camera Raw Masking, select a person or All People, then select the detected features. Combine regions into one mask or create separate masks. The Photato API lists people and creates the same editable components. Synchronizing a solo portrait mask onto a group photo detects the recipient again.

Adobe’s synchronized Teeth adjustment affected two crew faces at the measured threshold. The same Photato workflow also affected three additional faces. At a 256-code threshold in 16-bit RGB exports, the edit-footprint IoU was 0.35779 for the portrait and 0.20204 for the crew. Adobe and Photato differ in their RGB output. Native DNG reopening reproduced the original Photato edit exactly.

Both optimized builds passed 611 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,764,656 bytes with SHA-256 `54fda9913a561610a9a172f167e199344b5a448c774e0132b81921d81767ac60`.

**Development progress.** 23d 12h 23m 15s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-851) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_851.md).

## 2026-11-29 — Step 850 — Select Landscape features in Camera Raw

Choose Landscape in Camera Raw Masking, select the regions found in the photo, and create separate masks or one mask with editable components. The Photato API can list the detected regions and create the same masks. Photato recalculates Landscape coverage when synchronizing to another photo.

On the same sunset photo, a −1 EV separate Sky edit overlapped Adobe’s edit footprint at IoU 0.93870. The combined Sky and Water edit reached 0.78924. The comparison used a 256-code threshold in 16-bit sRGB exports. Both complete RGB arrays differ from Adobe’s. Water coverage and broader scene testing remain open.

Both optimized builds passed 603 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,522,325 bytes with SHA-256 `998198bc9cdae39b6a4dfa3d96a0a3e415f066b24faa4932852119c1827434c6`.

**Development progress.** 23d 11h 38m 58s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-850) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_850.md).
