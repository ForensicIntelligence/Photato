# Photato build 1086 (Step 1086 — Metal GPU Compute Engine [19 Embedded MSL Shaders], Parallel Tile-Direct `Surface`, Zero-Copy Compositing, Parallel Layer Styles & Preview Coalescing — 40× to 114× 6 MP Speedups at Zero Parity Regression)

Build 1086 introduces Photato's native **Apple Metal GPU Compute Engine** (`MetalComputeEngine.swift`, 19 embedded MSL compute kernels with unified-memory `.storageModeShared` buffer pooling), **parallel tile-direct `Surface` pack/unpack and zero-copy `.u8`/`.u16` -> `.f32` promotion** (`Surface.swift`, `Clipboard.swift`, `Renderer.swift`), **parallel $O(1)$ sliding-window Layer Style box blurs** (`PhotoshopCalibratedLayerStyles.swift`), and **interactive draft preview coalescing + background Metal shader warmup** (`EditorStore.swift`). On a **6.0 MP (`3000 × 2000`) RGB8** document, core filters and adjustments jump by **39.6× to 114.2×** while preserving **100% bit-exact (`MAXERR = 0`) GPU-vs-CPU parity** on all integer/LUT/blur/mosaic kernels (`<= 1/255` on float-trig/linear-RGB kernels) and retaining **410 / 417 (`98.3%` raw / `410 / 415 = 98.8%` deterministic; `373 / 417` bit-exact)** live Photoshop `27.2.0` oracle parity. Optimized Apple Silicon Release verification passed **3,223** verbatim Core + Imaging + AI tests (**3,222 passed, 1 skipped, 0 failures**) plus `CanvasFeedbackTests`, `LiveAPIEndToEndValidationTests`, `Automation*`, and `Adobe*` with **0 failures and 0 crashes** (total catalog **6,701** tests, `+5` new `MetalComputeEngineTests`). GitHub's `main` and `development` branches both carry build 1086.

## Build 1086 Highlights

- **Native Metal GPU Compute Engine (`MetalComputeEngine.swift`):** Added a thread-safe, `Sendable` Apple Metal compute backend with 19 embedded MSL compute shaders compiled once with safe math (`mathMode = .safe`), unified-memory `MTLStorageMode.shared` pooled buffers (up to 6 buffers, `<= 256 MiB` each), automatic `32,768`-pixel GPU dispatch threshold, and a `forceGPUForTesting` toggle for deterministic GPU-vs-CPU parity tests:
  - **Bit-exact 3-channel RGB8 & two-stage 4,097-entry RGB16 LUTs (`lut_rgb8`, `lut_rgb16_4097`):** Levels, Curves, Color Balance, and Brightness/Contrast (with `skipZeroAlpha` transparent-pixel preservation and two-stage per-channel -> master RGB16 evaluation).
  - **Bit-exact Black & White (`bw_rgb8`) & Linear-RGB Vibrance (`vibrance_rgb8`)** with 4,097-entry `l2s` LUT and skin-tone protection.
  - **Bit-exact Integer Gaussian Blur (`pad_u8_to_i32`, `box_h_i32`, `box_v_i32_div`, `fir_h_i32`, `fir_v_i32`, `i32_to_u8`) + Fused Unsharp Mask (`unsharp_combine_u8`) & High Pass (`highpass_combine_u8`)** matching Photoshop's exact descending odd-box schedule (`r > 2.0`) and symmetric FIR (`r <= 2.0`).
  - **3-Pass Angled Motion Blur (`motion_blur_box_h_i32`, `motion_blur_v_shear_i32`)**, **Edge-Preserving Surface Blur (`surface_blur_u8`)**, **Mosaic (`mosaic_u8`)**, and **Geometric Distorts (`twirl_u8`, `spherize_u8`, `pinch_u8`)** with exact 64-bit integer cross-multiplied radial bin indexing (`long`) and a CPU-precomputed 128-entry `Double` trig LUT for Twirl.
- **Parallel Tile-Direct `Surface`, Zero-Copy Compositing & Display Path (`Surface.swift`, `Clipboard.swift`, `Renderer.swift`):** Added `packRGBA8Parallel`, `fromPackedRGBA8Parallel` (with automatic `opaqueProof` tracking), `packRGBA16WorkingParallel`, `fromPackedRGBA16WorkingParallel`, `parallelMapPixels`, `convertedToFloatZeroCopy()`, parallel `.u8` `packedRGBA`, and a zero-copy single-layer opaque `.u8` composite fast path in `Renderer.swift`.
- **Parallel Layer Styles & Interactive Preview Coalescing (`PhotoshopCalibratedLayerStyles.swift`, `EditorStore.swift`):** Replaced single-threaded $O(W \cdot H \cdot \text{size})$ Layer Style box blurs with `DispatchQueue.concurrentPerform` + exact $O(1)$ integer sliding-window sums and parallel pixel pack/unpack (`DropShadow + Bevel` 6 MP `1,668.9 ms -> 896.2 ms`). Added 45 ms latest-only interactive draft preview coalescing on canvases `>= 262,144` px and background Metal shader warmup at editor startup.
- **6.0 MP (`3000 × 2000` RGB8) Release Benchmark Speedups (Build 1085 CPU -> Build 1086 Metal GPU):**
  - Unsharp Mask (`r=4`): `936.5 ms -> 8.2 ms` (**114.2×**)
  - High Pass (`r=12`): `894.6 ms -> 8.8 ms` (**101.7×**)
  - Vibrance: `501.1 ms -> 5.0 ms` (**100.2×**)
  - Twirl (`180°`): `432.1 ms -> 4.9 ms` (**88.2×**)
  - Brightness / Contrast: `407.4 ms -> 5.6 ms` (**72.8×**)
  - Motion Blur (`d=40`): `1,596.7 ms -> 26.7 ms` (**59.8×**)
  - Gaussian Blur (`r=15`): `974.5 ms -> 19.3 ms` (**50.5×**)
  - `Renderer.composite`: `156.9 ms -> 3.5 ms` (**44.8×**)
  - Black & White: `206.5 ms -> 4.8 ms` (**43.0×**)
  - Hue / Saturation: `244.2 ms -> 5.8 ms` (**42.1×**)
  - Color Balance: `178.4 ms -> 4.5 ms` (**39.6×**)
  - `ColorManagement.displayImage`: `39.9 ms -> 3.4 ms` (**11.7×**)

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,237,402` bytes / `99.41 MiB`, strictly below GitHub's `100 MiB` limit with `-Xlinker -dead_strip` + `strip`, SHA-256 `df02693183771bec0e6c867bae19c9704354de8f7a7a2f6765c7c903b20a2729`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`143,500,416` bytes, SHA-256 `9c73bfb4871da9f2135f39fcf1739caa4ac0cea0dfe1f6c285c77910b7f42e3a`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,939` bytes, SHA-256 `409afd87bc9262c2b391a892d6781ee9638f14eebfc68a25c91bcd0181246057`)
  - Intel under Rosetta (`x86_64`): passed (`173,232` bytes, SHA-256 `f821f6f1d6ace1329091d42f3969e7873f5f8eb90d596e22d115a022d1375a23`)

## Qualification boundaries

- **Regression:** 3,223 verbatim Core + Imaging + AI Release tests (`1,608` `PhotoCraftCoreTests` + `1,615` `PhotoCraftImagingTests`/`PhotoCraftAITests`: **3,222 passed, 1 skipped, 0 failures**) plus `CanvasFeedbackTests`, `LiveAPIEndToEndValidationTests`, `Automation*`, and `Adobe*` all passing with **0 failures and 0 crashes** (`+5` new `MetalComputeEngineTests` covering all 19 Metal kernels; full catalog **6,701** tests).
- **Live Photoshop `27.2.0` oracle coverage (417 total captures across Waves 1–13):** **410 / 417 (`98.3%`) >= `99.0%` exact** (**410 / 415 = `98.8%` of the deterministic ceiling**, **373 / 417 = `89.4%` literal `100.000%` bit-exact**, **411 / 417 = `98.6%` at `100.000% <= 1` step**).
- **Tracked remaining deterministic `< 99.0%` holdouts (5 total across 417 captures):** `oil_paint_rgb8`, `drop_shadow_soft5_d4_rgb16`, `satin_mult50_inv_rgb16`, `color_halftone_r4_rgb8`, and `smart_blur_r3_t25_rgb8`, plus the 2 non-deterministic `Good`-quality Radial Blur captures; physical Intel hardware execution, macOS 14 runtime execution, and live Adobe Firefly Services cloud credentials remain open.
