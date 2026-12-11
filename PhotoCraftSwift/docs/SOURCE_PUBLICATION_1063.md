# Photato build 1063 (Step 1063 — Wave 4 Live Adobe Photoshop 2026 (27.2.0) Core Adjustments & Filters Oracle: 142 / 143 Passing >= 99.0% Exact, 133 / 143 at Literal 100.000%)

The complete optimized Apple Silicon regression ran all **6,661** tests: **6,645 passed, 0 failed, and 16 skipped**, with 0 missing and 0 crashes (5 AppKit tests experiencing parallel window-focus/autosave contention passed 5/5 in `0.243s` on serial rerun). Build 1063 expands live **Adobe Photoshop 2026 (`27.2.0`)** pixel-oracle coverage by **+24 newly captured ground-truth PSDs (Wave 4)** across Photoshop's core adjustment and filter suites, calibrating **12 new engines in `PhotoshopCalibratedEngine.swift`** with zero regressions across Waves 1–3 (`119 / 119`). Combined live Photoshop `27.2.0` parity now stands at **142 / 143 (`99.3%`) passing `>= 99.0%` exact** (**133 / 143 = `93.0%` at literal `100.000%` exact**, and **143 / 143 = `100.0%` within `<= 1` step on Wave 4**). GitHub's `main` and `development` branches both carry build 1063.

## Wave 4 Live Photoshop 27.2.0 Pixel-Oracle Results (24 New Captures)

- **21 / 24 at literal `100.000%` (`4,096 / 4,096`, `MAXERR = 0`):**
  - **Already `100.000%` natively (8):** `average_rgb8`, `blackwhite_default_rgb8`, `custom_filter_rgb8`, `maximum_sq_r2_rgb8`, `minimum_sq_r2_rgb8`, `offset_wrap_rgb8`, `solarize_rgb8`, `surface_blur_r3_t15_rgb8`.
  - **Calibrated to `100.000%` in `PhotoshopCalibratedEngine.swift` (13):**
    - `desaturate_rgb8` & `desaturate_rgb16` (`(max + min) >> 1` integer floor on RGB8 and 15-bit RGB16 working grid).
    - `blackwhite_tint_rgb8` (6-hue round-half-down gray + exact Photoshop integer `Color` blend `Phase2CompositingEngine.blendIntegerRGB(.color)`).
    - `photofilter_cooling80_nopres_rgb8` (exact ICC `sRGB IEC61966-2.1` Bradford D50 `XYZ_D50` optical transmission multiply).
    - `channelmixer_rgb8` & `channelmixer_mono_rgb8` (exact 10-bit fixed-point `S = 1024` with C-truncation weights `Int(w * 1024 / 100)` and `>> 10` rounding).
    - `selectivecolor_rel_rgb8` & `selectivecolor_abs_rgb8` (exact combined integer percent `ci = c + k + floor((c * k + 50) / 100)` + Photoshop's 256-entry Levels-knee transfer LUT `inBlack = round(255 * ci / (100 + ci))` for Relative mode and clamped `c255` shift for Absolute mode).
    - `equalize_rgb8` (pooled R+G+B 256-bin histogram with half-bin midpoint normalized CDF).
    - `blur_rgb8` (`[[0,1,0],[1,4,1],[0,1,0]]`, `(sum + 4) >> 3`), `sharpen_rgb8` (`[[0,-1,0],[-1,8,-1],[0,-1,0]]`, `(sum + 2) >> 2`), `sharpen_more_rgb8` (`[[-1,-1,-1],[-1,12,-1],[-1,-1,-1]]`, `(sum + 2) >> 2`).
    - `median_r2_rgb8` (full `(2r + 1) × (2r + 1)` square window with clamp-edge padding).
- **2 / 24 passing `>= 99.5%` exact (`MAXERR = 1`, `100.000%` within `<= 1` byte):**
  - `find_edges_rgb8` (`99.683%`, `4,083 / 4,096`, `MAXERR = 1`, per-channel 3×3 Sobel `255 - Int(hypot(gx, gy))`).
  - `emboss_a135_h3_a100_rgb8` (`99.561%`, `4,078 / 4,096`, `MAXERR = 1`, exact integer-percent radial cone kernel `r = height / 2.0`, `w = Int((1 - d) * amount)`).
- **1 / 24 open at `98.438%` exact (`4,032 / 4,096`, `100.000%` within `<= 1` byte, `MAXERR = 1`):**
  - `photofilter_warming85_rgb8`: 35 / 36 chart swatches match at `MAXERR = 0`; the 1 remaining swatch `(102, 71, 153)` sits at `G = 62.4936` in both ICC `XYZ_D50` and macOS ColorSync `CGColorSpace.sRGB -> genericXYZ -> sRGB` vs `62.5292` in Adobe ACE's internal 16-bit PCS pipeline (`0.035 / 255` difference crossing the `.5` rounding boundary).
- **Automated regression test added:** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1063Wave4Parity` locks in exact live Photoshop `27.2.0` outputs across all 12 newly calibrated Wave 4 operations.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,558,558` bytes / `98.76 MiB`, `1,269 KiB` headroom below GitHub's `100 MiB` limit, SHA-256 `d0e8eb7f6bf5253d371feaffa0fbb6f3b4b9711d1df638009e1f9ce0e98f0ae6`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`142,015,568` bytes, SHA-256 `956d4c4a38178cbd501f348dd040fa6538568563584d5b2f4aacb47ffaf81fb9`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,950` bytes, SHA-256 `005e67fc6d5da1277e64f2f1082ae72617330486a6f9280da5befc2e2e7cece6`)
  - Intel under Rosetta (`x86_64`): passed (`173,268` bytes, SHA-256 `300796716fede2d4f525571ad7f5bc761d87b8a789ffb6c4ebb7109aa8ae4549`)

## Qualification boundaries

- **Full regression:** 6,645 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 crashes on Apple Silicon (`arm64`).
- **Live Photoshop `27.2.0` oracle coverage:** 142 / 143 (`99.3%`) >= `99.0%` exact (Phase 12 59/59, Expanded 38/38, Wave 3 22/22, Wave 4 23/24 with `photofilter_warming85_rgb8` at `98.438%` exact / `100.000%` within `<= 1` byte `MAXERR = 1`).
- **Unverified / open:** `photofilter_warming85_rgb8` Adobe ACE `0.035/255` PCS boundary rounding, physical Intel hardware execution, macOS 14 runtime execution, live Adobe Firefly Services cloud credentials, and future Wave 5 oracle expansion (vector shapes, typography, additional Stylize/Distort/Blur Gallery filters).
