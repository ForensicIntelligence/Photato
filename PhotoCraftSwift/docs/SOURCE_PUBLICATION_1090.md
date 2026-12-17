# Source Publication 1090 — Document Tab Context Menu, Beta UX Audit & Full Gradient Parity Verification

- **Build:** `1090` (base `1089`, commit `148afb3dfefa1bc76d23d3d61349f80f5b97b862`)
- **Date:** `2026-12-17`
- **Status:** Verified and published on `main` and `development` (with full gradient engine and all 8 beta UX fixes simultaneously shipped in pure-Rust [Russet `v0.2.1`](https://github.com/ForensicIntelligence/Russet))

## Summary of changes & audit findings

- **Document Tab Right-Click Context Menu (`DocumentTabControl.swift`):** Added `override func menu(for event: NSEvent) -> NSMenu?` to `DocumentTabButton` exposing `Move to New Window` (Float in Window), `Float All in Windows`, `Consolidate All to Tabs`, `Close`, `Close Others`, and `Close All` directly on every document tab.
- **Full 8-Point Beta UX Audit Verified:** Confirmed Photato launches into the dark empty workspace frame without a blinding-white default document (`applicationOpenUntitledFile`), provides Layers footer trash icon + right-click layer contextual menu + Delete shortcut, zooms only the canvas on `Cmd+`/`Cmd-` (never the UI), supports in-place inline layer renaming on double-click (`Return` commits, `Esc` cancels, and dialog OK buttons bind `.keyboardShortcut(.defaultAction)`), supports `Shift`-click range and `Cmd`-click multi-layer selection (`EditorStore.select(_:modifiers:)`), shows a close `×` button on every tab and handles `Cmd+W` cleanly, and prompts Save / Don't Save / Cancel on quit when documents have unsaved edits.
- **Full Gradient Parity Verification Across All Forms:** Executed all **145 / 145** Release Gradient tests across `PhotoCraftCoreTests`, `PhotoCraftImagingTests`, and `PhotoCraftAppTests` (`0` failures, `0` crashes), verifying Gradient Tool, Gradient Fill Layers (`GdFl`), Gradient Overlay Layer Styles (`GrFl`), Gradient Map Adjustments (`GdMp`, Classic/Linear/Perceptual), and Vector Shape Gradient Fills across RGB8, RGB16, and RGB32. Note: solid-stop gradients match Photoshop across all 5 styles and interpolation modes; Photoshop Noise-type gradients remain preserved on PSD import/save with native Noise-gradient rendering still pending.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,829,890` bytes / `99.97 MiB`, strictly below GitHub's `100 MiB` limit, SHA-256 `5002c45a14c5b61d6936c0834f17c588faf15c3a557e19e4d070f81cfbead839`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`144,161,600` bytes, SHA-256 `948f98024edca40c048f36ba73dadafe3575ffd522327fd289462919dc3c4a69`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,938` bytes, SHA-256 `cb96a4bcb8c36f99666c7c5d42e0a53ca759dc86c593b5a5518474a8f9380b9a`)
  - Intel under Rosetta (`x86_64`): passed (`173,231` bytes, SHA-256 `40b8736c43bdac31ec6ca44f3349f6082851f8518e30f9e6e0aba3a9a9ae4f4b`)

## Qualification boundaries

- **Regression:** **227 / 227** targeted Release tests passed (**82 / 82** across `WorkspaceTests`, `DocumentClosingTests`, `DesktopUXParityTests`, `PhotoshopMenuTests`, and `LayerName` + **145 / 145** across all `Gradient` test suites; `0` failures, `0` crashes; full catalog **6,704** tests).
- **Live Photoshop `27.2.0` oracle coverage:** Retains **410 / 417 (`98.3%` raw / `410 / 415 = 98.8%` deterministic; `373 / 417` literal bit-exact; `411 / 417` `<= 1` step)** across Waves 1–13.
