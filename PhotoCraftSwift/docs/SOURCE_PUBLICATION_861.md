# Build 861 · Transfer editable Camera Raw masks on RGB layers

Copy Selected Edit Settings can carry Camera Raw masks from one RGB layer to another. Paste can merge or replace masks and recalculates automatic coverage on the recipient layer. A missing feature keeps its editable group and shows a warning. One Undo restores the previous settings.

The live Adobe and Photato checks used the same landscape JPEG and RGB ramp. Merge kept the existing gradient and Replace removed it. Photato also returns portable recipes and prepared settings through two authenticated API commands. Native archive version 113 retains editable Smart Filters with unavailable automatic coverage.

The fixed-order Exposure calculation produced identical output across the two architectures on 4,423,680 tested 16-bit channel values. Adobe model coverage, direct Adobe detector XMP import and byte-identical Adobe exposure remain open.

Both optimized builds passed 636 selected methods. The Intel slice ran under Rosetta. The live workspace completed Copy Selected Edit Settings, Merge, Replace, Undo and Cancel with unchanged input files. The signed Universal macOS 14+ archive contains 104,201,802 bytes with SHA-256 `5125c7a2085e2b3433a9c19dd4712987a6da7aab7b1e7852bfd15f12f3e9bda3`.

**Development progress.** 23d 16h 38m 47s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_RENDERED_MASK_TRANSFER_REFERENCE_861.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).

The history inventory was refreshed. Its strict check still reports the same 704 missing older references as build 860. No new references are missing.
