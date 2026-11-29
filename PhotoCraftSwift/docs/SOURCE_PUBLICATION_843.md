# Build 843 · Camera Raw Color Range

Camera Raw supports point and area color sampling on original RAW photos. Shift-C opens the sampling tool. Shift adds up to five samples, and Option-click removes a marked sample. Refine changes the width of the selected color range. Add, Subtract and Intersect work with other mask components.

The native renderer uses a file-backed, exposure-neutral color plane with the same coverage for the overlay, local exposure, other supported adjustments and the Photato API. Native archive version 102 retains the editable recipe. Adobe-authored point and area coefficients are retained in supported XMP. Photato stores newly authored masks in its own XMP metadata when they have no Adobe color model.

## Validation

- Native Xcode Debug testing verified Shift-C, Refine 50, an added point, Option removal, Undo and an intersected area sample. Cancel left the owned DNG unchanged.
- Eight API and XMP tests passed, including rejection of incompatible component fields, native archive version negotiation, preservation of original DNG bytes, and restoration from a Photato-written DNG. The cursor check passed all sixteen modifier combinations with no samples, one sample, and five samples.
- Adobe Camera Raw exported twelve controlled 16-bit TIFFs and twelve pixel-identical repeats. The native candidate’s mean absolute differences on these outputs remain 1,162.29–2,665.75 channel codes.
- Adobe reopened the corrected Photato-written point, area, and two-point XMP packets and produced three TIFFs. Compared with Adobe exports of the matching Adobe-authored recipes, mean channel differences were 0.37–0.64 codes and maxima were 123–168. The first packet form combined RDF scalar attributes with a resource declaration and failed to open. The revised writer uses a nested RDF description.
- The final Debug rebuild passed 44 imaging checks, eight workflow checks, two Help checks and the cursor check. The rotated-area test verifies sampling stays inside the mapped corners. All twelve native TIFF pixel arrays matched their previous candidate outputs after the XMP and geometry fixes. The first optimized test listing mixed SwiftPM warnings with test names and cut one Workflow Guide method in half. Re-listed with separate output streams and resumed with the same optimized binaries. All retained XCTest logs were checked against the repaired list. Both optimized builds passed 533 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 8h 6m 36s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity. Broader camera profiles remain open. End-to-end Photoshop parity remains open.

[Reference measurements](CAMERA_RAW_COLOR_RANGE_REFERENCE_843.json)

The public diary and Universal download checks passed. The history inventory retains the same 704 references to older local artifacts absent from the public checkout. This checkpoint adds no missing references.
