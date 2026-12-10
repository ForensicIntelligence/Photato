# Photato build 1060 (Step 1060 — Closing 6 More Open Oracle Cases: 114 / 119 Live Photoshop 27.2.0 Cases Passing >= 99.0% Exact, Expanded Oracle 38 / 38 = 100%)

The complete optimized Apple Silicon regression ran all **6,654** tests: **6,638 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions (`699.0s`). Build 1060 closes **6 more of the 11 open live Adobe Photoshop 2026 (`27.2.0`) pixel-oracle cases** to `>= 99.0%` exact (including 2 to literal `100.000%`, `MAXERR = 0`), lifting combined live Photoshop `27.2.0` parity from **108 / 119 (`90.8%`)** to **114 / 119 (`95.8%`) passing `>= 99.0%` exact** (**110 / 119 at literal `100.000%`**, and closing the **Expanded 38-case HDR32/CMYK/Lab/Gray/ACR suite to 38 / 38 = 100.0%**). GitHub's `main` and `development` branches both carry build 1060.

## Live Photoshop 27.2.0 pixel-oracle calibration summary (119 total captures)

- **Original RGB8 / RGB16 Oracle (59 cases):** **56 / 59 (`94.9%`) passing `>= 99.0%` exact** (**53 / 59 at literal `100.000%`**):
  - **`bc_modern_pos_rgb16` -> `100.000%` (`4,096 / 4,096`, `MAXERR = 0`):** Using `Float32` (`powf(2.0, Float(bPos) / 110.0)`) for the Modern Brightness linear slope `m` in `LayerMatting.swift` closes the sole remaining 15-bit rounding boundary (`in15 = 11,308` -> `14,117`) with zero regressions across all RGB8, CMYK, Lab, and Grayscale Modern B/C captures.
  - **`shadow_soft_fill0_rgb16`, `shadow_soft_fill50_rgb16`, `shadow_soft_fill100_rgb16` -> `99.561%` (`4,078 / 4,096`, `100.000% <= 1` 15-bit step, `MAXERR = 2/65535`):** Running Photoshop's alternating 4-pass 1D box blur (`H -> V -> H -> V`, dividing after each pass with rounding biases `(2, 2, 1, 1)`) for 15-bit working-grid silhouettes in `Phase2CompositingEngine.swift` lifts all three RGB16 soft Drop Shadow cases from `91.28%` past the `99%` bar while keeping all 6 RGB8 cases at `100.000%`.
  - **`warp_arc_rgb8` improved (`55.688%` -> `62.793%`, `MAXERR 135 -> 105`):** Increasing `.arc` ruled-cubic envelope subdivision from 4 to 8 quads in `Phase2WarpAndCameraRawEngine.swift` reduces arc chord sagitta error (`warp_flag_rgb8` `94.85%`, `warp_bulge_rgb8` `79.32%`, `warp_arc_rgb8` `62.79%` remain open).
- **Expanded HDR32 / Native CMYK / Lab / Grayscale / Camera Raw Oracle (38 cases):** **38 / 38 (`100.0%`) passing `>= 99.0%` exact** (**37 / 38 at literal `100.000%`**):
  - **`lensblur_hex_r5_rgb8` -> `99.268%` (`4,066 / 4,096`, `100.000% <= 1` byte, `MAXERR = 1`, down from `62.79%` / `MAXERR = 50`):** Convolving RGB8/16 Optical Lens Blur in power-law `gamma = 2.22` light space with Photoshop's flat-top regular-hexagon iris SDF (`h = 0.70 * R * cos(pi/6)`, `aa = cos(pi/6)`) in `Phase2CameraRawEngine.applyLensBlur` closes the last open case in the Expanded suite.
- **Wave 3 Core Tone & Filter Oracle (22 cases):** **20 / 22 (`90.9%`) at literal `100.000%` (`MAXERR = 0`)**:
  - **`levels_rgb16` -> `100.000%` (`4,096 / 4,096`, `MAXERR = 0`, up from `94.922%`):** Quantizing the `2^gamma` shadow-toe join knot `k0 = round(t0 * 4096)` on the 4,097-knot LUT and anchoring the cubic Hermite endpoint to the 15-bit integer knot value `lutGm[k0] / 32768.0` in `PhotoshopCalibratedEngine.swift` eliminates both remaining 1-step shadow-toe deltas (`in15 = 3,084` -> `2,692`, `in15 = 3,855` -> `4,450`).
  - Only `huesat_master_rgb8` (`82.812%`, `100.000% <= 1` byte, `MAXERR = 1`) and `vibrance_rgb8` (`82.812%`, `MAXERR = 3`) remain open in Wave 3.
- **Automated tests added:** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1060RGB16AndLensBlurParity`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,468,295` bytes / `99.63 MiB`, SHA-256 `9836fee8b5fc144a860f2c3759075b28a019d3aaaf52a21eb9841315f6a27740`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`147,640,816` bytes, SHA-256 `362eb4a59b95fe055587a0d9a57cacb55adcd1498aa507347b0547a2606d0f60`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`176,202` bytes, SHA-256 `697aa5e818ccb49d2d1a7d9734ae84fafe6037035c9dd66790535ff886d74319`)
  - Intel under Rosetta (`x86_64`): passed (`175,381` bytes, SHA-256 `bbfe4aecd80b73ca42d00c71607a5dd3ce7af2632312b9a8d7393db9aa6e7835`)

## Qualification boundaries

- **Full regression:** 6,638 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 interruptions on Apple Silicon (`arm64`).
- **Unverified / open:** physical Intel hardware execution, macOS 14 runtime execution, live Adobe Firefly Services cloud credentials, and the 5 remaining open `<99%` cases across the 119-case live Photoshop `27.2.0` pixel-oracle corpus (`warp_flag_rgb8`, `warp_bulge_rgb8`, `warp_arc_rgb8`, `huesat_master_rgb8`, `vibrance_rgb8`) documented in `OUTPUT_PARITY_AUDIT.md`.
