# Photato build 1072 (Step 1072 — Near-Exact Precision Closure Across Waves 4, 6, 6b, 8 & 9+: 4 Newly Passing >= 99.0% Both Including 2 New Bit-Exact Cases, 17 / 17 Within <= 1 Step, Combined 241 / 273 = 88.3%)

The complete optimized Apple Silicon regression ran all **6,672** tests: **6,656 passed, 0 failed, and 16 skipped**, with 0 missing and 0 crashes (all 7 isolated/AppKit-contention serial checks including the new `testBuild1072NearExactClosureParity` passed 7/7 cleanly). Build 1072 systematically closes and hardens all **17 tracked near-exact cases** across Waves 4, 6, 6b, 8, and Wave 9+ Angle Gradient against live Adobe Photoshop `27.2.0` diagnostic probes: **4 cases promoted to `>= 99.0%` exact on BOTH whole AND affected** (**2 new literal `100.000%` bit-exact `MAXERR = 0` cases**: `outer_glow_precise_s6_rgb8` and `auto_color_rgb8`; plus `grad_overlay_angle_rgb8` at `99.976%` whole / `99.861%` affected and `gradfill_angle_rgb8` at `99.512%` whole / `99.512%` affected, lifting Wave 9+ to **20 / 24 = `83.3%`**), **both Chisel Bevel cases (`bevel_inner_chiselhard_s5_rgb8` & `bevel_inner_chiselsoft_s5_rgb8`) lifted from `75.8%` (`MAXERR = 10/9`) to `99.71% / 97.71%` & `99.68% / 97.52%` (`MAXERR = 1`)**, `outer_glow_soft6_scr75_rgb16` lifted from `81.53%` to `99.658%` whole / `97.863%` affected, and **all 17 / 17 tracked near-exact cases now `100.000% <= 1` step (`0` remaining `MAXERR > 1` cases)**. Combined live Photoshop `27.2.0` oracle parity across **273 captures (Waves 1–9+)** rises to **241 / 273 (`88.3%`) >= `99.0%` exact** (**217 / 273 = `79.5%` literal bit-exact**, **254 / 273 = `93.0%` at `100.000% <= 1` step**). GitHub's `main` and `development` branches both carry build 1072.

## Build 1072 Near-Exact Precision Closure Highlights

- **Angle Gradient 512-Entry Octant `atan` LUT (`GradientGeometry.swift`, `PhotoshopCalibratedLayerStyles.swift`):**
  - Reverse-engineered Photoshop `27.2.0`'s exact 512-entry octant `atan` lookup table (`lut[k] = round(atan(k / 512.0) * 651.0)` with `ay <= ax`, verified `4,096 / 4,096` bit-exact on a 16-bit angle probe) into `GradientField.psAtan2Index4096(dy:dx:)` and wired both Angle Gradient Fill layers and Angle Gradient Overlay styles.
  - Promoted **`grad_overlay_angle_rgb8`** (`99.536% / 97.361%` -> **`99.976%` whole / `99.861%` affected**, `4,095 / 4,096`, `PASS`; Wave 6 now `23 / 24 = 95.8%`) and **`gradfill_angle_rgb8`** (`95.996%` -> **`99.512%` whole / `99.512%` affected**, `PASS`; Wave 9+ now `20 / 24 = 83.3%`).
- **Precise Outer Glow 16.16 Knight-Move Chamfer & Half-Scale `Range` (`PhotoshopCalibratedLayerStyles.swift`):**
  - Added `lsChamfer16` (`(65536, 92682, 146543)` 16.16 fixed-point knight-move chamfer distance) and Photoshop's exact half-scale Precise Glow `Range` transfer `(span - dout) * 255 * 255 / (2 * rangeByte * span)` for both RGB8 and RGB16.
  - Promoted **`outer_glow_precise_s6_rgb8`** from `97.681%` whole / `87.913%` affected -> literal **`100.000%` (`4,096 / 4,096`, `MAXERR = 0` BIT-EXACT)**, also verified `4,096 / 4,096` across `size = 4, 5, 6` and `range = 50%, 100%` live PS probes.
- **Auto Color 2-Step Integer Levels + `0.01`-Quantized Neutral-Midtone Gamma (`PhotoshopCalibratedWave8.swift`):**
  - Calibrated `PhotoshopCalibratedEngine.autoColor` to round `inWhite` to Photoshop's integer Levels endpoint (`round(iw)`) and quantize Snap Neutral Midtones `gamma` to `0.01` applied as a 2-step 8-bit Levels LUT.
  - Promoted **`auto_color_rgb8`** from `46.875%` -> literal **`100.000%` (`4,096 / 4,096`, `MAXERR = 0` BIT-EXACT)** (Wave 8 now `7 / 20 = 35.0%`).
- **Bevel & Emboss Chisel Signed Exterior Height & Two-Step Opacity Compositing + RGB16 Soft Outer Glow (`PhotoshopCalibratedLayerStyles.swift`):**
  - Replaced 8.8 chamfer with `lsChamfer16` and exact signed exterior height `h = 1 - dout / 65536` for Chisel Hard & Chisel Soft Bevels, eliminating all 3 outer 90° corner defects (`MAXERR 10/9 -> 1`) and lifting **`bevel_inner_chiselhard_s5_rgb8`** (`75.81% -> 99.707%` whole / `97.714%` affected) and **`bevel_inner_chiselsoft_s5_rgb8`** (`75.81% -> 99.683%` whole / `97.524%` affected).
  - Switched Bevel Highlight & Shadow alpha compositing to Photoshop's proven two-step `lsDiv255(cov8 * opByte)` (verified `100.000%` across all 6 live PS alpha probes), improving Smooth Bevels (`bevel_inner_smooth_s5_rgb8` `87.97% -> 92.12%` aff / `99.12%` whole, `bevel_outer_smooth_s5_rgb8` `88.51% -> 93.63%` aff / `99.00%` whole, `bevel_emboss_smooth_s5_rgb8` `82.38% -> 88.71%` aff, `bevel_pillow_smooth_s5_rgb8` `80.93% -> 83.18%` aff).
  - Switched RGB16 Soft Outer Glow from `lsBox2Alt15` to raw 15-bit `lsBox2Raw`, lifting **`outer_glow_soft6_scr75_rgb16`** from `97.046%` whole / `81.527%` affected -> **`99.658%` whole / `97.863%` affected** (`MAXERR = 2/65535` = 1 15-bit step).
  - Documented live PS `27.2.0` white-filter identity probe (`probe_pf_white_16.psd`) proving the 1-swatch `0.03/255` delta on `photofilter_warming85_rgb8` originates inside Adobe ACE's closed-source CMM round-trip (`±13 / 32768` even for a pure white identity Photo Filter).
- **Automated end-to-end tests added (`+1`):** `Phase2PhotoshopOracleTests.testBuild1072NearExactClosureParity`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,863,215` bytes / `99.05 MiB`, `0.95 MiB` headroom below GitHub's `100 MiB` limit with `-Xlinker -dead_strip` + `strip`, SHA-256 `ce28f475e6dbf94f42c9ed46b92e01070cde7ff3c17845d69cf1539e6e9f412b`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`142,659,616` bytes, SHA-256 `e0e038032028bdd7f9065572100503b99d09eaa0eab6196b397c77c31275b24c`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,950` bytes, SHA-256 `dd960ec55d7355ff201f8327bb1e31c189f28c5de755ac0959d520cc733389a3`)
  - Intel under Rosetta (`x86_64`): passed (`173,268` bytes, SHA-256 `d9604c0adbf0955847fa27e09866cb14c6995bcb630bd31084349509f254c11a`)

## Qualification boundaries

- **Full regression:** 6,656 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 crashes on Apple Silicon (`arm64`).
- **Live Photoshop `27.2.0` oracle coverage (273 total captures across Waves 1–9+):** **241 / 273 (`88.3%`) >= `99.0%` exact** (**217 / 273 = `79.5%` literal bit-exact**, **254 / 273 = `93.0%` at `100.000% <= 1` step**).
- **Unverified / open:** 32 cases below `99.0%` affected across Waves 4–9+ (13 strictly within `<= 1` step: 1 ACE CMM Photo Filter, 3 RGB16 15-bit box-blur styles, 7 Bevel & Emboss styles, `gblur_r8_rgb8`, `highpass_r6_rgb8`; plus 19 Adobe-proprietary / CoolType / oblique-filter cases tracked in `OUTPUT_PARITY_AUDIT.md`), physical Intel hardware execution, macOS 14 runtime execution, and live Adobe Firefly Services cloud credentials.
