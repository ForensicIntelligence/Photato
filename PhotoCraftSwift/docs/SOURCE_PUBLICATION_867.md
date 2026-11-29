# Build 867 · Larger Camera Raw Filter layers

Camera Raw Filter accepts eligible RGB layers up to 65,000 pixels per axis and 536,870,912 pixels total. Large pixel layers show a reduced overview, with full-resolution Apply. Smart Filters retain their editable recipe and original content. The authenticated Photato API uses the same limits and renderer.

The installed Adobe Camera Raw Filter opened the 32,768 × 16,384 reference and rejected a fixture with one extra row. It opened a 65,000-pixel-wide reference and disabled the menu item at 65,001 pixels wide. A small feathered selection on a 65,000 × 130 RGB16 layer reduced Debug pointwise Apply from 11.78 seconds to 1.66 milliseconds. The full surface matched build 866 across 33,800,000 channel words. The Clarity comparison retained full input and also matched every word. Both optimized architectures applied Exposure and Temperature to a fully populated synthetic raster at the full limit. Each matched 6,417 RGBA samples against the corresponding native tile. Native and authenticated large-layer and Smart Filter tests cover undo, editable recipes and exact admission boundaries.

Dense spatial-filter performance, natural-image workloads and large Smart Filter preview speed still need measurement. The sample equivalence tests compare Photato builds. Exact output against Adobe remains open.

Both optimized builds passed 651 selected methods. The Intel slice ran under Rosetta. The signed Universal macOS 14+ archive contains 104,243,028 bytes with SHA-256 `e9f89e2953cbdfe826e41ba9477775f26bc0c84c97c9948b3478872c3388380d`.

**Development progress.** 23d 18h 18m 38s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_RENDERED_LAYER_CAPACITY_REFERENCE_867.json) · [Adobe Camera Raw size requirements](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/introduction-camera-raw.html).
