# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **1055** · The 10 most recent entries, newest first.

## 2026-12-09 — Step 1055 — Live Adobe Photoshop 27.2.0 >99% pixel-oracle calibration (48 / 59 cases at 100.000% exact)

Ran an independent 59-case live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle verification suite against newly implemented Phase 1 & Phase 2 kernels and rebuilt the core integer arithmetic in `LayerMatting.swift` and `Phase2CompositingEngine.swift` to match Photoshop's exact 8-bit and 15-bit working-grid formulas. Passing `>99%` exact all-channel agreement (both whole image and affected region) rose from **1 / 52** before calibration to **48 / 59 at literal 100.000% (`MAXERR = 0`)**: all 25 non-Normal/Dissolve Blend Modes (RGB8), split-feather Blend If (RGB8), Soft Drop Shadow across sizes 3/5/8/12 and Fill 0%/50%/100% (RGB8), Remove Black/White Matte (RGB8 & RGB16), Defringe (RGB8), Edit > Fade (RGB8 & RGB16), Legacy Brightness/Contrast (RGB8 & RGB16 negative), and Modern Contrast (RGB8). The remaining 11 open cases (6 RGB16 micro-step deltas, 2 Modern Brightness shoulder curves, and 3 Selected-Pixel Warp geometry cases) are documented transparently in `OUTPUT_PARITY_AUDIT.md`.

Added `Phase2PhotoshopOracleTests` anchoring exact Photoshop 27.2.0 pixel outputs in XCTest. The complete optimized Apple Silicon regression accounted for all **6,645** cases: **6,629 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Universal Build 1055 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta, and is published on both `development` and `main`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1055) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1055.md)

## 2026-12-09 — Step 1054 — Complete Phase 2: full 6,642-case regression sweep, Universal build 1054, and parity docs

Added `Phase2CoreTests` and `Phase2ImagingTests` verifying HDR RGB32/RGB16 preservation, all 8 native color modes, 300k × 300k paged streaming, soft Drop Shadows, unified 27-blend-mode + Knockout + Blend If compositing, Selected-Pixel Warp, and Camera Raw Detail/Lens Blur/Mask Graphs.

The complete optimized Apple Silicon regression accounted for all **6,642** cases: **6,626 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Universal Build 1054 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta, and is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 86%. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1054) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1053 — Implement Camera Raw Detail sharpening, Optical Lens Blur bokeh, and Compound Mask Graphs

Implemented `Phase2CameraRawEngine` delivering frequency-separated edge-masked Camera Raw Detail sharpening and luma/chroma noise reduction across RGB8/RGB16/RGB32/paged surfaces, depth-guided Optical Lens Blur across 5 aperture shapes (`5-Blade`, `6-Blade`, `7-Blade`, `8-Blade`, `Circular`) with unclamped linear HDR Bokeh Boost, and arbitrary `Add`/`Subtract`/`Intersect` Compound Mask Graph evaluation (`Linear Gradient`, `Radial Gradient`, `Luminance Range`, `Color Range`, `Depth Range`). Verified in `Phase2CoreTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1053) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1052 — Implement Selected-Pixel Nonlinear Warp and native multi-mode selected-pixel transforms

Implemented `Phase2SelectedPixelWarp` applying all 15 analytic `WarpStyle` presets and custom cubic Bézier grids exclusively to selected pixels via Newton inverse mapping, coherent selection-mask warping, hole fill, and linear RGB32 HDR preservation, plus projective selected-pixel transforms directly on native `CMYK`, `Lab`, and `Grayscale` rasters. Verified in `Phase2CoreTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1052) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1051 — Upgrade Layer Effects flattening and Create Layer for linear RGB32 HDR and multi-mode documents

Upgraded `LayerEffectsFlatten` (`prepareCreateStyleLayers` and `prepareFlattenAllEffects`) to preserve `colorEncoding == .linearRGB` and unclamped HDR values when materializing style layers and to reconcile `NativeModeRaster` planes on flattened multi-mode stacks. Verified in `Phase2ImagingTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1051) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1050 — Implement unified 27-blend-mode + Shallow/Deep Knockout + Blend If + combined mask compositor

Implemented `Phase2CompositingEngine` combining all 27 Photoshop `BlendMode`s, Shallow/Deep `LayerKnockout`, split-feather This Layer / Underlying Layer Blend If, independent Fill and Layer Opacity, Clipping masks, and combined pixel + vector masks in both sRGB and linear RGB32 HDR. Verified in `Phase2CoreTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1050) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1049 — Implement 3-pass Gaussian soft Drop Shadows with contours, reduced Fill, and combined masks

Implemented `Phase2LayerStyleEngine` with 3-pass separable Kovesi Gaussian blur, dilation spread, deterministic noise jitter, 6 Photoshop `SoftShadowContour` curves (`Linear`, `Cone`, `Gaussian`, `Half Round`, `Ring`, `Rolling Slope`), independent `fillOpacity` (0%–100%), `layerKnocksOutShadow`, and combined pixel + vector mask hiding across RGB8, RGB16, and linear RGB32. Verified in `Phase2CoreTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1049) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1048 — Implement multi-mode CMYK/Lab/Grayscale and HDR RGB32 Blend If evaluation

Implemented `Phase2CompositingEngine.evaluateNativeModeBlendIf` across native `CMYK`, `Lab`, and `Grayscale` component planes and extended RGB/HDR Blend If ramps (`blendIfFactor`, `evaluateBlendIf`) to operate cleanly in linear RGB32 tone space. Verified in `Phase2CoreTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1048) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1047 — Implement 300,000 × 300,000 paged/sparse tile streaming for Slices, Type Mask, and Measurement

Implemented `Phase2PagedEngine` (`activeTileWindows`, `cropPagedSurface`, `applyPagedSelectionMask`, `measureDocument`) streaming 300,000 × 300,000 sparse/paged surfaces tile-by-tile without dense allocation, and wired `ImageAnalysisEngine.measure` in `Wave5AnalysisFileEngine.swift` for paged, `f32`, and multi-mode documents. Verified in `Phase2CoreTests` and `Phase2ImagingTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1047) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)

## 2026-12-09 — Step 1046 — Implement native multi-mode pixel engines across all 8 Photoshop color modes

Implemented `Phase2ColorModeEngine` with exact native channel sampling across all 8 Photoshop color modes (`RGB`, `CMYK`, `Lab`, `Grayscale`, `Multichannel`, `Duotone`, `Indexed`, `Bitmap`), direct CMYK/Lab/Grayscale Perspective Crop rectification and History Brush painting (wired via `Phase1ImagingBridge.swift`), and Lab `L*`-only / CMYK-plate-aware AI Denoise and AI Sharpen. Verified in `Phase2CoreTests` and `Phase2ImagingTests`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1046) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1054.md)
