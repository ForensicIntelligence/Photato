# Build 840 · Camera Raw Luminance Range

Luminance Range selects a brightness band on a RAW photo. The Masking workspace supports point and area sampling, four adjustable limits, a luminance map, and inversion. It supports Add, Subtract, and Intersect within compound masks. The RAW renderer uses the same coverage for previews, pre-tone local exposure, other supported adjustments, Smart Objects, and the Photato API.

A file-backed copy of the exposure-neutral luminance plane keeps coverage attached to source pixels. Turning or cropping a photo changes its presentation. Global exposure changes the developed colors while retaining the selected brightness band. Native archive version 101 retains the settings and sample positions. The API rejects a requested version that cannot represent the range. Compatible Camera Raw XMP settings can be loaded from DNGs and sidecars and written back with the four limits and sample points.

## Checks

- Native macOS testing imported an Adobe-authored Luminance Range, inspected the overlay and luminance map, sampled a new area, restored the previous handles with Undo, and restored the newly sampled range with Redo. A Linear Gradient intersected the range as an editable second component. Cancel left the test DNG unchanged.
- Forty-two selected imaging checks covered exposure-independent range coverage, exact crop and rotation transformation, unchanged exterior pixels, and editable XMP data. Seven API and XMP workflow checks included version negotiation, invalid component rejection, undo, and retention of the original DNG.
- A separate 37.7-megapixel native test kept both the luminance plane and the result file-backed. The composed adjustment darkened the sampled region and retained two exterior regions and the original DNG exactly.
- Both optimized builds passed 527 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 6h 55m 27s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

The public diary and Universal-download checks pass. The refreshed historical inventory still reports the same 704 paths to older local artifacts that the prior public inventory reported. The history audit’s strict check therefore remains incomplete in the publication checkout. All references introduced in step 840 resolve.

## Adobe comparison

Adobe Camera Raw 18.1.1 reopened and saved a Photato-written compact XMP recipe. Its saved settings preserved inversion, all four limits, the center and four sampled corners, and SampleType 1. The controlled data includes 48 Adobe TIFFs of owned grayscale and chromatic Bayer fixtures. In Adobe's 16-bit sRGB exports, the inferred selection stayed nearly invariant when global Exposure changed from 0 to −1 EV. The held-out color strips distinguished scene-linear luminance from simple maximum-channel or average-channel brightness. High green values still differ.

Compared with Adobe, native 16-bit TIFFs from 15 range cases show mean absolute channel differences from 447.95 to 7,608.43 codes. The largest differences occur in the batch with Adobe global Exposure set to −1 EV. A separate sensor-stage probe reduced those errors to 2,369.23–2,828.84 codes for the three masked files. That probe identifies a remaining global exposure issue. It is outside build 840, and exact Adobe pixel equivalence remains open.

[Reference inputs and measurements](CAMERA_RAW_LUMINANCE_REFERENCE_840.json)
