# Build 879 · Sparse Camera Raw masking

A narrow Camera Raw gradient can edit part of a large image while the rest stays in its original compact storage. Completely off-frame single linear gradients skip their correction. The same change covers desktop Camera Raw, editable Smart Filters, and the authenticated Photato API.

On a 36.14-megapixel RGB16 test, all 289,120,000 output bytes matched build 878. The layer retained 19 explicit tiles instead of 9,144. Mapped backing for the result fell from 599,261,184 bytes to 1,245,184. The comparison covers the Photato storage change. Photoshop local adjustment output differences remain open.

Xcode built the app and all 52 selected Debug methods passed. Both optimized builds passed 664 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,324,567 bytes with SHA-256 `2198e50a74c2fec760b242c73234823ab27e88d05289c0e869a84026713337a4`.

**Development progress.** 23d 20h 54m 06s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_PAGED_MASK_STORAGE_879.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
