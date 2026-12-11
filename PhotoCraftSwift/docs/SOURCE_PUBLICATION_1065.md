# Photato build 1065 (Step 1065 — Wave 5b Live Adobe Photoshop 2026 (27.2.0) Distort Precision Closure: 162 / 167 = 97.0% Passing >= 99.0% Exact, 145 / 167 Bit-Exact, 10 / 10 Distort Filters Passing)

The complete optimized Apple Silicon regression ran all **6,663** tests: **6,647 passed, 0 failed, and 16 skipped**, with 0 missing and 0 crashes (5 parallel AppKit focus/NSApp-initialization contention cases passed 5/5 on serial rerun). Build 1065 closes **all 7 Wave 5 near-exact Distort cases** in `PhotoshopCalibratedEngine.swift` by decoding Photoshop's exact classic Distort resampling and fixed-point LUT arithmetic from 16-bit `(x, y)` coordinate-ramp captures in live **Adobe Photoshop 2026 (`27.2.0`)**. Wave 5 climbs from `13 / 24` (`54.2%`) to **20 / 24 (`83.3%`) passing `>= 99.0%` exact** (**12 / 24 at literal `100.000%` exact, `MAXERR = 0`**; **20 / 24 at `100.000%` within `<= 1` byte**), with **10 / 10 Distort filters passing (`99.15%–100.000%` exact, `100.000% <= 1` byte, `MAXERR <= 1`)** and zero regressions across Waves 1–4 (`142 / 143`). Combined live Photoshop `27.2.0` parity across Waves 1–5 now stands at **162 / 167 (`97.0%`) passing `>= 99.0%` exact** (**145 / 167 = `86.8%` at literal `100.000%` exact**, **163 / 167 = `97.6%` at literal `100.000%` within `<= 1` byte**). GitHub's `main` and `development` branches both carry build 1065.

## Wave 5b Live Photoshop 27.2.0 Distort Calibration Breakthroughs

- **Exact 16.8 Fixed-Point `255`-Denominator 2-Stage Bilinear Sampler (`renderDistort`):** Verified at **`40,960 / 40,960` (`100.000000%` bit-exact across all 10 Distort filters)** when fed Photoshop's own 16-bit coordinate ramps: coordinates quantize to `v = Int(floor(s * 256.0 + 0.5))`, fractional byte weight maps `r = v & 255` via `k = (r == 0) ? 0 : (r - 1)`, and each axis blends horizontally then vertically with `(a * (255 - k) + b * k + 127) / 255`.
- **Exact `2.14` Fixed-Point Radial Distance Table (`psDistortSqrt14Table`):** `int16_t` 256-entry table `round(sqrt(1 + (q/256)^2) * 16384) / 16384` closes the exact `(±16, ±2)` / `(±2, ±16)` radial bin transition (`idx = 128 -> 129`), dropping `zigzag_pond` `MAXERR` from `23` to `1` and `zigzag_around` `MAXERR` from `5` to `1`.
- **Exact `/ 57.0` Radian Conversion & `16.16` Quantized Rotation Step:** Both `Twirl` (`-(angle * ((128 - idx) / 128)^2) / 57.0`) and `ZigZag Around Center` (`aroundStep = max(1, floor((|amount| * 57 + 60) / 100)) / 65536`, verified across `amount = 10, 20, 30, 50, 75, 100`) use Photoshop's classic `/ 57` degree-to-radian divisor.

## Wave 5b Live Photoshop 27.2.0 Distort Scoreboard (10 / 10 Passing)

- **3 Distort filters promoted to literal `100.000%` bit-exact (`4,096 / 4,096`, `MAXERR = 0`):**
  - `polar_polar2rect_rgb8`: `98.389%` → **`100.000%`** (`4,096 / 4,096`, `MAXERR = 0`)
  - `polar_rect2polar_rgb8`: `99.048%` → **`100.000%`** (`4,096 / 4,096`, `MAXERR = 0`)
  - `shear_wrap_rgb8`: `99.805%` → **`100.000%`** (`4,096 / 4,096`, `MAXERR = 0`)
- **7 Distort filters at `99.15%–99.95%` exact (`100.000% <= 1` byte, `MAXERR = 1`):**
  - `pinch_m50_rgb8`: `98.804%` → **`99.951%`** (`4,094 / 4,096`, `MAXERR = 1`)
  - `twirl_90_rgb8`: `97.974%` → **`99.927%`** (`4,093 / 4,096`, `MAXERR = 1`)
  - `pinch_p50_rgb8`: `98.633%` → **`99.854%`** (`4,090 / 4,096`, `MAXERR = 1`)
  - `spherize_normal_50_rgb8`: `98.071%` → **`99.805%`** (`4,088 / 4,096`, `MAXERR = 1`)
  - `spherize_horiz_50_rgb8`: **`99.707%`** (`4,084 / 4,096`, `MAXERR = 1`)
  - `zigzag_around_a20_r5_rgb8`: `96.436%` → **`99.634%`** (`4,081 / 4,096`, `MAXERR 5 → 1`)
  - `zigzag_pond_a20_r5_rgb8`: `98.413%` → **`99.146%`** (`4,061 / 4,096`, `MAXERR 23 → 1`)
- **Automated regression test added:** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1065Wave5bDistortParity` locks in exact live Photoshop `27.2.0` boundary pixels across all 10 Distort filters (`14 / 14` `Phase2PhotoshopOracleTests` pass in `0.019s`).

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,628,565` bytes / `98.83 MiB`, `1,200 KiB` headroom below GitHub's `100 MiB` limit, SHA-256 `c2bcfe32dea12f789308cf51750cc835987e688119100586871cf413a84d147a`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`142,164,144` bytes, SHA-256 `e99870aa14ae5b4f5587976a844fb2772c83a1fcbc39b1902d4911555ed82105`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,950` bytes, SHA-256 `005e67fc6d5da1277e64f2f1082ae72617330486a6f9280da5befc2e2e7cece6`)
  - Intel under Rosetta (`x86_64`): passed (`173,268` bytes, SHA-256 `300796716fede2d4f525571ad7f5bc761d87b8a789ffb6c4ebb7109aa8ae4549`)

## Qualification boundaries

- **Full regression:** 6,647 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 crashes on Apple Silicon (`arm64`).
- **Live Photoshop `27.2.0` oracle coverage:** 162 / 167 (`97.0%`) >= `99.0%` exact (Phase 12 59/59, Expanded 38/38, Wave 3 22/22, Wave 4 23/24, Wave 5 20/24 >= `99.0%` exact with 12/24 literal `100.000%` and 20/24 `100.000% <= 1` byte).
- **Unverified / open:** 4 Adobe-proprietary Wave 5 internal filters (`radial_blur_zoom_a10_rgb8` `78.955%` / `93.823% <= 1`, `ripple_med_100_rgb8` `63.062%`, `smart_blur_r3_t25_rgb8` `55.371%`, `radial_blur_spin_a10_rgb8` `51.807%`), `photofilter_warming85_rgb8` (`98.438%` / `100.000% <= 1` byte `MAXERR = 1`), physical Intel hardware execution, macOS 14 runtime execution, and live Adobe Firefly Services cloud credentials.
