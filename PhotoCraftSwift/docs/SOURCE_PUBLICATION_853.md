# Build 853 · Camera Raw mask preview

Press Y to show mask coverage and V to show gradient handles or brush outlines. Mask Overlay Options includes six views, a tint and opacity, and an unaffected-area view. Photato’s Camera Raw preferences API reads and updates the persistent preview settings.

The first live pass found visible rings around a radial mask. The overlay now samples the same continuous coverage used for the edit and interpolates its bounded preview. It uses a smaller raster during dragging. The new regression samples the radial feather against the source coverage at each point on the test row. The six presentation modes also passed a rendered comparison on a color fixture. Reused the revisioned Camera Raw preferences model and its authenticated route for tint, opacity, mode, affected area and guide visibility.

The installed Adobe Camera Raw 18.1.1 confirmed separate coverage and guide shortcuts. This release keeps L and R for gradients and G for Grid as specified by Adobe’s current shortcut guide. The older installed version used G and J for gradients. Live Photato showed a continuous feather in White on Black after replacing its stepped gradient display with actual coverage samples.

Both optimized builds passed 616 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,835,061 bytes with SHA-256 `7b468a3c1ae8471cd01204925df901a084ea3c607677f2f6291e44292858de8e`.

**Development progress.** 23d 13h 15m 13s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Pixel comparison with Adobe’s preview modes, automatic overlay behavior, unselected pins and measured 60 fps performance remain open.

[Reference measurements](CAMERA_RAW_MASK_OVERLAY_REFERENCE_853.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
