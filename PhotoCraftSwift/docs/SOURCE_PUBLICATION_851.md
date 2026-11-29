# Build 851 · Camera Raw People masking

Choose People in Camera Raw Masking, select a person or All People, then select the detected features. Combine regions into one mask or create separate masks. The Photato API lists people and creates the same editable components. Synchronizing a solo portrait mask onto a group photo detects the recipient again.

Reused the bundled Core ML scene model for individual person masks and the local parts model for skin, hair and clothes. Linked Vision’s brow, eye and mouth landmarks to the selected person. The live editor created independently editable Lips and Teeth, applied local exposure and undid the adjustment and the group. API tests exercised the same edit and native archive and DNG replay. Adobe’s single-person Teeth recipe switched to multiple faces on the crew photo, so Photato redetects all suitable people when transferring a sole-person mask.

Adobe’s synchronized Teeth adjustment affected two crew faces at the measured threshold. The same Photato workflow also affected three additional faces. At a 256-code threshold in 16-bit RGB exports, the edit-footprint IoU was 0.35779 for the portrait and 0.20204 for the crew. Adobe and Photato differ in their RGB output. Native DNG reopening reproduced the original Photato edit exactly.

Both optimized builds passed 611 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,764,656 bytes with SHA-256 `54fda9913a561610a9a172f167e199344b5a448c774e0132b81921d81767ac60`.

**Development progress.** 23d 12h 23m 15s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Adobe output identity, wider portrait coverage, group-origin person transfer, automatic-mask interchange and physical Intel qualification remain open.

[Reference measurements](CAMERA_RAW_PEOPLE_REFERENCE_851.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).

The development-history index retains the same 704 historical references to files outside the public checkout. The strict completeness check still reports those paths. This checkpoint adds no missing references.
