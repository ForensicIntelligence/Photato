# Photato build 1064 (Step 1064 — Wave 5 Live Adobe Photoshop 2026 (27.2.0) Distort, Blur/Detail, Pixelate, Stylize & Video Oracle: 155 / 167 Passing >= 99.0% Exact, 142 / 167 at Literal 100.000%)

The complete optimized Apple Silicon regression ran all **6,662** tests: **6,646 passed, 0 failed, and 16 skipped**, with 0 missing and 0 crashes (5 AppKit tests experiencing parallel window-focus/autosave contention passed 5/5 in `0.262s` on serial rerun). Build 1064 expands live **Adobe Photoshop 2026 (`27.2.0`)** pixel-oracle coverage by **+24 newly captured ground-truth PSDs (Wave 5)** across Photoshop's Distort, Blur/Sharpen/Noise, Pixelate, Stylize, and Video filter suites, calibrating **14 new engines in `PhotoshopCalibratedEngine.swift`** with zero regressions across Waves 1–4 (`142 / 143`). Combined live Photoshop `27.2.0` parity now stands at **155 / 167 (`92.8%`) passing `>= 99.0%` exact** (**142 / 167 = `85.0%` at literal `100.000%` exact**, **161 / 167 = `96.4%` at literal `100.000%` within `<= 1` byte**, and **163 / 167 = `97.6%` at `>= 99.90%` within `<= 1` byte**). GitHub's `main` and `development` branches both carry build 1064.

## Wave 5 Live Photoshop 27.2.0 Pixel-Oracle Results (24 New Captures)

- **13 / 24 passing `>= 99.0%` exact (up from `2 / 24` baseline):**
  - **9 / 24 at literal `100.000%` (`4,096 / 4,096`, `MAXERR = 0`):**
    - Already `100.000%` natively (2): `blur_more_rgb8`, `facet_rgb8`.
    - Newly calibrated to `100.000%` in `PhotoshopCalibratedEngine.swift` (7): `deinterlace_odd_interp_rgb8` (1-based odd rows = `y % 2 == 0` with exact 4-tap `(-a + 6*b + 6*c - d + 5) / 10`), `fragment_rgb8` (clamped 4-diagonal `(±4, ±4)` `(sum + 2) >> 2`), `dust_scratches_r2_t10_rgb8` (Wave 4 square `median` + `max_c |o - m| > threshold`), `trace_contour_lower128_rgb8` (`v >= level && any4 < level`), `trace_contour_upper128_rgb8` (`(v <= level && any4 > level) || (v == 255 && any4 < 255)`), `ntsc_colors_rgb8` (gamma `1/2.2` Rec.601 YUV chroma clamp `C <= 0.541`), and `despeckle_rgb8` (Sobel `65..255` inverse ramp blending `BlurMore` with `orig`).
  - **4 / 24 at `99.05%–99.98%` (`100.000% <= 1` byte, `MAXERR = 1`):**
    - `spherize_horiz_50_rgb8` (`99.976%`, `4,095 / 4,096`, `MAXERR = 1` — inner radius `R = W/2 - 1` hemisphere `asin` projection).
    - `sharpen_edges_rgb8` (`99.951%`, `4,094 / 4,096`, `MAXERR = 1` — Sobel `Int(hypot)` `64..255` ramp blending `Sharpen` with `orig`).
    - `shear_wrap_rgb8` (`99.805%`, `4,088 / 4,096`, `MAXERR = 1` — natural cubic spline evaluated at `min(127, (y + 1) * 128 / h)` with wrap-then-clamp bilinear).
    - `polar_rect2polar_rgb8` (`99.048%`, `4,057 / 4,096`, `MAXERR = 1` — exact top-seam CCW mapping with H-then-V bilinear).
- **7 / 24 Distort filters calibrated to `96.44%–98.80%` exact and `99.90%–100.000%` within `<= 1` byte (open `< 99.0%` exact):**
  - `pinch_m50_rgb8` (`98.804%` exact, `100.000% <= 1` byte, `MAXERR = 1`, up from `81.47%`), `pinch_p50_rgb8` (`98.633%` exact, `100.000% <= 1` byte, `MAXERR = 1`, up from `86.18%` — 128-entry radial LUT `(amount / 128) * (1 - r^2)^2` + 256-entry `sqrt(1 + q^2)` distance table), `zigzag_pond_a20_r5_rgb8` (`98.413%` exact, `99.976% <= 1` byte, up from `58.69%`), `polar_polar2rect_rgb8` (`98.389%` exact, `100.000% <= 1` byte, `MAXERR = 1`, up from `28.69%`), `spherize_normal_50_rgb8` (`98.071%` exact, `100.000% <= 1` byte, `MAXERR = 1`, up from `81.96%`), `twirl_90_rgb8` (`97.974%` exact, `100.000% <= 1` byte, `MAXERR = 1`, up from `41.16%`), and `zigzag_around_a20_r5_rgb8` (`96.436%` exact, `99.902% <= 1` byte, `MAXERR = 5`, up from `69.75%`).
- **4 / 24 openly documented Adobe-proprietary internal procedural/iterative filters:**
  - `radial_blur_zoom_a10_rgb8` (improved `65.87% -> 78.955%` exact, `93.823% <= 1` byte via Gaussian-weighted zoom kernel), `ripple_med_100_rgb8` (`63.062%`), `smart_blur_r3_t25_rgb8` (`55.371%`), and `radial_blur_spin_a10_rgb8` (`51.807%`).
- **Automated regression test added:** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1064Wave5Parity` locks in exact live Photoshop `27.2.0` outputs across all 14 newly calibrated Wave 5 operations.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,628,781` bytes / `98.83 MiB`, `1,200 KiB` headroom below GitHub's `100 MiB` limit, SHA-256 `06d8c8ae65678ffeedb0addc3651738e98c862eb7280b96d507f2cade0222fd9`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`142,164,144` bytes, SHA-256 `544d74d601f26682d06db8c87992f145c1a6925cbe8bdd371467a94bd8e9a4d0`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,950` bytes, SHA-256 `005e67fc6d5da1277e64f2f1082ae72617330486a6f9280da5befc2e2e7cece6`)
  - Intel under Rosetta (`x86_64`): passed (`173,268` bytes, SHA-256 `300796716fede2d4f525571ad7f5bc761d87b8a789ffb6c4ebb7109aa8ae4549`)

## Qualification boundaries

- **Full regression:** 6,646 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 crashes on Apple Silicon (`arm64`).
- **Live Photoshop `27.2.0` oracle coverage:** 155 / 167 (`92.8%`) >= `99.0%` exact (Phase 12 59/59, Expanded 38/38, Wave 3 22/22, Wave 4 23/24, Wave 5 13/24 >= `99.0%` exact with 18/24 at `100.000% <= 1` byte and 20/24 at `>= 99.90% <= 1` byte).
- **Unverified / open:** 11 Wave 5 `< 99.0%` exact cases (7 Distort filters at `96.44%–98.80%` exact / `99.90%–100.000% <= 1` byte + 4 Adobe-proprietary internal filters `Radial Blur Zoom/Spin`, `Smart Blur`, `Ripple`), `photofilter_warming85_rgb8` (`98.438%` / `MAXERR = 1`), physical Intel hardware execution, macOS 14 runtime execution, and live Adobe Firefly Services cloud credentials.
