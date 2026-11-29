# Build 854 · Editable Camera Raw mask groups

Open Mask Actions to invert, duplicate, or duplicate and invert the selected group. Option-X inverts the whole group while X inverts its selected component. The Photato API applies the same group actions with revision checks and Undo.

Shared the group operation between the Camera Raw sheet and raw.develop. Group inversion complements the ordered coverage, keeping geometry and local settings. Preserved Adobe's group-scoped component IDs and tested editable groups against normal Adobe XMP exports. XMP writing uses MaskValue 0 for subtract and retains existing support for the old Photato value when reading. Native archive 110 covers reused component IDs. Authenticated duplication, replay, and Undo passed.

Adobe's saved XMP confirmed that inversion keeps the two gradient components and their coordinates. Photato now reads Adobe's MaskValue 0 on subtract components and accepts shared component IDs across groups. A duplicated group keeps its own group ID. In the live Photato test, Duplicate and Invert selected an independent copy, and Undo restored the source group. A native DNG reopened with the same Photato RGB.

Both optimized builds passed 619 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,858,729 bytes with SHA-256 `060468b589da03075662b67f409d3f84ccf751405db159a831292528bf76e6cc`.

**Development progress.** 23d 13h 37m 47s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Adobe output pixel equality, component-level duplication and wider automatic mask interchange remain open.

[Reference measurements](CAMERA_RAW_MASK_GROUP_REFERENCE_854.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
