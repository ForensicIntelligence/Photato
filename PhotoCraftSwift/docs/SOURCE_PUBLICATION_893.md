# Arbitrary canvas rotation and RGB16 output measurements

The Arbitrary canvas rotation sheet accepts an angle and direction, previews the expanded size and commits one undoable edit. The native API and Actions use the same rotation. Quarter turns preserve existing pixel positions without interpolation.

The desktop sheet, authenticated `document.rotateArbitrary` command and recorded Actions share the geometry. Actions format 82
records the signed angle and the opaque Background fill. The geometry transforms layers, masks, channels, coverage and saved paths.
Existing artboard, guide, video and animation restrictions apply where their models cannot represent the requested oblique result.

In the isolated native app, entering 30° showed 1,152 × 1,035 before applying the change. Command-Z restored 960 × 640. Escape cancelled a second rotation.
The authenticated API tests cover malformed input, a successful transaction, and Undo. The other focused checks cover the menu and Action replay. The first optimized test run found assertions still expecting 308 API commands. The runtime reported the expected 309 with Arbitrary rotation present. The corrected catalogue and Actions version assertions were included in a new qualification run.

The Adobe references come from Photoshop 2026 operating on an owned 960 × 640 RGB16 chart at 300 ppi. Both apps used the sRGB IEC61966-2.1
profile and an opaque white background. The audit also measures the rotated region separately, excluding pixels that are white in both outputs.

| Rotation | Canvas dimensions | Exact pixels |
| --- | ---: | ---: |
| 30° clockwise | 1,152 × 1,035 | 632,755 / 1,192,320 |
| 30° counterclockwise | 1,152 × 1,035 | 643,823 / 1,192,320 |
| 17.5° clockwise | 1,109 × 900 | 432,619 / 998,100 |

An unchanged Adobe save and Photato render of the same chart differ by at most two component levels. On a second chart spanning all
65,536 component levels, the whole RGB16 workflow differs at every pixel. Both editors move their own sample values exactly through
90° rotation on that chart. Adobe’s PNG output for all three components follows a 15-bit working grid for the tested round trip.
The qualification receipt records those independent samples and the export hashes. Oblique alignment and resampling also remain open.

The native Debug build and seven focused checks passed. All 696 selected optimized tests passed on each architecture, including 100 recent checks. The signed Universal macOS 14+ ZIP passed extraction, signature and both launch checks. SHA-256 `3c7864e674a5c28071a76896cc45891d781fe562b2977f02d60fea12b0865453`.

- [Qualification receipts](SOURCE_PUBLICATION_893.json)
- [Output audit](OUTPUT_PARITY_AUDIT.md)
- [Adobe canvas rotation guide](https://helpx.adobe.com/photoshop/desktop/crop-resize-transform/crop-straighten/rotate-or-flip-entire-images.html)
