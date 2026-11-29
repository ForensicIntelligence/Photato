# Build 849 · Camera Raw mask synchronization

Choose Sky in Camera Raw Masking to adjust the sky independently. Refine the mask with Add, Subtract or Intersect. Photato runs its bundled Core ML model locally. The authenticated API uses the same detector. When synchronizing masks, Photato recalculates the sky on each recipient.

Tested the original color-based detector, Apple’s image classifier and a pinned MIT-licensed Core ML model. The model improved coverage against both positive annotated outdoor fixtures. Bundled its original model package, license, pinned provenance and compiled runtime asset. Added separate sky detection to the RAW mask graph, portable Photato XMP and archive version 106. The running editor accepted and undid a local sky exposure edit, and left the indoor session untouched. Seven focused tests passed. Corrected the Intel half-float compilation error by reusing Photato’s portable decoder and reran the two release lanes.

On two real photos, Adobe and Photato edit footprints overlapped at IoU 0.93870 for the sunset and 0.47895 for the annotated street scene. Adobe changed 6,828 pixels of the indoor coffee control. Photato reported no sky and made no edit. These comparisons use −1 EV and a 256-code threshold on 16-bit sRGB exports. The complete RGB samples differ. The model still misses much of a procedural warm sky and misidentifies a procedural indoor scene.

Both optimized builds passed 600 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 84,123,778 bytes with SHA-256 `91f9e88e4141f85d4759d10d24254104c9db7653da45782a3044befb2d34e922`.

**Development progress.** 23d 10h 58m 43s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Adobe output identity, wider sky-selection coverage, automatic-mask interchange and detection on physical Intel remain open.

[Reference measurements](CAMERA_RAW_SKY_MASK_REFERENCE_849.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).

The strict development history audit reports the same 704 unavailable historical local references as build 848. Build 849 adds none.
