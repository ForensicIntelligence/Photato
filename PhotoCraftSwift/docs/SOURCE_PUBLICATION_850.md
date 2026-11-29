# Build 850 · Camera Raw Landscape masking

Choose Landscape in Camera Raw Masking, select the regions found in the photo, and create separate masks or one mask with editable components. The Photato API can list the detected regions and create the same masks. Photato recalculates Landscape coverage when synchronizing to another photo.

Verified two separate Adobe groups and one combined Adobe group on independent copies of the same photo. Adapted the published EoMT-S model to run locally with Core ML and kept the existing native Sky detector for that category. Bundled the model and its license notices. The running editor created independently editable Architecture and Mountains components, accepted a local adjustment and undid both the adjustment and the group. Focused tests covered the eight-category mapping, recipe persistence, read-only API discovery, atomic creation and Undo.

On the same sunset photo, a −1 EV separate Sky edit overlapped Adobe’s edit footprint at IoU 0.93870. The combined Sky and Water edit reached 0.78924. The comparison used a 256-code threshold in 16-bit sRGB exports. Both complete RGB arrays differ from Adobe’s. Water coverage and broader scene testing remain open.

Both optimized builds passed 603 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,522,325 bytes with SHA-256 `998198bc9cdae39b6a4dfa3d96a0a3e415f066b24faa4932852119c1827434c6`.

**Development progress.** 23d 11h 38m 58s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Adobe output identity, water and other category coverage, automatic-mask interchange and physical Intel qualification remain open.

[Reference measurements](CAMERA_RAW_LANDSCAPE_REFERENCE_850.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).

The development-history index regenerated with the same 704 historical references to files outside the public checkout. The strict completeness check still reports these references. The new build adds no missing references.
