# Build 855 · Camera Raw component duplication

Choose Duplicate Component in Component Actions to copy a Brush, gradient, or range inside its current mask group. The copy has a fresh identifier, and Undo restores the original group. Photato's API exposes the same action.

Shared the component duplicate between the Camera Raw sheet and raw.develop. Used the displayed image dimensions and preview transform to translate the duplicate in source coordinates. Preserved brush stroke IDs and tip settings while moving their dabs. Kept the existing RAW archive versions. A live edit exported the selected live copy through XMP, and Undo removed that copy.

In Adobe Camera Raw 18.1.1, gradient and Brush duplicates moved 56 preview points right and down at both tested zoom levels. The luminance copy retained the same range. Photato's exported live gradient measured 56 points on both axes. The selected checks cover the observed off-photo placement, rotated preview geometry, editable XMP and the authenticated edit.

Both optimized builds passed 621 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,879,450 bytes with SHA-256 `e3cc738110b4021ab142920aea0d160916ed2408a97ca8535c761b1dfb11566b`.

**Development progress.** 23d 13h 54m 50s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Adobe pixel equality, Color Range and detector copy comparisons, luminance sample markers and projective placement remain open.

[Reference measurements](CAMERA_RAW_MASK_COMPONENT_COPY_REFERENCE_855.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
