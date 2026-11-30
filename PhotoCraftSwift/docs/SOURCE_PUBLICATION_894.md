# Opaque RGB16 PNG import

Opening an opaque RGB16 PNG now uses the measured Photoshop working sample conversion. The desktop and authenticated Photato import route share the native decoder.

The full-range test matches all 65,536 pixels in the unedited PNG, the 90° clockwise rotation and a TIFF copy. Separate checks found remaining RGB16 transparency and oblique rotation differences.

The 256 × 256 test chart uses every possible input word in each component. It has the same sRGB working colour space in both editors.
Every PNG and TIFF pixel in the three qualified cases matches all three Adobe component samples. The PNG case also verifies opacity.
File metadata and encoding have separate acceptance checks. The native regression test reconstructs the source and checks Adobe-derived sample digests.

The separate transparency capture shows that Photoshop applies the sample conversion to explicit alpha as well as RGB.
Photato’s transparent PNG writer matches every pixel when given the same already-converted samples.
The full workflow from an external transparent PNG still has an open import difference.
Opaque RGB16 does not expand the supported Adobe-compatible PNG action input.

Oblique rotation matches the Adobe canvas dimensions. The results match 821,711 of 1,192,320 pixels at 30° clockwise,
858,640 of 1,192,320 pixels at 30° counterclockwise and 612,286 of 998,100 pixels at 17.5° clockwise.
The unedited calibration chart matches all 614,400 pixels. The audit also measures the rotated region outside shared white.

The Xcode Debug build and 14 focused checks passed. All 698 selected optimized tests passed on each architecture, including 102 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `b34445c25f9ec23f670df1a42d2e7081cd73634560cd1060e18d03aabbf81728`.

- [Qualification receipts](SOURCE_PUBLICATION_894.json)
- [Output audit](OUTPUT_PARITY_AUDIT.md)
