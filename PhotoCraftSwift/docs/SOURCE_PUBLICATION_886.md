# Camera Raw Lens Blur

Build 886 adds an editable depth plane and optical blur to the native Camera Raw Filter and sensor RAW development. PNG, TIFF and other rendered RGB sources can use a depth map supplied from the matching photo. Photato reads device depth from supported image files and optionally estimates depth locally with Apple's Depth Anything V2 Small Core ML model on Apple Silicon and macOS 26 or later. The model is an optional download.

The desktop panel exposes Blur Amount, Near Focus, Far Focus, five bokeh shapes, Cat Eye, Bokeh Boost, Point or Area Focus, and Visualize Depth. Displayed points and areas are mapped back through Camera Raw crop, correction, and orientation to the original depth plane. The renderer keeps stable tile boundaries, preserves alpha samples and rejects foreground spill into the blurred background. Direct RGB and Smart Filter previews use a bounded overview, while final edits render at the source resolution.

The authenticated Photato command `cameraRaw.lensDepth.prepare` can read device depth, estimate it locally, or refocus an existing recipe. Creating or refocusing the recipe leaves the document and its history intact. Apply the returned recipe through `filter.apply`, `smartFilter.set`, or sensor `raw.develop`. Native archive version 116 stores the editable map and controls. A small recipe survives a Photato private XMP sidecar. Adobe-portable XMP reports the unsupported depth recipe explicitly.

## Observed results

- The focused Debug suite passed five native core and imaging cases. Tests cover oriented HEIC depth, rotated and cropped focus coordinates, unknown depth, alpha, tile boundaries, original archive compatibility, and editable save and reopen.
- The authenticated HTTP check passed embedded depth preparation, region and point refocusing, native workspace preview, commit and Undo.
- A generated two-plane HEIC produced the expected near and far focus at 240 × 320. Five apertures produce distinguishable outputs. Dense and file-backed rendering agree on the measured sample buffers.
- The locally installed Apple model produced a 518 × 392 map on the Nikon photo, with the sky farther than the foreground.
- The full 3,008 × 2,000 Nikon D70s sensor development kept all 153,600 compared near-plane bytes. The far-plane patch changed 114,171 bytes. The reopened native archive preserved the original NEF, the editable settings and both sample patches. The source is raw.pixls.us record 1117, licensed CC0. The focus test used a generated two-plane map with that camera source.
- In the native Xcode Debug app, Shift-Command-A opened the Camera Raw Filter. Loading the HEIC provided the far focus band of 75–100. Clicking the near plane moved the band to 0–25. Dragging across both planes selected 0–100. Local Undo restored 0–25. Commit appeared in the editor's Edit menu, and editor Undo exposed Redo Camera Raw Filter.

## Remaining comparison and validation

Adobe's documented Subject Focus and manual Focus/Blur refinement brushes remain open. Photato's optical model still needs a matched Adobe reference capture. The device-depth, file-backed, and RAW results above verify Photato's own expected behavior. Adobe byte equality remains open. Physical Intel and macOS 14 runtime checks also remain open.

The first desktop pass exposed seams between translucent depth cells. The final renderer draws neighboring cells without overlap or edge antialiasing. A second live preview confirmed the grid seams were gone and retained the fixture’s original horizontal texture. The final source manifest records 9,694 pinned inputs.

The Xcode Debug qualification used the existing local build flag for shell-script sandboxing. With the default sandbox enabled, the icon generation failed at a temporary rename. A scratch change to the icon script moved that step forward and exposed a second failure in the bundled Sky model compiler. Both failures occur during asset generation. The normal Xcode build still needs a separate packaging repair.

[Adobe Camera Raw Lens Blur](https://helpx.adobe.com/camera-raw/desktop/edit-and-enhance-images/sharpening-and-noise/lens-blur.html)

A cross-architecture check converted all 65,536 binary16 words. Apple Silicon and Intel under Rosetta produced the same Float32 bit patterns, and the Apple Silicon results agreed with Swift’s native conversion for every non-NaN word.

The first optimized Intel compile found that Swift’s native Float16 conversion is unavailable on x86_64. The depth reader now uses Photato’s existing binary16 decoder on both architectures. The original compile logs are preserved.

The second optimized compile reached the loopback test and detected an implicit isolation boundary in the focus helper. Test-only main-actor isolation preserves all assertions. Both compiler logs are retained.

## Optimized package

All 679 selected optimized checks passed on each architecture, including 83 recent checks. The Intel lane ran under Rosetta. The Universal macOS 14+ ZIP passed the signature, extraction and both launch checks. It contains 104,658,437 bytes with SHA-256 `de108ac2ac1cd4f2813d429b76f8432e2b52c79f804e52a6f8d14ebbd3cfac43`.

**Development progress.** 24d 1h 54m 22s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Package and test receipts](SOURCE_PUBLICATION_886.json).
