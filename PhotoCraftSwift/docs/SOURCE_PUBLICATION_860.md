# Build 860 · Automatic Camera Raw masks on RGB layers

Camera Raw Filter can detect Subject, Sky, Background, Objects, Landscape and People on rendered RGB layers. The authenticated API returns the editable mask recipe for the target layer. In the installed Adobe Camera Raw Filter, G starts a Linear Gradient and J starts a Radial Gradient. Photato now uses those keys in its rendered filter.

Compared the installed Adobe Camera Raw Filter with Photato using the same RGB landscape JPEG. Both presented separate Architecture and Mountains masks. The native detector uses a bounded image from the layer or Smart Filter input without changing coordinate origin. The API checks the document revision and share again before returning the result.

Photato missed Snow in the landscape reference where Adobe offered it. Byte-identical detector coverage and direct Adobe Mask/Image interchange remain open. Local Exposure can differ by one 16-bit code between native slices.

Both optimized builds passed 633 selected methods. The Intel slice ran under Rosetta. The live test activated the two gradient shortcuts and created separate Architecture and Mountains masks on a rendered JPEG. The signed Universal macOS 14+ archive contains 104,066,258 bytes with SHA-256 `28d48b462ddc93765f95f4b1142b626001bb2d1fe379defa8ed03d6346443e05`.

**Development progress.** 23d 16h 25m 38s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_RENDERED_DETECTORS_REFERENCE_860.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).

The history inventory was refreshed. Its strict check still reports the same 704 missing older references as build 859. No new references are missing.
