# Build 1012

December 1, 2026 · America/Vancouver

## Report

The first community report identified floating document focus, artwork transfer, the empty workspace, the Levels shortcut and controls, local model setup and memory usage, and Photoshop layered output. About Photato adds a Thanks section and lists `plugsnpixels` first. The repository link in About now reflects its public status.

## Changes and findings

- `DocumentWorkspace` and `Application` use independent floating document windows, cascade their initial positions, and keep an empty workspace after the last document closes. `CanvasView` defers layer and selected-pixel moves until the pointer moves. A click cannot issue a move against a locked Background.
- `CanvasArtworkDrag` carries an in-process artwork snapshot to a destination canvas or tab. `Clipboard` and the mode-aware paste pipeline handle placement, color management, editable layer copies and destination Undo. A copied Background becomes a regular layer. `clipboard.paste` exposes the same explicit `atPoint` placement. Floating sheets follow the document for Levels and local generation.
- `LevelsControls` uses one scale for the histogram and its three input handles, with an output ramp, two output handles and numeric fields. The underlying Levels command and request schema are unchanged.
- `GenerativeFillControls` moves Model Setup above the prompt and explains the model’s working resolution. Local prompt, instruction and reference pipelines use reduced-memory mode on Macs with up to 16 GB. Variation count remains adjustable. No model weights or prompt sampler changed.
- `GeneratedPhotoshopCopy` prepares a separate editable PSD/PSB through the desktop and authenticated download paths. It encodes generated Smart Object contents with Photoshop-readable layers and preserves the selected variation and layer comps. Photato’s native document keeps its original generation records. `PSDLayerComps` writes four-byte-aligned `cmls` descriptors with padding included in their recorded length. The original file and file associations remain under the user’s control.
- About’s Thanks section and empty workspace are desktop presentation changes. There is no corresponding Firefly v2 desktop action; the Photato API adds a clipboard placement and reports the Photoshop-copy behavior.

## Test history

The first Debug build succeeded. The first regression run identified that the inherited whole-layer paste path ignored a requested center. The repair gives explicit center placement its own typed value and preserves the original behavior for ordinary centered paste. The next focused run passed five cases including HTTP validation and Undo.

In live Photoshop 2026, the outer synthetic PSD opened. Edit Contents rejected the embedded PSD. The same bytes failed as a standalone file. Removing only resource 1065 and changing channel compression to Raw did not resolve the rejection. Removing the per-layer comp metadata allowed the file to open. Aligning the `cmls` payload to four bytes allowed Photoshop to open the standalone PSD with its layer comp data intact, so the repair preserves the editable alternatives.

In the native QA app, Command‑L opened Levels on a tab and a floating canvas. Dragging the black point updated its field from 0 to 49. Cycling brought the first floating document forward. Closing both left the Photato workspace open. The About window showed `plugsnpixels`. Generate Image displayed Model Setup before the prompt.

The desktop Save a Copy dialog selected Photoshop and proposed a `.psd` file for a generated 16-bit document. Photoshop 2026 opened that 16-bit copy and Edit Contents opened its three embedded variations. A separate 8-bit fixture opened with both embedded alternatives visible in the Photoshop Layers panel. The fixtures were closed without changes. The authenticated download test compared its PSD bytes with the same desktop preparation.

The focused Debug run passed all six feedback regressions and eight layer-comp tests. For the layer-comp suite, an initially absent pinned reference was supplied from the existing local copy and verified. Its file remains ignored by Git. The fixture-rewriting test now admits the same descriptor padding as the production reader and asserts that the emitted length is divisible by four. Three broader suites reproduced the existing RGB16/HDR or protected-sample discrepancies in build 1011. Their assertions and optional model skips remain in place.

Both first optimized build attempts noticed changed source inputs while the Photoshop interoperability fix was in progress. The second attempts built the final application slices but reused an imaging test object compiled before its fixture parser accepted the new alignment. A third build rebuilt that test module for both architectures. The first packaging attempt captured a diagnostic message in the entitlement plist stream. The retry kept stdout and stderr separate and retained the earlier log.

## Universal preview

The same 49 focused tests passed in Release on Apple Silicon and translated Intel. Across the two runs, all six new regressions passed, including cross-document copy and Undo, the authenticated placement and export paths, Levels mapping, and the constrained-memory policy.

The extracted development ZIP contains signed `arm64` and `x86_64` slices targeting macOS 14.0. Both slices launched the offscreen smoke fixture. The archive is 104,848,663 bytes, with SHA‑256 `3e61638f88a0c53a35671813ad3c6bc137bae42a205b14edb5776debd7a3bde0`. [Qualification record](SOURCE_PUBLICATION_1012.json)

The development history inventory has the same 704 unresolved historical file references as build 1011. The refreshed diary adds no missing references.

## Remaining limits

The desktop drag’s shared copy, placement and undo path passed the regression tests. The computer-use interface returned `noWindowsAvailable` for canvas pointer input, so a physical cross-window drag was unavailable for the live checklist.

The report did not include the original file, so the provenance of its Finder association is unknown. The reported M2/16 GB configuration and desert image were unavailable for direct comparison. Reduced-memory mode and the one-variation default are tested as configuration behavior. The 512 px diffusion model still limits detail and follows prompts with varying reliability.

The desktop Photoshop 2026 parity estimate stays at 55%. This build fixes individual workflows without establishing a higher overall parity figure.
