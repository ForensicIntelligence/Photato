# UI audit, December 2, 2026

This audit followed the second beta report through Photato’s SwiftUI and AppKit code. It covered document focus, tab and floating-window ownership, preview presentation, custom canvas bounds, wheel direction, and live editing feedback. The source sweep traced 72 sheet declarations and six custom scroll handlers, and followed the native window, modal, and drawing entry points.

## Window and dialog fixes

- Docked documents and floating documents now use the same presentation code. A sheet follows the document that owns it. A sheet on the application frame keeps its place above floating artwork. An inactive floating window can no longer dispatch component shortcuts to another document.
- Levels, Curves, Hue/Saturation, Color Balance, Gradient Map, Color Lookup, tonal adjustments, classic adjustments, proof settings, and live shape properties now use the same movable preview panels as Layer Style and filters. Closing a panel cancels its draft. Naming, file, and self-contained editing dialogs keep their document-modal behavior.
- New floating documents fit to their own measured viewport. Detaching an already zoomed document keeps its chosen zoom.

## Canvas fixes

- Liquify, Select and Mask, and both Content-Aware Fill panes clip the artwork to their viewport during zoom and pan. The tests render directly into a larger bitmap and check the pixels outside each pane.
- Sky Replacement keeps the last completed preview visible while the next one renders. Rapid drag updates are coalesced, and only the final rendered position can be applied. Selected-pixel moves can also display completed intermediate frames within the current viewport before the final edit.
- The six custom canvas wheel handlers use AppKit's scroll deltas. The Sky containment test now asserts the same direction as the system sends.

## Verification

The first Apple Silicon Debug run passed 154 of 157 tests across 24 suites. All three failures also reproduced in the build 1014 test binary. The new tests passed, including the AppKit checks for an image window owning both a movable adjustment panel and a modal sheet, and the check that rapid Sky dragging applies the exact last offset with one undo step. Existing hosted Sky checks verified that its preview stays inside the pane and leaves the controls reachable.

The local Release preview is a Universal app with arm64 and x86_64 slices targeting macOS 14.0. The extracted app passed strict signature verification and offscreen launches on Apple Silicon and under Rosetta. The ZIP SHA-256 is `801a5622fd5cf1461182f4fdf7a691ca12ed92e13149439e6c2d9e253f9cf6fe`. The app is ad hoc signed and uses a separate bundle identifier.

The source audit and hosted checks cover the reported classes of bugs. Physical mouse and trackpad behavior, multi-display placement, runtime on macOS 14 and native Intel hardware, and sustained editing at 60 fps remain unverified.

## Follow-up on the three test failures

The Sky gesture and Customize Proof tests tried to save screenshots in directories that only existed during older runs. The original tests passed when those directories were created. Both tests now verify PNG rendering in memory. Setting `PHOTATO_TEST_CAPTURE_DIR` saves the rendered images to a requested directory and creates any missing parent directories. Both tests passed in an empty working directory with screenshot export disabled and again with export enabled. The saved PNGs matched the originals byte for byte.

The Liquify test still used the older ICC profile budget as the maximum for the shared document command route. The larger Filter Gallery texture upload sets the current limit of 89,544,024 bytes. The revised test checks that the route can carry the declared payloads and that HTTP framing accepts a declared body at the limit and returns HTTP 413 one byte above it. It also checks the existing Liquify response schema. The updated test passed in isolation.

The Filter Gallery suite exposed a second stale API assertion. Build 1014 also failed its check for exactly 267 commands. The test now verifies through HTTP that the catalog lists the texture command once and advertises its upload budget.

The follow-up passed all 157 tests from the original audit, plus 19 tests for Filter Gallery textures and image-generation references. The three original cases also passed individually after the last test build. These changes are confined to the test suite.
