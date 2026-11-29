# Build 852 · Camera Raw People synchronization

Copy a People mask across Camera Raw photos to detect the face on each recipient. A recipient with no detected person keeps the editable correction and leaves the image unchanged. Press N to make a new mask with the current tool. In People, N reopens the selected person’s options with Entire Person checked.

Checked the installed Camera Raw with normal DNG and 16-bit TIFF exports. Matching the donor’s position or the first silhouette selected a different region in the initial prototype. The rendered references identified the leftmost visible face in both recipient photos. RawPeopleAnalysis now uses associated faces for facial features and records the recipient index separately from the saved request. RawSourceIO recalculates coverage per photo. With no available coverage, the component stays editable and inversion still renders zero. Native archive 109 and its versioned XMP field preserve these states. The build 851 sidecar reader left a new unavailable component inactive. Authenticated synchronization and Undo passed in Debug. Live Photato created an independent Linear Gradient with N, then reopened the selected person with Entire Person checked after a Lips selection. The shortcut unit test checks all 16 modifier combinations.

Photato and Adobe adjusted the same visible face in two measured group transfers. The affected-pixel overlap was 0.32915 on the mirrored group and 0.53198 on the crop, measured by intersection over union at a 256-code threshold in 16-bit RGB exports. The native no-person transfer preserved exact RGB. All three edited DNGs reopened with the same Photato RGB as before saving. Adobe and Photato rendered different RGB.

Both optimized builds passed 614 selected methods. The Intel build ran under Rosetta. The existing Projective Layer cases ran in separate test processes after the earlier grouped-release test crash. The signed Universal macOS 14+ ZIP contains 103,778,521 bytes with SHA-256 `b8f915fa03d3c72e55c8c336ac50205d7dfd360cdd9255d1ef463136262bb110`.

**Development progress.** 23d 12h 52m 54s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

Pixel equality, wider portrait coverage, broader transfer matching, editable Adobe automatic-mask interchange and physical Intel qualification remain open.

[Reference measurements](CAMERA_RAW_PEOPLE_SYNC_REFERENCE_852.json) · [Adobe Camera Raw Masking](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html).
