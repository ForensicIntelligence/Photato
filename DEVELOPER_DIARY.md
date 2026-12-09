# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **1042** · The 10 most recent entries, newest first.

## 2026-12-09 — Step 1042 — Complete Phase 1: remaining Settings tabs, Window/View/Help commands, MENU_PARITY sync (718/732), and Universal build 1042

Completed the final Phase 1 desktop menu commands: the remaining 4 `Photato > Settings…` tabs (`Notifications`, `Image Processing`, `Technology Previews`, `Product Improvement`), `View > Actual Size`, `Plugins > Plugins Panel`, `Window > Canvas HUD`, `Comments`, `Materials`, `Version History`, `Application Frame`, `Contextual Task Bar`, and `Help > What's New…`, `System Info…`, and `GPU Compatibility…` (live Metal GPU/VRAM inspection). Synchronized `MENU_PARITY.csv` directly from `PhotoshopMenuTests` (**718 / 732** live desktop menu commands — **100%** of local commands, leaving only 14 Adobe-cloud/account-only placeholders).

The complete optimized Apple Silicon regression accounted for all **6,632** cases: **6,616 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Universal Build 1042 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta, and is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 80%. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1042) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1041 — Implement Local AI Denoise, AI Sharpen, 6 Neural Filters, DICOM loader, and PDF Presentation exporter

Added `Filter > AI Denoise…` (edge-preserving multi-scale bilateral luma/chroma denoising), `Filter > AI Sharpen…` (halo-suppressed adaptive deconvolution sharpening), `Filter > Neural Filters…` (6 local modes: Skin Smoothing, Colorize, Super Zoom 2×, Style Transfer, Depth Blur, JPEG Artifacts Removal), `File > Scripts > Load Multiple DICOM Files…` (`DICOMParser` Part 10 8/16-bit grayscale & RGB loader), `File > Automate > PDF Presentation…` (`PDFPresentationExporter` multi-page CoreGraphics PDF writer), `File > Open as Smart Object…`, and `File > Import from iPhone or iPad`. Verified in `Phase1CoreTests`, `Phase1ImagingTests`, and `Phase1WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1041) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1040 — Implement remaining OpenType tags, Dynamic Text presets, Match Font, and Type Language Options

Added all 7 remaining `Type > OpenType` tags (`jalt`, `jp78`, `expt`, `trad`, `palt`, `hkna`, `ital`), all 4 `Type > Convert to Dynamic Text` modes (`Block`, `Circle`, `Arch`, `Bow` wired to `TextGeometry.Mode`), `Type > Match Font…` (`FontMatcherEngine` ranking installed macOS fonts from selection geometry), and all 12 `Type > Language Options` CJK/Middle-Eastern toggles and Arabic/Hindi/Farsi numeral transformations. Verified in `Phase1CoreTests`, `Phase1ImagingTests`, and `Phase1WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1040) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1039 — Implement Layer Copy CSS/SVG, Rasterize Type/Smart Object/Layer Style, PDF Presets, and OpenColorIO Settings

Added `Layer > Copy CSS` and `Layer > Copy SVG` (`LayerExportMarkupEngine`), bound `Layer > Smart Objects > Rasterize`, `Layer > Rasterize > Type`, `Layer > Rasterize > Layer Style`, `Generative`, and `3D`, and implemented `Edit > Paste Special > Paste without Formatting`, `Edit > Transform > Convert warp anchor point`, `Toggle Guides`, `Edit > Adobe PDF Presets…` (`PDFPresetsStore`), `Edit > Remote Connections…`, and `Edit > OpenColorIO Settings…`. Verified in `Phase1CoreTests` and `Phase1WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1039) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1038 — Implement Type Mask and Rotate View interactive tools — 65 / 65 toolbar tools native

Completed the final 2 unported toolbar tools in `WorkspaceCatalog.swift`: **Type Mask** (`TypeMaskRasterizer`, horizontal and vertical CoreText antialiased glyph selection mask with Quick-Mask canvas preview and `SelectionMode` combining) and **Rotate View** (`ViewRotationMath`, non-destructive viewport rotation with 15° Shift snap and compass rose HUD). All **65 / 65** Photoshop toolbar tools now have native `EditorTool` implementations (`0` unported). Verified in `Phase1ImagingTests`, `Phase1WorkflowTests`, and `WorkspaceTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1038) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1037 — Implement History Brush and Art History Brush tools with History Panel source selection

Added interactive **History Brush** (`Y`) and **Art History Brush** (`Y`) tools backed by `HistoryBrushEngine` and `Phase1DocumentImaging`, painting and rendering 8 deterministic artistic dab styles (`Tight/Loose Short/Medium/Long`, `Dab`, `Tight/Loose Curl`) sampled directly from any selectable history snapshot in `HistoryPanel`. Verified with selection masks and Undo/Redo in `Phase1CoreTests` and `Phase1WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1037) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1036 — Implement Color Sampler, Ruler, and multi-group Count interactive canvas tools

Added interactive **Color Sampler** (`I`, up to 10 numbered `#1`–`#10` canvas pins with Point/3×3/5×5/11×11 RGB/CMYK/Lab/HSB/Hex readouts), **Ruler** (`I`, live drag distance/angle/dx/dy, Option-drag protractor arm, and one-click Straighten Layer via `ArbitraryCanvasRotation`), and multi-group **Count** (`I`, numbered markers with group switcher, Option-click delete/renumber, and Measurement Log sync). Verified in `Phase1CoreTests` and `Phase1WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1036) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1035 — Implement interactive Slice tool and PNG slice asset exporter

Added the interactive **Slice** tool (`C`) with canvas drag-to-create, hit-test selection, `Divide` into `rows × columns` grids, delete/lock/clear controls, and `SliceAssetExporter` exporting every `DocumentSlice` region to individual PNG files. Verified in `Phase1CoreTests`, `Phase1ImagingTests`, and `Phase1WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1035) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1034 — Implement interactive Perspective Crop tool with exact 3x3 homography rectification

Added the interactive **Perspective Crop** tool (`C`) backed by `PerspectiveCropQuad` and `PerspectiveCropEngine` (exact 3×3 projective homography solver with partial pivoting and premultiplied bilinear inverse-mapping rectification), 3×3 perspective grid canvas overlay, draggable corner handles, and W/H/Resolution Options Bar. Verified in `Phase1CoreTests` and `Phase1WorkflowTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1034) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1042.md)

## 2026-12-09 — Step 1033 — Implement File Automate, Save for Web, Generate Image Assets, Import Notes/Device, and Scripts Browse — 0 pending commands

Completed the final 8 pending Photoshop 2026 commands, clearing all 163 remaining pending items in `COMMAND_PARITY.csv` (**657 partial, 0 pending out of 657 commands**) and reaching **349** Photato `/v1` Automation API commands. Added `File > Automate > Create Droplet…`, `Conditional Mode Change…`, `Lens Correction…`, `File > Export > Save for Web…` (`Alt+Shift+Cmd+S`), `ImageAssetsGenerator` (`generate.imageAssets`), `File > Import > Notes…` (`notes.import`), `Images from Device…`, and `File > Scripts > Browse…`.

The complete optimized Apple Silicon regression accounted for all **6,615** cases: **6,599 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. The Universal build 1033 archive (`arm64` + `x86_64`, macOS 14.0 minimum, 98.44 MiB) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta. Build 1033 is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 75%. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1033) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)
