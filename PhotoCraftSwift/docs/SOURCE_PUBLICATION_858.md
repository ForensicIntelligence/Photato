# Build 858 · Camera Raw automatic overlay

Camera Raw shows a new mask’s coverage and hides it when local adjustments begin. Resetting the adjustments restores the neutral preview. Y can bring coverage back during an edit.

Tracked the selected mask and whether its local adjustments are neutral. The automatic preference is persisted through the existing Camera Raw settings and API. Manual Y overrides are retained until the neutral state or active mask changes. The overlay preference has no effect on rendered pixels or the editable mask recipe.

Compared the neutral, adjusted and manual-preview states against Adobe Camera Raw 18.1.1. Verified the same transitions and the option to disable automatic visibility in the live native app.

Both optimized builds passed 627 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,953,737 bytes with SHA-256 `a654033d60589fca8a9c37806764bc8deec40a0cfd8b0f0846ba4b0d882004f0`.

**Development progress.** 23d 15h 4m 07s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Amount gating, detector-specific preview behavior, rendered-layer masking and broader Adobe pixel equality remain open.

[Reference measurements](CAMERA_RAW_AUTOMATIC_OVERLAY_REFERENCE_858.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
