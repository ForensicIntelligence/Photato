# Build 844 · Paint and erase Camera Raw masks

Press K in Camera Raw to start a Brush mask. Set Size, Feather, Flow and Density in Masking. Paint and Erase have separate tip settings. Hold Option to switch modes for a stroke. Shift-K adds a Brush component to the selected mask. The Add, Subtract and Intersect menus can also place a Brush in a compound mask. Auto Mask limits coverage using the source colors around each dab.

Brush dabs stay in sensor coordinates through zoom, crop and rotation. The viewport shows a bounded draft mask while you drag. A release commits one editable stroke and uses the full RAW development pipeline. Undo removes the committed stroke. Brush recipes use native archive version 103. The optional Photato API shares the coverage and accepts settings JSON up to 8 MiB. XMP stores supported brush recipes as ordered groups of paint and erase strokes. The published Photoshop v2 LightroomEdits request has no local mask option.

## Validation

- Debug passes 46 imaging checks, nine RAW API and XMP workflow checks, three cursor and sampling checks, and two Help checks. The authenticated workflow used a settings request larger than 32 KiB, verified editable DNG reopening, tested version 102 rejection and version 103 negotiation, verified original DNG bytes, and undid the edit.
- In the native app, K opened the Brush controls. Paint, Erase and temporary Option erase produced separate XMP stroke records. Undo kept the paint stroke and removed the erase. The first Shift-K registration inside a menu failed. The revised control added a second component, and Undo removed it while retaining 125% preview zoom. Cancel kept both owned source files unchanged.
- Adobe Camera Raw 18.1.1 showed a two-point change to Size, a ten-point change to Feather and Flow, and the digit-to-Density mapping. The native test reproduced the Size, Feather, Flow and Density changes. The cursor checks exercise all sixteen modifier combinations and a captured erase through release and focus loss.
- The ordinary paint and erase comparisons against six Adobe renders averaged 12.39–92.74 codes of difference in the five non-Auto Mask TIFFs. The steeper hard-brush edge used denser samples and brought its mean difference from 104.20 to 92.74 codes. Auto Mask averaged 1,319.55 codes of difference. Byte-identical rendering, tablet input and end-to-end display cadence remain open.
- Adobe reopened three Photato-written DNG brush recipes. Adobe-rendered outputs differed from their Adobe-authored counterparts by 0.015–0.266 mean channel codes. The original sensor arrays matched in all three pairs.
- The optimized Apple Silicon preview raster benchmark prepared 96 × 54 pixels from an 8,192 × 4,608 sensor in a 1.38 ms median with one stroke, 2.70 ms with eight, and 5.81 ms with 24. All 47 warm frames in each run fit a 16.67 ms compute budget. UI presentation and full RAW rendering remain unmeasured.
- Both optimized builds passed 538 selected tests, including all five new Brush methods. The Intel build ran under Rosetta. The extracted Universal macOS 14+ ZIP passed signature and offscreen checks on both slices. The ZIP contains 81,694,234 bytes with SHA-256 `edc279d0dabd4055f0b8bbb9cb34ede8e2439a2435fa05f205df2fccab2b23e2`.

**Development progress.** 23d 8h 56m 31s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference measurements](CAMERA_RAW_BRUSH_REFERENCE_844.json) · [Adobe Masking guide](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/masking-and-local-adjustments/masking.html) · [Adobe shortcuts](https://helpx.adobe.com/camera-raw/desktop/get-started/overview-and-setup/default-keyboard-shortcuts.html)

The public diary and Universal download checks passed. The history inventory retains the same 704 references to older local artifacts absent from the public checkout. This checkpoint adds no missing references.
