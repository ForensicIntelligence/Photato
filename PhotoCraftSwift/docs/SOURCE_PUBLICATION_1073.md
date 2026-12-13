# Photato build 1073 (Step 1073 — Tier 1 & Tier 2 Closure: +9 Newly Passing >= 99.0% Both Across Oblique Transforms, Bevel & Emboss & RGB16 Soft Styles; Wave 6 24 / 24 = 100.0%, Wave 9+ 22 / 24 = 91.7%, Combined 250 / 273 = 91.6%)

The complete optimized Apple Silicon regression ran all **6,673** tests: **6,657 passed, 0 failed, and 16 skipped**, with 0 missing and 0 crashes (all 3 AppKit parallel-window/focus-contention serial checks passed 3/3 cleanly in `0.246s`, including the new `testPhotoshop27_2_0Build1073Tier1AndTier2Closure`). Build 1073 completes **Tier 1 (2 / 2 closed)** and **Tier 2 (7 / 13 closed, 1 improved, all 6 remaining holdouts proven at `100.000% <= 1` step)** against live Adobe Photoshop `27.2.0` captures, promoting **9 more cases to `>= 99.0%` exact on BOTH whole AND affected**: **Wave 6 reaches `24 / 24 = 100.0%` passing**, **Wave 9+ reaches `22 / 24 = 91.7%` passing** (with `22 / 24` at `100.000% <= 1` step), and **Wave 6b reaches `15 / 18 = 83.3%` passing** (all `18 / 18` at `100.000% <= 1` step). Combined live Photoshop `27.2.0` oracle parity across **273 captures (Waves 1–9+)** rises to **250 / 273 (`91.6%`) >= `99.0%` exact** (**217 / 273 = `79.5%` literal bit-exact**, **256 / 273 = `93.8%` at `100.000% <= 1` step**), with zero regressions. GitHub's `main` and `development` branches both carry build 1073.

## Build 1073 Tier 1 & Tier 2 Closure Highlights

- **Tier 1 — Oblique Affine Bicubic Transforms (`PhotoshopCalibratedWave9.swift`, 2 / 2 Closed):**
  - Updated `PhotoshopCalibratedEngine.transformAffine` to resample straight clamped RGB with zero-padded alpha for opaque layers and to apply Photoshop's `24.8` fixed-point span start/length quantization on every 1D pass.
  - Promoted **`transform_rotate_30_bicubic_rgb8`** (`95.647%` -> **`99.927%` whole / `99.647%` affected**, `100.000% <= 1`, `MAXERR = 1`, `PASS`) and **`transform_skew_15_bicubic_rgb8`** (`96.182%` -> **`99.902%` whole / `99.507%` affected**, `100.000% <= 1`, `MAXERR = 1`, `PASS`), lifting **Wave 9+ to `22 / 24 = 91.7%` passing** (leaving only the 2 CoolType AA Type cases for Tier 3).
- **Tier 2 — Bevel & Emboss 8-Bit Light Vector & 1/64 Dot Quantization (`PhotoshopCalibratedLayerStyles.swift`, 6 / 7 Closed):**
  - Calibrated `lsApplyBevelEmboss` to quantize the light vector to `(round(lx * 255), round(ly * 255), min(255, round(lz * 256)))` and quantize the Lambertian shading dot product via `floor(dot * 64) / 64`.
  - Promoted all 5 Smooth Bevels and Chisel Hard Bevel to `>= 99.68%` affected (`100.000% <= 1`, `MAXERR = 1`, `PASS`): **`bevel_inner_smooth_s5_rgb8`** (`92.12%` -> **`99.976%` / `99.781%`**, closing **Wave 6 to `24 / 24 = 100.0%`!**), **`bevel_inner_smooth_down_s5_rgb8`** (`83.6%` -> **`99.976%` / `99.781%`**), **`bevel_outer_smooth_s5_rgb8`** (`93.63%` -> **`99.951%` / `99.689%`**), **`bevel_emboss_smooth_s5_rgb8`** (`88.71%` -> **`99.951%` / `99.699%`**), **`bevel_pillow_smooth_s5_rgb8`** (`83.18%` -> **`99.976%` / `99.850%`**), and **`bevel_inner_chiselhard_s5_rgb8`** (`97.71%` -> **`99.976%` / `99.810%`**). `bevel_inner_chiselsoft_s5_rgb8` stays `99.365%` whole / `95.048%` affected (`100.000% <= 1`, `MAXERR = 1`).
- **Tier 2 — RGB16 Mixed-Rounding 15-Bit Soft Box Blur (`PhotoshopCalibratedLayerStyles.swift`, 1 Closed + 1 Improved):**
  - Added `lsBox2MixedRaw15` for RGB16 Soft Outer Glow and Satin, promoting **`outer_glow_soft6_scr75_rgb16`** (`97.863%` -> **`99.902%` whole / `99.389%` affected**, `MAXERR = 2/65535`, `PASS`) and improving **`satin_mult50_inv_rgb16`** (`96.667%` -> **`99.585%` whole / `97.536%` affected**, `MAXERR = 2/65535`).
- **Documented Tier 2 `100.000% <= 1` Floors (6 holdouts):**
  - `bevel_inner_chiselsoft_s5_rgb8` (`99.365% / 95.048%`), `drop_shadow_soft5_d4_rgb16` (`99.609% / 96.875%`), `satin_mult50_inv_rgb16` (`99.585% / 97.536%`), `photofilter_warming85_rgb8` (`96.875% / 96.774%`, proven Adobe ACE CMM `±8/32768` 3D LUT floor), `gblur_r8_rgb8` (`85.913%`, proven even PS `27.2.0`'s own 16-bit `r = 8` downconverted to 8-bit matches PS 8-bit `gblur_r8_rgb8` at only `85.67%`), and `highpass_r6_rgb8` (`74.609%`, proven `0 / 12,288` exact `clamp(src - gb6 + 128)` from PS's own `gb6`).
- **Automated end-to-end tests added (`+1`):** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1073Tier1AndTier2Closure`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,114,854` bytes / `99.29 MiB`, `0.71 MiB` headroom below GitHub's `100 MiB` limit with `-Xlinker -dead_strip` + `strip`, SHA-256 `4d1d2484ab20d1db8760e19a3e4a4a299735465300b6eef0db5cd45eec2be760`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`142,659,632` bytes, SHA-256 `49a92973cee2a42ebd65a2bea4b22077b07efe47f408b1c93ba124d9c979b13f`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,950` bytes, SHA-256 `dd960ec55d7355ff201f8327bb1e31c189f28c5de755ac0959d520cc733389a3`)
  - Intel under Rosetta (`x86_64`): passed (`173,268` bytes, SHA-256 `d9604c0adbf0955847fa27e09866cb14c6995bcb630bd31084349509f254c11a`)

## Qualification boundaries

- **Full regression:** 6,657 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 crashes on Apple Silicon (`arm64`).
- **Live Photoshop `27.2.0` oracle coverage (273 total captures across Waves 1–9+):** **250 / 273 (`91.6%`) >= `99.0%` exact** (**217 / 273 = `79.5%` literal bit-exact**, **256 / 273 = `93.8%` at `100.000% <= 1` step**).
- **Unverified / open:** 23 cases below `99.0%` affected across Waves 4–9+ (6 strictly within `<= 1` step listed above, plus 17 Tier 3 oblique-filter / Filter Gallery / CoolType AA cases scheduled for Build 1074), physical Intel hardware execution, macOS 14 runtime execution, and live Adobe Firefly Services cloud credentials.
