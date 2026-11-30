# RGB16 and grayscale PNG transparency imports

Photato now matches Photoshop's 16-bit PNG import for explicit opacity in RGB and grayscale. The desktop and Photato API share this behavior. PNGs with a 16-bit transparency key open opaque in both editors.

The RGB and grayscale charts match every decoded sample, including all 65,536 possible 16-bit opacity inputs. The RGB16 reopen and both transparency-key cases also match. PNG container bytes and profile tags remain separate checks.

The native decoder applies the same measured working sample conversion to straight colour and alpha. Hidden RGB survives import and native archive round trips.
The reopened RGBA chart matches all 256 pixels, including samples on the fully transparent rows and outside the visible bounds.
Both explicit-alpha charts cover all 65,536 input words for opacity. The opaque grayscale chart and the grayscale transparency-key chart each cover all 65,536 grayscale input words. The eight-pixel RGB transparency-key chart verifies opacity at the keyed and unkeyed colours.

The RGB transparency-key exports have different PNG colour types. Photoshop writes RGB and Photato writes RGBA with fully opaque alpha.
Photoshop’s grayscale captures embed its Dot Gain 20% working profile. Photato preserves its source tagging behavior. The tests compare decoded sample words and opacity.
Existing 8-bit PNG handling and the Adobe-compatible raster action input contract are preserved.

The retained cases were rerun. The opaque RGB16 round trip, quarter-turn and TIFF output remain exact in the measured sample space. Oblique rotation and HEIC Camera Raw Lens Blur still have sample differences.

The Xcode Debug build and 19 focused checks passed. All 701 selected optimized tests passed on each architecture, including 105 recent tests. The signed Universal macOS 14+ ZIP passed extraction and both launch checks. SHA-256 `b34c1728910e49ffa7aa5adb747159da1e15f4c60feff34ec51545fd3220a76c`.

The first Intel run stalled inside a Workflow Guide menu-tracking test. The test passed in its own AppKit process. The rerun validated all 701 checks against the same optimized executable.

- [Qualification receipts](SOURCE_PUBLICATION_895.json)
- [Output audit](OUTPUT_PARITY_AUDIT.md)
