# Build 841 · Global RAW Exposure

Camera Raw’s Light panel and the RAW-source recipe now apply global Exposure in the same linear stage as local mask exposure. The separate Sensor Exposure control remains a RAW decoder setting. Camera Raw Filter on rendered pixels retains its existing behavior. An older RAW recipe with nonzero global Exposure can produce a different result when Photato redevelops it.

The renderer keeps cached sensor pixels immutable and combines the global EV with each local contribution. When they cancel, it copies the original samples exactly. Crop, rotation, and Luminance Range continue to use the same neutral mask input. A standalone Luminance Range also stops advertising an empty Linear Gradient to assistive technologies. Photato Help adds a searchable Luminance Range article.

## Checks

- The Apple Silicon Debug checks passed 43 selected imaging cases. They cover uniform-mask equivalence, exact cancellation, and a mixed local adjustment and radial mask.
- Seven Camera Raw XMP and API workflow tests, three sensor-cache tests, and two Help tests passed in Debug.
- In the native Camera Raw workspace, dragging to −1.01 EV changed both the image and histogram. One Undo restored zero. The imported standalone Luminance Range retained its limits and exposed no spatial canvas to assistive technologies. Cancel preserved the test DNG.
- The first optimized run caught an earlier large-RAW assertion based on RGB exposure after tone mapping. The revised test compares two regions against an independently applied uniform RAW mask followed by contrast and vibrance. It keeps the file-backed, archive round-trip, and original-byte checks. The 37.7-megapixel check passed in Debug.
- Both optimized builds passed 528 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 7h 28m 50s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

The public diary and Universal download checks pass. The history inventory still lists 704 unpublished paths to older local artifacts. No new reference is missing.

## Adobe comparison

Adobe Camera Raw 18.1.1 exported twelve 16-bit sRGB TIFFs from owned neutral and chromatic Bayer fixtures. The inputs cover Exposure −2, −0.5, 0, +0.5, +1, and +2 EV on each scene. Moving the adjustment before tone mapping reduced mean absolute channel error in all ten adjusted outputs, from 1,670.04–6,575.33 to 405.63–1,516.38 codes. Both unedited Photato controls matched build 840 byte for byte. The four previous −1 EV reference cases also matched the independent uniform-gain prototype. Adobe pixel equality remains open.

[Comparison measurements](CAMERA_RAW_GLOBAL_EXPOSURE_REFERENCE_841.json)
