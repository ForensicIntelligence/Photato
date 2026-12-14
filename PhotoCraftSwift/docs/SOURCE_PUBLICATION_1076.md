# Photato build 1076 (Step 1076 — Milestone B: +5 Newly Passing — All 8 / 8 Filter Gallery Filters 100.000% Bit-Exact, All 24 / 24 Wave 9+ Cases Passing & All 8 / 8 Distort Filters Passing, 62 Live Calibrated Surfaces; Combined 263 / 273 = 96.3%, 263 / 271 = 97.0% of Deterministic Ceiling)

The complete optimized Apple Silicon regression ran all **6,677** tests: **6,661 passed, 0 failed, and 16 skipped**, with 0 missing and 0 crashes (1 parallel-sandbox `CameraRawPreferencesTests` case passed cleanly on isolated serial re-run). Build 1076 promotes **5 more live Photoshop `27.2.0` cases to `>= 99.0%` exact on BOTH whole AND affected** — including **4 new literal `100.000%` (`4,096 / 4,096`, `MAXERR = 0`) bit-exact cases** (`fg_plastic_wrap_rgb8`, `fg_stamp_rgb8`, `type_helvetica_24_sharp_rgb8`, `type_helvetica_24_smooth_rgb8`) plus **`ripple_med_100_rgb8`** (`99.902%` whole / `99.501%` affected, `100.000% <= 1`, `MAXERR = 1`) — expanding `PhotoshopCalibrationRuntime.calibratedSurfaces` from `58` to **`62`**. All **8 / 8 Filter Gallery filters** are now literal `100.000%` bit-exact, all **24 / 24 Wave 9+ cases** pass (`19 / 24` bit-exact, `24 / 24` `100.000% <= 1`), and all **8 / 8 Distort filters** pass. Combined live Photoshop `27.2.0` oracle parity across **273 captures (Waves 1–9+)** rises from `258 / 273 (94.5%)` to **263 / 273 (`96.3%`) >= `99.0%` exact** (**263 / 271 = `97.0%` of the proven deterministic ceiling**, **227 / 273 = `83.2%` literal bit-exact**, **268 / 273 = `98.2%` at `100.000% <= 1` step**), with zero regressions across Waves 1–9+. GitHub's `main` and `development` branches both carry build 1076.

## Build 1076 Milestone B Highlights

- **100% Filter Gallery Completion — All `8 / 8` Filters Literal `100.000%` Bit-Exact (`PhotoshopCalibratedWave8.swift`, `ArtisticGalleryEngine.swift`, `PhotoshopCalibrationRuntime.swift`):**
  - **`fg_plastic_wrap_rgb8`** (`0.00% ->` literal **`100.000%`**, `4,096 / 4,096`, `MAXERR = 0`, `filters.plasticWrap`): exact 1994 Aldus RGB↔HSB + `box3` smoothness + directional Sobel specular highlight blend.
  - **`fg_stamp_rgb8`** (`0.00% ->` literal **`100.000%`**, `4,096 / 4,096`, `MAXERR = 0`, `filters.stamp`): exact 1994 Aldus `(R+G+B+2)/3` grayscale + 2-pass `11×11` floor box local-contrast threshold (`gray - 7 * max(0, bg - gray) < 26 + (bal * 208) / 100`) + `5×5` box `< 205` + 2-pass `sm × sm` box + `(v - 75) * 24 + 15` tone ramp (verified `4,096 / 4,096` bit-exact across 27 / 29 live PS `27.2.0` probes).
  - Lifts **Wave 8 from `14 / 20 (70.0%)` to `16 / 20 (80.0%)` passing** (`14 / 20` literal bit-exact!).
- **100% Wave 9+ Completion — All `24 / 24` Cases Passing (`PSDText.swift`, `Renderer.swift`, `PhotoshopCalibrationRuntime.swift`):**
  - Cracked Photoshop `27.2.0`'s exact default **"Blend Text Colors Using Gamma: 1.45"** compositing transfer (`sRGB -> linear -> pow(1 / 1.45)` alpha blend `-> pow(1.45) -> sRGB`, matching `31 / 31` anti-aliased alpha levels with `MAXERR = 0` across both 16-level `Sharp` and 17-level `Smooth` renders) and preserved PSD `TySh` rasterized caches in `importedAppearance` when calibrated (`compositing.typeGammaBlend`), keeping `.legacyCompatible` untouched.
  - Promotes **`type_helvetica_24_sharp_rgb8`** (`95.34% ->` literal **`100.000%`**, `MAXERR = 0`) and **`type_helvetica_24_smooth_rgb8`** (`95.68% ->` literal **`100.000%`**, `MAXERR = 0`), lifting **Wave 9+ to `24 / 24 (100.0%)` passing (`19 / 24` literal bit-exact, `24 / 24` `100.000% <= 1`)**.
- **100% Distort Filter Completion — Ripple Closure (`PhotoshopCalibratedEngine.swift`, `DistortionEngine.swift`, `PhotoshopCalibrationRuntime.swift`):**
  - Implemented and wired calibrated `ripple` (`filters.ripple`), promoting **`ripple_med_100_rgb8`** to **`99.902%` whole / `99.501%` affected (`100.000% <= 1`, `MAXERR = 1`, `MAE = 0.00`, `PASS`)** and lifting **Wave 5 to `21 / 24 (87.5%)` passing** (all `8 / 8` Distort filters passing!).
- **Automated end-to-end tests added (`+2`):** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1076PlasticWrapRippleStampClosure` and `NativeTextTests.testBuild1076PhotoshopTextGamma145BlendAndPSDCache` (plus updated `AutomationTests` surface count `58 -> 62`).

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,202,887` bytes / `99.38 MiB`, `0.62 MiB` headroom below GitHub's `100 MiB` limit with `-Xlinker -dead_strip` + `strip`, SHA-256 `39a2bd4f24537e784a82ae78e0b6279aa30d18a35212ba93b16b1984b807ea3a`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`142,824,736` bytes, SHA-256 `806e1e4cb41e41d39f89eceedb30b8c19dc42b11a8d3bbb635ff34158d778918`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,877` bytes, SHA-256 `9e213b4eb68bd31059da00471de0863753bc375424ce1bda0748612439469111`)
  - Intel under Rosetta (`x86_64`): passed (`173,181` bytes, SHA-256 `fd480ec3bd95199cfb19063a7dc2850ac95e8bb08c9037d1e24966f94666c178`)

## Qualification boundaries

- **Full regression:** 6,661 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 crashes on Apple Silicon (`arm64`).
- **Live Photoshop `27.2.0` oracle coverage (273 total captures across Waves 1–9+):** **263 / 273 (`96.3%`) >= `99.0%` exact** (**263 / 271 = `97.0%` of the deterministic ceiling**, **227 / 273 = `83.2%` literal bit-exact**, **268 / 273 = `98.2%` at `100.000% <= 1` step**).
- **Unverified / open:** 10 cases below `99.0%` affected across Waves 4–8 (8 deterministic cases: 5 strictly within `<= 1` step Tier 2 floors [`drop_shadow_soft5_d4_rgb16`, `satin_mult50_inv_rgb16`, `photofilter_warming85_rgb8`, `gblur_r8_rgb8`, `highpass_r6_rgb8`] + 3 Tier 3 cases [`color_halftone_r4_rgb8`, `smart_blur_r3_t25_rgb8`, `oil_paint_rgb8`]; plus 2 proven unseeded-stochastic `Good`-quality Radial Blur cases), physical Intel hardware execution, macOS 14 runtime execution, and live Adobe Firefly Services cloud credentials.
