# Source checkpoint 834

Source build 834 includes checkpoints 830–834 over the published build 829.

Press M to open Masking on an original-backed RAW image. Draw and move a Linear Gradient, drag its handles, and adjust exposure or color inside its editable coverage. The name commits with Return or Tab. A DNG or XMP can carry the mask.

Photato imported Adobe’s −1.25 EV mask. Adobe Camera Raw 18.1.1 reopened the Photato-written −1 EV DNG and displayed the gradient. The final native save retained 253,440 original sensor bytes and reopened with the name and endpoints intact. The Adobe fixture’s complete bytes stayed the same.

97 focused Debug tests passed at this step.

`raw.develop`, `raw.inspect` and `cameraRaw.settings.convert` share the typed mask recipe. The round trip currently covers supported single-component Linear Gradients. Compound, brush, radial and adaptive masks, Adobe-side editing and exported byte comparisons remain open.

See [Adobe Camera Raw masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html) and [Adobe shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html).

The first XMP import failed because namespace-qualified lookup missed the Camera Raw element. The fixed reader matches each element’s namespace. The original focused app run reached its timeout after suspension. A fresh run completed the unfinished suites. A native save then exposed the name lost on Tab. The corrected field passed the live rename and DNG reopen. The first rebuild used the default icon-script sandbox and failed to rename its temporary icon. The established local Debug build flags restored that step. An Apple Silicon optimized spot check on a 6,000 × 6,001 paged image matched all 36 selected Float32 RGBA words against the same native adjustment on dense samples. Coverage included the fully masked, tapered and untouched regions in the first, second and last bands.

The Photato API carries this RAW recipe. The [Adobe Photoshop v2 endpoint reference](https://developer.adobe.com/firefly-services/docs/photoshop/api/photoshop-v2/) does not expose this Camera Raw mask operation.

Both optimized architectures passed all 489 selected tests, including the three new mask tests. Intel ran under Rosetta. Both Universal slices rendered offscreen and the extracted signature verified. The macOS 14+ ZIP contains 80,971,430 bytes with SHA-256 `ba4d80e4f8e6dc3b968b8d68b94b823180f91bb955cca7fb95ab95ac76ed4a9f`.

[Machine-readable evidence](SOURCE_PUBLICATION_834.json) · [Development record](DEVLOG.md#dev-step-834).
