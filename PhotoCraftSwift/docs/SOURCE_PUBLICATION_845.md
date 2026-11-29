# Build 845 · Camera Raw Auto Mask and keyboard shortcuts

In Camera Raw, L and R start Linear and Radial Gradient masks. In Masking, Shift-L adds a Linear Gradient to the selected mask and Shift-U creates a Luminance Range. W toggles Auto Mask while the Brush is armed. Command-brackets and Shift-Command-arrow keys rotate the image. The RAW shortcuts follow the key window and allow typing in text fields.

Brush Auto Mask now uses a source color response fitted to four Adobe-authored isolated dabs. The shared native renderer and Photato API use the revised coverage with the same editable version 103 recipe. Camera Raw also reuses validated projective coordinates for its mask preview. Per-point validation still checks the projective horizon and coordinate range.

## Validation

- Adobe Camera Raw 18.1.1 exported four Auto Mask and four ordinary single-dab controls and one ordinary path. The held-out multi-dab Auto Mask path has a mean coverage error of 0.00695 in the candidate, down from 0.01277 across 48,532 pixels. The error in local 16-bit pixel changes fell from 258.24 to 223.68 codes relative to each renderer's own unmasked result. Whole-image differences moved from 1,319.55 to 1,328.42 codes. Broader RAW rendering still differs from Adobe.
- Debug passed 48 imaging checks and the authenticated RAW orientation and key-mapping workflow. The live app switched Linear and Radial modes, created a Luminance Range, added a Linear Gradient, and switched on Auto Mask. Its XMP retained four sampled dabs and orientation 6 after Command-]. Cancel preserved the complete owned DNG.
- For a 96 × 54 draft representing an 8,192 × 4,608 sensor, the Debug geometry and coverage benchmark produced matching pixel checksums across the two revisions. Median preparation for one, eight and 24 strokes dropped from 32.26, 55.75 and 105.63 ms to 4.79, 27.88 and 77.70 ms. Release performance for these changes and physical frame cadence remain to be measured.
- Both optimized builds passed 579 selected tests, including the two new checks and the expanded projective suites. The Intel build ran under Rosetta. Both slices passed their offscreen checks in the extracted signed Universal macOS 14+ package. The ZIP contains 81,711,189 bytes with SHA-256 `e6b3e09a1ee9f29a75f131470480e518df34f4b7171ec647431cf0b5c45fcf56`.
- The grouped Projective Layer test process crashed on both architectures in builds 844 and 845. All eight methods passed individually on both 845 test executables. The grouped-process crash remains open.

**Development progress.** 23d 9h 16m 01s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_AUTO_MASK_REFERENCE_845.json) · [Adobe Camera Raw shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html)

The development history index was regenerated. Its strict audit still reports the same 704 historical references to unavailable local evidence from build 844. This checkpoint adds no missing references.
