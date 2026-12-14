# Photato build 1075 (Step 1075 — Milestone A: +6 Newly Passing Including 5 More Literal 100.000% Bit-Exact Filter Gallery Filters & All 7 / 7 Bevel & Emboss Styles, 58 Live Calibrated Surfaces; Wave 8 14 / 20 = 70.0%, Combined 258 / 273 = 94.5%)

The complete optimized Apple Silicon regression ran all **6,675** tests: **6,659 passed, 0 failed, and 16 skipped**, with 0 missing and 0 crashes (all 23 `Phase2PhotoshopOracleTests` + 2 AppKit parallel-focus checks passed 25/25 cleanly in `1.373s`). Build 1075 promotes **6 more live Photoshop `27.2.0` cases to `>= 99.0%` exact on BOTH whole AND affected** — including **5 new literal `100.000%` (`4,096 / 4,096`, `MAXERR = 0`) bit-exact Filter Gallery filters** (6 / 8 Filter Gallery filters now bit-exact!) plus **Chisel Soft Bevel** (closing **all 7 / 7 Bevel & Emboss styles** in Waves 6 & 6b!) — expanding `PhotoshopCalibrationRuntime.calibratedSurfaces` from `54` to **`58`**. Combined live Photoshop `27.2.0` oracle parity across **273 captures (Waves 1–9+)** rises from `252 / 273 (92.3%)` to **258 / 273 (`94.5%`) >= `99.0%` exact** (**223 / 273 = `81.7%` literal bit-exact**, **263 / 273 = `96.3%` at `100.000% <= 1` step**), with zero regressions across Waves 1–9+. GitHub's `main` and `development` branches both carry build 1075.

## Build 1075 Milestone A Highlights

- **5 Newly Bit-Exact (`100.000%`, `4,096 / 4,096`, `MAXERR = 0`) 1994 Aldus Filter Gallery Engines (`PhotoshopCalibratedWave8.swift`, `ArtisticGalleryEngine.swift`, `PhotoshopCalibrationRuntime.swift`):**
  - **`fg_accented_edges_rgb8`** (`41.58% ->` literal **`100.000%`**, `MAXERR = 0`): upgraded to exact 1994 Aldus 16-bit integer RGB↔HSB (`65535 >> 16`) round-trip on the `Smth × Smth` lower-median + `(EdgW+1) × (EdgW+1)` morphological gradient.
  - **`fg_poster_edges_rgb8`** (`0.00% ->` literal **`100.000%`**, `MAXERR = 0`, `filters.posterEdges`): 1994 Aldus HSB quantization + `box3` + `box(5 + t, lo = -(sz/2))` + exact `baseDenom` edge-darkening formula verified `4,096 / 4,096` across 7 live Photoshop `27.2.0` probes (`t = 0, 1, 2, 3, 5; i = 0, 1; p = 2, 4`).
  - **`fg_halftone_dot_rgb8`** (`6.10% ->` literal **`100.000%`**, `MAXERR = 0`, `filters.halftonePattern`): inverted-ink `(R+G+B+2)/3` grayscale, period `2*size+1` dot pattern with `wt = 40/84` `/ 255` rounded `+127`, 2-pass `box3` on 2-px padded buffer, and `contrast%` histogram clip — verified `16,384 / 16,384` bit-exact across 4 live probes (`chart64`, `hramp`, `flat128`, `flat192`).
  - **`fg_bas_relief_rgb8`** (`0.34% ->` literal **`100.000%`**, `MAXERR = 0`, `filters.basRelief`): `(R+G+B+2)/3`, `box3^(15 - detail)`, directional difference `d` mapped via `d == 0 ? ambient_coord : round(255 * (0.5 + atan(d) / pi))`, and `box3^(smoothness - 1)` on `(smoothness - 1)`-px padded buffer.
  - **`fg_photocopy_rgb8`** (`34.20% ->` literal **`100.000%`**, `MAXERR = 0`, `filters.photocopy`): `(R+G+B+2)/3`, `sm = box3(g)`, O(1) integral-image `bg = boxR_pad(g, r = detail, passes = 2, pad = detail)`, and `max(0, 255 - darkness * max(0, bg - sm))`.
  - Lifts **Wave 8 from `9 / 20 (45.0%)` to `14 / 20 (70.0%)` passing** (`12 / 20` literal bit-exact!) and expands `PhotoshopCalibrationRuntime.calibratedSurfaces` from `54` to **`58`** live surfaces.
- **Chisel Soft Bevel — All `7 / 7` Bevel & Emboss Styles Now Passing (`PhotoshopCalibratedLayerStyles.swift`):**
  - Fixed Chisel Soft inner chamfer offset to `min(Double(size + 1), d) + (256.0 / 255.0)` with zero regression on the other 6 Bevel & Emboss styles, promoting **`bevel_inner_chiselsoft_s5_rgb8`** from `95.05%` to **`99.902%` whole / `99.238%` affected (`100.000% <= 1`, `MAXERR = 1`, `PASS`)** and lifting **Wave 6b to `16 / 18 (88.9%)` passing** (`18 / 18` at `100.000% <= 1` step).
- **Verified Deterministic Ceiling (`271 / 273`):**
  - Live repeat-run verification in Adobe Photoshop `27.2.0` proved that `radial_blur_zoom_a10_rgb8` and `radial_blur_spin_a10_rgb8` in `Good` quality use unseeded stochastic jitter inside Photoshop itself (two consecutive PS runs on identical input agree at only `76.93%` and `55.64%`), leaving **13 deterministic open cases** toward the `271 / 273` ceiling.
- **Automated end-to-end tests added (`+1`):** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1075GalleryAndChiselSoftClosure` (plus updated `AutomationTests` surface count `54 -> 58`).

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,182,330` bytes / `99.36 MiB`, `0.64 MiB` headroom below GitHub's `100 MiB` limit with `-Xlinker -dead_strip` + `strip`, SHA-256 `4cedc261b956648dd21b8535888a49d1a093a3d5f07a8270518b91c5dab8d45c`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`142,775,248` bytes, SHA-256 `30991667cefb0a587f5cd0a7ec807e78822205ba9af936b2053b37e03ee62e4f`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,950` bytes, SHA-256 `dd960ec55d7355ff201f8327bb1e31c189f28c5de755ac0959d520cc733389a3`)
  - Intel under Rosetta (`x86_64`): passed (`173,268` bytes, SHA-256 `d9604c0adbf0955847fa27e09866cb14c6995bcb630bd31084349509f254c11a`)

## Qualification boundaries

- **Full regression:** 6,659 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 crashes on Apple Silicon (`arm64`).
- **Live Photoshop `27.2.0` oracle coverage (273 total captures across Waves 1–9+):** **258 / 273 (`94.5%`) >= `99.0%` exact** (**223 / 273 = `81.7%` literal bit-exact**, **263 / 273 = `96.3%` at `100.000% <= 1` step**).
- **Unverified / open:** 15 cases below `99.0%` affected across Waves 4–9+ (13 deterministic cases: 5 strictly within `<= 1` step Tier 2 floors + 8 Tier 3 cases; plus 2 proven unseeded-stochastic `Good`-quality Radial Blur cases), physical Intel hardware execution, macOS 14 runtime execution, and live Adobe Firefly Services cloud credentials.
