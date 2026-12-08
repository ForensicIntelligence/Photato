# Photato build 1020

The complete optimized Apple Silicon regression ran all **6,601** tests: **6,585 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Build 1020 adds **17 pending Photoshop 2026 commands** end-to-end across Core/Imaging, native desktop menus, and the authenticated Photato `/v1` Automation API (9 new API commands, bringing `AutomationCommand.definitions` from 310 to 319), and reconciles 6 already-bound menu commands in `COMMAND_PARITY.csv` (**494 partial, 163 pending** out of 657 commands). GitHub's `main` and `development` branches both carry build 1020. The estimated desktop workflow parity is 57%.

## Implemented command deltas (17 new + 6 reconciled)

- **Layer cleanup, rasterization, and masks (3):**
  - `layer.delete.hiddenLayers` (`Layer > Delete > Hidden Layers`, `layers.deleteHidden`) — deletes unlocked hidden layers and hidden-group descendants in one Undo step while preserving Background, locked layers, and at least one surviving layer.
  - `layer.rasterize.allLayers` (`Layer > Rasterize > All Layers`, `layers.rasterizeAll`) — rasterizes all eligible unlocked non-raster layers (Smart Objects, text, shapes, fills) in one Undo step while preserving adjustment and locked layers.
  - `file.scripts.flattenAllMasks` (`File > Scripts > Flatten All Masks`, `layers.flattenAllMasks`) — applies all unlocked raster pixel masks across the document in one Undo step via the shared mask-application engine.
- **Layer styles (2):**
  - `layer.layerStyle.hideAllEffects` (`Layer > Layer Style > Hide All Effects` / dynamic `Show All Effects`, `layerStyle.hideAllEffects`) — toggles `style.enabled` across all unlocked styled layers in one Undo step.
  - `layer.layerStyle.scaleEffects` (`Layer > Layer Style > Scale Effects…`, `layerStyle.scaleEffects`) — native dialog and API scaling spatial layer-effect dimensions (`1%–1000%`) with parameter clamping and validation in one Undo step.
- **Edit history & purge (6):**
  - `edit.toggleLastState` (`Edit > Toggle Last State`, `Alt+Cmd+Z` and `F1` alternate shortcut) — toggles between the current document state and immediately preceding state.
  - `edit.purge.undo`, `edit.purge.clipboard`, `edit.purge.histories`, `edit.purge.videoCache`, `edit.purge.all` (`Edit > Purge > …`, `document.purge`) — clears undo/redo history stacks, pasteboard, and display caches without mutating document pixels.
- **Selection expansion (2):**
  - `select.grow` (`Select > Grow`, `selection.grow`) — contiguous 4-way color-range expansion across RGB8, RGB16, and RGB32 in one Undo step.
  - `select.similar` (`Select > Similar`, `selection.similar`) — global canvas color-range expansion across RGB8, RGB16, and RGB32 in one Undo step.
- **View navigation & display (4):**
  - `view.twoHundredPercent` (`View > 200%`), `view.fitLayersOnScreen` (`View > Fit Layer(s) on Screen`), `view.printSize` (`View > Print Size`), and `view.flipHorizontal` (`View > Flip Horizontal`, `view.flipHorizontal`) — non-destructive horizontal canvas mirroring with inverted pointer/view coordinate mapping and menu checkmark state.
- **Reconciled already-bound menu commands (6):** `file.export.pathsToIllustrator`, `view.screenMode.standard`, `view.screenMode.fullScreenWithMenuBar`, `view.screenMode.fullScreen`, `window.panel.shapes`, and `window.panel.styles`.

## Verification

- **Full release `arm64` sweep:** **6,585 passed, 0 failed, 16 skipped, 0 missing, 0 interruptions** in 668.38s (11 new tests added in `CommandDeltaCoreTests`, `CommandDeltaImagingTests`, and `CommandDeltaWorkflowTests`).
- **Universal archive (`downloads/Photato-universal.zip`):** 102,366,804 bytes, SHA-256 `c37f5738f67afed3a85de8732922dc9f745813027d07ff80c385c02c664fc4b0`, `arm64` + `x86_64`, `minos 14.0` on both slices, ad-hoc signed and verified via `codesign --verify --deep --strict`, with verified offscreen workspace launches (`--snapshot`) on both native `arm64` and Rosetta `x86_64`.
- **Unverified surfaces:** Physical Intel hardware, macOS 14 runtime, full Intel XCTest execution, and the 16 skipped optional CoreML/24–36 MP corpus tests were not executed in this environment.

[Machine-readable results](SOURCE_PUBLICATION_1020.json) · [Developer diary](../../DEVELOPER_DIARY.md) · [Build download](../../downloads/Photato-universal.zip)
