# Build 859 · Editable Camera Raw masks on RGB layers

Camera Raw Filter supports Brush, linear and radial gradient, Color Range and Luminance Range masks on rendered RGB layers. Masks use the layer’s coordinates and remain editable in Smart Filters and XMP settings. The authenticated filter command applies the same recipe.

An Adobe gradient test image showed a lower pixel error with the new local Exposure renderer. Its largest error at the 8-bit layer depth fell from 23 to 4 code values. The exported PNG preserved every unmasked RGB sample from the input. The RGB/16 reference confirmed lower exposure error at signed one-stop settings and a held-out quarter stop.

Build 859 measures output at the input layer’s integer depth. An earlier comparison used a promoted Float32 composite, which reported a 70-code maximum and exercised a different renderer path. The new renderer uses linear Rec. 2020, measured neutral-axis tone anchors and continuously weighted Exposure stops. The desktop preview, commit and API share the same filter transaction. The first optimized run revealed an invalid nested API schema. Separating the rendered and sensor schema properties restored the authenticated catalogue and the affected regression tests.

Adobe pixel equality remains open. Automatic detector creation, pasting masks in the filter and Amount field gating remain incomplete. Profile-aware HDR rendering, saturated-color response, mixed adjustment order and exposure outside the calibration range need separate matching.

Both optimized builds passed 630 selected methods. The Intel slice ran under Rosetta. The live native test imported the Adobe XMP, applied the edit, exported a PNG and undid it without changing the original. The signed Universal macOS 14+ archive contains 104,023,819 bytes with SHA-256 `602dfb42cd72f19f16db3969922c8473cdb6aa0e5a69c268e81bfa985d758b6f`.

**Development progress.** 23d 16h 6m 29s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_RENDERED_MASK_REFERENCE_859.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
