# Build 878 · Camera Raw local spatial controls

Texture, Clarity, and Dehaze now work inside an editable Camera Raw mask on an original-backed RAW photo or a rendered RGB layer. Photato's API uses the same rendering and Undo behavior. Supported Adobe XMP can carry the new settings. Native archives with those editable fields require version 114.

A preset authored in Photoshop 2026 27.2.0 / Camera Raw 18.1.1 set Texture +24, Clarity −31 and Dehaze +47 on an owned gradient chart. Photato preserved all 82,944 RGB channel values outside the mask. The comparison found mean RGB8 differences of 9.01 levels in the fully covered band and 3.44 levels through the feather, with peaks of 26 and 95. Independent single-effect references and equivalent affected pixels remain open. Adobe Photoshop API v2 has no counterpart for this local mask payload.

Xcode built the app and all 51 selected Debug methods passed. Both optimized builds passed 663 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,318,192 bytes with SHA-256 `61ef1b4d112a7882ce9abb0f9c813862636b984fdb7de8dcc6774311372c4cf0`.

**Development progress.** 23d 20h 34m 32s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_LOCAL_SPATIAL_EFFECTS_878.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
