# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **1057** · The 10 most recent entries, newest first.

## 2026-12-09 — Step 1057 — Dual Photato /v1 and Adobe Photoshop API v2 Web Studios (natively served + standalone)

Added a zero-dependency dual web studio showcase under `web-studio/` and embedded all pages directly into Photato’s built-in same-origin HTTP server (`AutomationBrowser.swift`):

- **Comparison Hub (`/` and `/index.html`):** Explains and demonstrates the architectural distinction between Photato’s stateful live `/v1` document API (suitable for real-time interactive Photoshop-on-the-web editing) and Adobe’s stateless asynchronous `/v2/*` batch-job API (`POST` -> `HTTP 202` -> `/v2/status/{jobId}`).
- **Photato Native `/v1` Web Studio (`/photato-api-studio.html`, `/photato`):** Interactive Photoshop-style dark workspace with pointer tools (`Move`, `Rect/Ellipse Marquee` with marching ants, `Brush`, `Eraser`, `Fill`, `Type`, `Eyedropper`), live Layers panel (thumbnails, visibility, opacity, blend modes, Drop Shadow, Remove BG, Flatten), Build 1056–calibrated Modern Brightness/Contrast, Exposure/Saturation, filters, matting, Edit > Fade, shared Undo/Redo, and a live `/v1` Wire Inspector with copyable `curl` commands. Works immediately in Sandbox Mode and auto-detects `location.origin` when served from Photato.
- **Adobe Photoshop API v2 Studio (`/adobe-api-studio.html`, `/adobe`):** Covers all 6 published v2 job routes (`/v2/create-composite`, `/v2/execute-actions`, `/v2/edit`, `/v2/remove-background`, `/v2/generate-manifest`, `/v2/create-artboard`) with visual builders, editable JSON payloads, Before/After split preview, `/v2/status/{jobId}` job queue timeline, and target switching between the Job Simulator, Photato’s local v2 adapter, and Adobe Firefly Services Cloud (`image.adobe.io`). Includes `web-studio/serve.py` for CORS-free local proxying when running standalone.

Added `AutomationTests.testSameOriginWebStudiosServeWithoutLeakingToken` verifying HTTP 200 delivery and zero bearer-token leakage across all 7 studio routes. The full optimized Apple Silicon regression accounted for all **6,650** cases: **6,634 passed, 0 failed, 16 skipped, 0 missing** (1 AppKit batch interrupted during `RecoverySourceTests` and passed 27/27 on isolated retry). Universal Build 1057 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signing and offscreen workspace launches on both architectures and is published on `development` and `main`. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1057) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1057.md)

## 2026-12-09 — Step 1056 — Expanded live Photoshop 27.2.0 pixel-oracle calibration (82 / 97 cases at 100.000% exact)

Closed 4 more of the original 11 open RGB8/RGB16 Photoshop `27.2.0` oracle cases to literal **100.000% (`MAXERR = 0`)** (lifting the original 59-case suite from `48 / 59` to **52 / 59 at 100.000%**) and expanded live Photoshop `27.2.0` verification to **38 new multi-mode and HDR32 cases**, bringing the combined total to **82 / 97 cases at literal 100.000% exact**:

- **Closed RGB8/RGB16 cases (`LayerMatting.swift` & `Phase2WarpAndCameraRawEngine.swift`):** Implemented Photoshop's `4,097`-entry 15-bit LUT with linear interpolation (`bc_legacy_pos_rgb16` -> `100.000%`), convex-corner 8-bit boundary quantization for 16-bit Defringe (`defringe_w1/w2_rgb16` -> `100.000%`), and the reverse-engineered Adobe CS3–2026 Modern Brightness cubic-Hermite highlight shoulder (`bc_modern_pos_rgb8` -> `100.000%`, verified across 23/23 live Photoshop captures; `bc_modern_pos_rgb16` hits `255 / 256` unique levels / `98.438%` pixel exact / `100.000%` within 1 15-bit step `2/65535`). Extracted Photoshop's exact 8-point ruled-cubic Bézier warp envelopes (`warp_flag_rgb8` `51.9% -> 94.85%`, `warp_bulge_rgb8` `51.6% -> 79.32%`, `warp_arc_rgb8` `35.2% -> 55.69%`).
- **Expanded 38-case HDR32 & Native Color-Mode oracle (`Phase2CompositingEngine.swift` & `Phase2ColorModeAndPagedEngine.swift`):** **30 / 38 at literal 100.000% exact** — **10 / 10** HDR32 (all 8 valid 32-bit float blend modes within `1.19e-7` using Photoshop's byte-quantized opacity + unclamped Black/White Matte with `> 2.3` HDR values within `7.63e-6`), **8 / 10** Native CMYK8/16 (6/6 blends in inverted reflectance domain + 2/2 Modern B/C), **8 / 10** Native Lab8/16 (6/6 blends using `.overlay` on `a*`/`b*` chroma planes for Multiply/Screen + 2/2 `L*`-only Modern B/C), and **4 / 6** Native Grayscale8/16 (Modern B/C + Fade Normal 50%). All 15 remaining `<99%` cases are documented transparently in `OUTPUT_PARITY_AUDIT.md`.

Expanded `Phase2PhotoshopOracleTests` to 7 tests covering Modern B/C, Legacy `4,097`-LUT, Defringe RGB16 corner quantization, HDR32 unclamped blends/matting, and Native CMYK/Lab/Grayscale blends & Modern B/C. The full optimized Apple Silicon regression accounted for all **6,649** cases: **6,633 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. Universal Build 1056 (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta, and is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 87%. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1056) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1056.md)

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
