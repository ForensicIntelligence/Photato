# Build 839 · Editable Camera Raw compound masks

A Camera Raw mask can contain ordered Linear and Radial Gradient components. Add, Subtract, and Intersect work in the native editor, Photato's RAW API, and supported XMP recipes. Components can be renamed, inverted, disabled, rearranged, and removed. Preview, overlay, undo, and redo use the same mask recipe.

An editable compound-mask Smart Object uses native archive version 100. The native loader continues to read earlier versions. Native API downloads require an explicit version 100 request when the document contains compound masks. A version 99 request returns 422 so a client cannot silently discard component edits. Original RAW bytes are retained.

## Checks

- In the native app, added a subtractive Linear Gradient to an imported Radial Gradient, checked Undo and Redo, then drew an intersecting Radial Gradient. Cancel returned to the editor. The fixture file still matched its original bytes.
- Xcode Debug passed 40 selected imaging checks and all six source-XMP workflow tests. The authenticated API test rejected duplicate IDs, applied the compound edit with crop and rotation, reopened its native archive, preserved the original DNG bytes, and checked undo and redo.
- Both optimized builds passed 524 selected tests on Apple Silicon and translated Intel. The extracted Universal ZIP passed a signature check and offscreen smoke tests on both slices.

**Development progress.** 23d 6h 13m 18s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.
- The expanded indexed-archive suite found that a rejection test still named version 87. The same assertion failed on published build 838. Updated it to use the first unsupported version and reran the indexed suite on both optimized architectures. The app binaries were byte-for-byte unchanged, so the unaffected passing test groups were retained.

## Comparison with Adobe Camera Raw 18.1.1

Twelve exported TIFFs from owned synthetic DNGs established the order and soft coverage rules. Add uses alpha union. Subtract multiplies the current coverage by the unselected remainder. Adobe's inverted subtract component represents an intersection. The Adobe renderer processed controlled variations of a recorded XMP recipe. Unrecognized component types and blend modes remain opaque on import.

Across eight compared Adobe TIFFs, mean absolute 16-bit channel differences were 19.16–172.64. A neutral calibration isolated the largest difference. Adobe and Photato use different exposure transfer curves for that fixture. Applying Adobe's reference curve as a diagnostic reduced the inverted Add case from 172.64 to 5.76 codes. That curve is specific to the test image and is absent from the app. Exact Adobe pixel equivalence remains open.

[Adobe coverage reference](CAMERA_RAW_COMPOUND_REFERENCE_839.json) · [Native comparison and diagnostic](CAMERA_RAW_COMPOUND_NATIVE_839.json)
