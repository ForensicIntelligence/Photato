# Source Publication 1092: Drag-Layer-to-Trash & Duplicate Drop Targets + Full-Row Double-Click Inline Layer Rename (Mirrored with Russet v0.3.1)

- **Build:** `1092` (base `1091`, commit `864530488c13d3f9c62f8c74a2232c144a0c35df`)
- **Date:** `2026-12-17`
- **Status:** Verified and published on `main` and `development` alongside pure-Rust [Russet `v0.3.1`](https://github.com/ForensicIntelligence/Russet) (which fixes all 6 beta-tester follow-up UX items: floating document windows staying above the workspace while active, full keyboard command routing (`Cmd+`, `Cmd-`, `Cmd+0`, `Cmd+1`, `Cmd+W`, `Cmd+J`, etc.) and trackpad zoom inside floating windows, double-click inline layer renaming without click-stealing, Photoshop-style drag-layer-to-trash / drag-to-`+` duplicate / drag-to-reorder, and multi-image `File > Open…`).

## Summary of changes

- **Drag Layer to Trash & `+` Duplicate Footer Drop Targets (`LayerDeletionControls.swift`, `WorkspaceLayers.swift`):** Added `EditorStore.deleteDraggedLayer(_:)` (immediate Photoshop-style single-step undoable deletion of the dragged layer or active multi-layer selection when dropped onto the footer trash icon) and `EditorStore.duplicateDraggedLayer(_:)` (duplicating any layer dropped onto the footer `+` button), wired via `.dropDestination(for: String.self)` on both footer controls.
- **Full-Width Double-Click Inline Layer Rename (`WorkspaceLayers.swift`):** Expanded the layer name hit region to fill the row width (`.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())`) and added a `clickCount >= 2` check in the simultaneous tap handler so double-clicking anywhere on a layer's name reliably enters in-place inline renaming without outer row tap/drag gestures swallowing the second click.
- **Regression Coverage (`DesktopUXParityTests.swift`):** Added `testDragLayerToTrashAndPlusFooterTargets`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,771,095` bytes / `99.92 MiB`, strictly below GitHub's `100 MiB` limit, SHA-256 `a6de3de23de23e7f9dad2f52f6c8fbd99fc5dac5a9ae7a732347bb0a1e60fff4`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`144,327,136` bytes, SHA-256 `ceb34fa3414360ab2aaef636d4805bab4a05615345a9d1f75ded2d0001753a4e`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,938` bytes, SHA-256 `cb96a4bcb8c36f99666c7c5d42e0a53ca759dc86c593b5a5518474a8f9380b9a`)
  - Intel under Rosetta (`x86_64`): passed (`173,231` bytes, SHA-256 `40b8736c43bdac31ec6ca44f3349f6082851f8518e30f9e6e0aba3a9a9ae4f4b`)

## Qualification boundaries

- **Regression:** **74 / 74** targeted Release tests passed (`DesktopUXParityTests` [`+1` new], `LayerName*`, `WorkspaceTests`, `DocumentClosingTests`; `0` failures, `0` crashes; full catalog **6,706** tests).
- **Live Photoshop `27.2.0` oracle coverage:** Retains **411 / 417 (`98.6%` raw / `411 / 415 = 99.0%` deterministic; `374 / 417` literal bit-exact; `412 / 417` `<= 1` step)** across Waves 1-13.
