# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **1033** · The 10 most recent entries, newest first.

## 2026-12-09 — Step 1033 — Implement File Automate, Save for Web, Generate Image Assets, Import Notes/Device, and Scripts Browse — 0 pending commands

Completed the final 8 pending Photoshop 2026 commands, clearing all 163 remaining pending items in `COMMAND_PARITY.csv` (**657 partial, 0 pending out of 657 commands**) and reaching **349** Photato `/v1` Automation API commands. Added `File > Automate > Create Droplet…`, `Conditional Mode Change…`, `Lens Correction…`, `File > Export > Save for Web…` (`Alt+Shift+Cmd+S`), `ImageAssetsGenerator` (`generate.imageAssets`), `File > Import > Notes…` (`notes.import`), `Images from Device…`, and `File > Scripts > Browse…`.

The complete optimized Apple Silicon regression accounted for all **6,615** cases: **6,599 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. The Universal build 1033 archive (`arm64` + `x86_64`, macOS 14.0 minimum, 98.44 MiB) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta. Build 1033 is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 75%. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1033) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1032 — Implement Edit Search palette, Check Spelling, Toolbar customization, and Preset Manager

Added 6 pending Edit and Preset commands: `Edit > Search` (`Cmd+F`) live command/layer search palette, `Edit > Check Spelling…` (`NSSpellChecker` with atomic Undo replacement), `Edit > Toolbar…` customization, and `Edit > Presets > Preset Manager…`, `Migrate Presets`, and JSON `Export/Import Presets`. Verified in `Wave45WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1032) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1031 — Implement unified 16-tab Photato Settings window and persistent preference store

Added all 16 pending preference commands across `Photato > Settings…` (`Interface`, `Workspace`, `Tools`, `History`, `Export`, `Performance`, `Scratch Disks`, `Cursors`, `Transparency & Gamut`, `Units & Rulers`, `Guides, Grid & Slices`, `Plugins`, `Type`, `Enhanced Controls`, `AI Integrations`, and `Raw Defaults`) backed by persistent `PhotatoSettingsStore`, multi-tab `PhotatoSettingsView`, and `settings.configure` API. Verified in `Wave45WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1031) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1030 — Implement Image Analysis measurement scale, quantitative logging, Ruler/Count tools, and Scale Markers

Added all 6 pending `Image > Analysis` commands: `Set Measurement Scale` (Default/Custom), `Select Data Points`, `Record Measurements` (`Shift+Cmd+M` computing area, perimeter, gray stats, count, and integrated density into Measurement Log with CSV export), `Ruler Tool`, `Count Tool`, and `Place Scale Marker…`, plus `analysis.measure` and `analysis.scaleMarker` APIs. Verified in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1030) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1029 — Implement all 11 Video Layer frame, footage, restore, reload, and rasterize commands

Added all 11 pending Video Layer commands across sparse and sampled `VideoFrames`: `Insert Blank Frame`, `Duplicate Frame`, `Delete Frame`, `Replace Footage…`, `Interpret Footage…` (1–240 fps), `Show Altered Video`, `Restore Frame`, `Restore All Frames`, `Reload Frame`, and Video Layer `Rasterize` (`Layer > Video Layers > Rasterize` and `Layer > Rasterize > Video`), plus `video.frameOp` API. Verified with Undo/Redo in `Wave45CoreTests` and `Wave45WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1029) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1028 — Implement Type Work Path, Convert to Shape, Missing Font resolution, Lorem Ipsum, and Default Type Styles

Added 8 pending Typography commands: `Type > Create Work Path` and `Type > Convert to Shape` (CoreText `CTFontCreatePathForGlyph` outline extraction), `Update All Text Layers`, `Manage/Replace All Missing Fonts`, `Paste Lorem Ipsum`, and `Load/Save Default Type Styles`, plus 5 Photato `/v1` APIs. Verified with Undo/Redo in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1028) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1027 — Implement Type Anti-Alias modes, Font Preview Size, and Language Options

Added 15 pending Typography commands: all 7 `Type > Anti-Alias` modes wired onto `TextTypography.antialiasMode` (`type.antiAlias`), `Type > Font Preview Size` (`None` through `Huge`), and `Type > Language Options` (`Default Features`, `East Asian Features`, `Middle Eastern Features`, `Middle Eastern & South Asian Composer`). Verified in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1027) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1026 — Implement built-in Workspace presets, 9 floating utility panels, and Options/Tools toggles

Added 18 pending Workspace and Window Panel commands: built-in workspaces (`Photography`, `Painting`, `Graphic and Web`, `Motion`, `Pixel Art`), 9 floating utility panels (`Histogram`, `Info` (`F8`), `Navigator`, `Notes`, `Measurement Log`, `Character Styles`, `Paragraph Styles`, `Tool Presets`, `Modifier Keys`), and `Window > Options` / `Window > Tools` toggles plus `workspace.preset` and `window.panel` APIs. Verified in `Wave23WorkflowTests` and `SavedWorkspaceTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1026) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1025 — Implement Window Arrange multi-document layouts, New Window, and Match View

Added all 16 pending `Window > Arrange` commands: deterministic tiling and cascade layouts (`Tile All Vertically/Horizontally`, `2-up`, `3-up`, `4-up`, `6-up`, `Cascade`, `Tile`), `New Window`, and `Match Zoom`, `Match Location`, `Match Rotation`, and `Match All` across open documents, plus `window.arrange` and `window.matchView` APIs. Verified in `Wave23WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1025) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1024 — Implement Pixel Aspect Ratio, 32-bit Preview, Pattern/Pixel Art Preview, and Color Blindness Proofing

Added 15 pending View and Proofing commands: all 9 `Pixel Aspect Ratio` presets + Custom/Delete/Reset + `Pixel Aspect Ratio Correction`, `32-bit Preview Options…`, `Pattern Preview`, `Pixel Art Preview`, and linear-sRGB Viénot-Brettel `Protanopia` & `Deuteranopia` color-blindness soft proofing across contiguous and paged documents, plus 3 view APIs. Verified in `Wave23ImagingTests` and `Wave23WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1024) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)
