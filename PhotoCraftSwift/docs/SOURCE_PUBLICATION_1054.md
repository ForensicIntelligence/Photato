# Photato build 1054 (Steps 1043–1054 — Phase 2 Complete)

The complete optimized Apple Silicon regression ran all **6,642** tests: **6,626 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions (685.8s). Builds 1043 through 1054 complete **Phase 2 (Depth, Color-Mode, Paged & Compositing Breadth)**: full RGB16 and unclamped linear RGB32 (HDR) preservation across matting/tools/AI filters/styles, native CMYK/Lab/Grayscale/Multichannel/Duotone/Indexed/Bitmap multi-mode pixel engines, 300,000 × 300,000 paged/sparse tile streaming, 3-pass Gaussian soft Drop Shadows with contours & reduced Fill, unified 27-blend-mode + Shallow/Deep Knockout + Blend If + combined pixel/vector mask compositing, Selected-Pixel Nonlinear Warp + CMYK/Lab/Grayscale selected-pixel transforms, and Camera Raw Detail edge-masked sharpening, Optical Lens Blur bokeh, and Compound Mask Graph evaluation. GitHub's `main` and `development` branches both carry build 1054. Estimated Photoshop 2026 desktop workflow parity is 86%.

## Implemented Phase 2 milestones (Steps 1043–1054)

- **Step 1043:** HDR-preserving RGB16 & linear RGB32 (unclamped `> 1.0` / `< 0.0`) and 300k × 300k paged/sparse tile-window upgrades across `LayerMatting` (`Remove Black/White Matte`, `Defringe`, `Color Decontaminate`, `Trap`, `Fade`, destructive `Brightness/Contrast`).
- **Step 1044:** Linear RGB32 HDR & bicubic/bilinear upgrades for `PerspectiveCropEngine`, `HistoryBrushEngine`, and `LocalAIFilterEngine` (`AI Denoise`, `AI Sharpen`) with tone-mapped bilateral guidance and paged tile iteration.
- **Step 1045:** `ColorSampleReadout` 16-bit (`0...32768`) + unclamped 32-bit float HDR readouts and multi-mode / paged `ImageAnalysisEngine.measure` streaming.
- **Step 1046:** `Phase2ColorModeEngine` supporting exact native channel sampling across all 8 Photoshop color modes (`RGB`, `CMYK`, `Lab`, `Grayscale`, `Multichannel`, `Duotone`, `Indexed`, `Bitmap`), direct CMYK/Lab/Grayscale Perspective Crop rectification, native History Brush restoration, and Lab `L*`-only / CMYK-plate-aware AI Denoise & AI Sharpen.
- **Step 1047:** `Phase2PagedEngine` enabling 300,000 × 300,000 paged/sparse tile streaming for slice cropping, sparse selection/Type Mask combining, and quantitative document measurement without dense allocation.
- **Step 1048:** Multi-mode Blend If evaluation across CMYK/Lab/Grayscale component arrays plus HDR RGB32 tone-domain Blend If ramps.
- **Step 1049:** `Phase2LayerStyleEngine` 3-pass separable Gaussian soft Drop Shadow renderer with 6 Photoshop contour curves (`Linear`, `Cone`, `Gaussian`, `Half Round`, `Ring`, `Rolling Slope`), dilation spread, noise jitter, independent `fillOpacity` (0%–100%), `layerKnocksOutShadow`, and combined pixel+vector masks (`maskHidesEffects` / `vectorMaskHidesEffects`) in RGB8, RGB16, and linear RGB32.
- **Step 1050:** `Phase2CompositingEngine` unified 27-`BlendMode` + Shallow/Deep Knockout + split-feather Blend If + Fill/Layer Opacity + Clipping + combined mask compositor across sRGB and linear RGB32 HDR.
- **Step 1051:** Upgraded `LayerEffectsFlatten` (`Flatten All Layer Effects` & `Create Layer`) for linear RGB32 HDR preservation and `NativeModeRaster` reconciliation.
- **Step 1052:** `Phase2SelectedPixelWarp` applying all 15 analytic `WarpStyle` presets and custom cubic Bézier grids exclusively to selected pixels (coherent selection-mask warp, hole fill, linear RGB32 HDR) plus native CMYK/Lab/Grayscale selected-pixel projective transforms.
- **Step 1053:** `Phase2CameraRawEngine` delivering frequency-separated edge-masked Camera Raw Detail sharpening & noise reduction, depth-guided Optical Lens Blur (5 bokeh aperture shapes + linear HDR Bokeh Boost), and arbitrary `Add`/`Subtract`/`Intersect` Compound Camera Raw Mask Graph evaluation.
- **Step 1054:** `Phase2CoreTests` & `Phase2ImagingTests`, full release regression sweep (`6,626 / 6,642` passed, `0` failed), Universal Build 1054 (`arm64` + `x86_64`), and publication to `development` and `main`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,912,100` bytes, SHA-256 `12488b0cba263f395cfe79da52a5a8d67518de9320816dc1bfcd88e16079702f`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`145,952,400` bytes, SHA-256 `260e76237d3d2b1a99972d0997f6388e0051b9ae4af2a4d9e80030cf19baac7a`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (SHA-256 `a21203d8933206baf99619144421c77a7a4a6c9845070fca2b5ea682d019daaf`)
  - Intel under Rosetta (`x86_64`): passed (SHA-256 `7d0370ccde9abeeb30dd71a4d4ff32087e6583716123a6bbe51bde01c96174d9`)

## Qualification boundaries

- **Full regression:** 6,626 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 interruptions on Apple Silicon (`arm64`).
- **Unverified on this host:** physical Intel hardware execution, macOS 14 runtime execution (built with `minos 14.0` on macOS 26/27 SDK), the 16 skipped optional-model/corpus cases, and live Photoshop 2026 >99% pixel-oracle comparison across newly added Phase 2 engines.
