# Build 856 · Camera Raw mask deletion

Press Delete in Camera Raw Masking to remove the selected component or group. The group keeps its adjustments after its last component is removed. Photato's API can perform either edit, and both edits support Undo.

Shared the removal operation between the native workspace and raw.develop. Kept focused text editing independent of the masking shortcut. Added native archive version 111 for empty groups. Photato’s XMP supplement retains the group. Adobe’s clear-masks flag removes the current mask list when the packet has no correction sequence.

In Camera Raw 18.1.1, deleting the selected duplicate returned focus to its group. Deleting the final component left an empty group and exported a clear-masks flag. The native walkthrough verified both contextual Delete actions, both Undo steps, and ordinary Delete in the name field.

Both optimized builds passed 623 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,895,241 bytes with SHA-256 `e2a4cb2f1e0a8af8ba027b089ec796960c08259f9c0980429070681fe9ef1f69`.

**Development progress.** 23d 14h 25m 34s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Mixed Add and Subtract deletion, bulk empty-mask cleanup, and broader Adobe pixel equality remain open.

[Reference measurements](CAMERA_RAW_MASK_DELETION_REFERENCE_856.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
