# Build 847 · Camera Raw mask synchronization

Choose Masking in Camera Raw’s Synchronize Settings or Copy Selected Settings. Automatic Subject and Background selections recalculate on each recipient. Choose Merge to keep its other masks or Replace to use the donor’s masks. Undo restores the prior batch settings. The authenticated Photato API uses the same engine.

Observed Adobe’s default Masking checkbox off, and recorded Merge and Replace using separate owned DNGs. Merge kept the Background group and added the Subject group. Replace kept only the transferred Subject. Implemented shared on-device coverage, normalized manual component geometry, stable group identities, clipboard and API settings, and single-transaction filmstrip Undo and Redo. The two focused tests and four existing filmstrip, clipboard and Crop checks passed. The live app transferred −1 EV to both recipients, undid and redid the edit, and offered Merge, Replace and Cancel when syncing to recipients with masks. Original DNG bytes matched pre-test after Cancel. The authenticated API discarded all work when the second recipient failed analysis.

On two identical mirrored recipients, Adobe recalculated the mask while retaining the donor component ID and local −1 EV setting. Photato also recalculated coverage. The normalized center shifted from 0.49062 to 0.50955 and both Photato recipients produced identical RGB. With the unmasked TIFF as a reference and a 256-code change threshold, Adobe and Photato edit footprints overlapped at IoU 0.97043. The whole TIFF RGB samples differ by 4,118.58 codes and the local edit delta by 1,261.73 codes on average.

Both optimized builds passed 584 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 81,877,074 bytes with SHA-256 `e79ce96023848465f0ea179d6fb86a41af8c0574e72a18061afed83ac22508d7`.

**Development progress.** 23d 10h 7m 33s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Adobe output identity, automatic-mask data interchange, and the detection model on physical Intel remain open.

[Reference measurements](CAMERA_RAW_MASK_SYNC_REFERENCE_847.json) · [Adobe Camera Raw navigation](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/navigate-open-save-images-camera.html).

The strict development history audit reports the same 704 unavailable historical local references as build 846. Build 847 adds none.
