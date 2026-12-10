# Photato build 1059 (Step 1059 — Wave 3 Completion: 108 / 119 Live Photoshop 27.2.0 Cases at 100.000% Exact)

The complete optimized Apple Silicon regression ran all **6,653** tests: **6,637 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions (`698.0s`). Build 1059 completes the Wave 3 core filter & tonal adjustment calibration in `PhotoshopCalibratedEngine.swift`, closing **5 more Wave 3 cases to literal 100.000% (`MAXERR = 0`)** (`colorbal_mid_rgb8`, `gblur_r4_rgb8`, `highpass_r3_rgb8`, `huesat_colorize_rgb8`, and `mblur_a45_d8_rgb8` — lifting Wave 3 from `14 / 22` to **19 / 22 = 86.4% at literal 100.000% exact**, and combined live Photoshop `27.2.0` parity past the **90% literal-bit-exact** mark at **108 / 119 = 90.8%**) while bringing the remaining 3 Wave 3 cases into near-exact agreement (`levels_rgb16` `94.922%` exact / `100.000% <= 1` 15-bit step `MAXERR = 2/65535`; `huesat_master_rgb8` `82.812%` exact / `100.000% <= 1` byte `MAXERR = 1`; `vibrance_rgb8` `82.812%` exact / `MAXERR = 3` down from `48`, with Saturation-only at `100.000%`). GitHub's `main` and `development` branches both carry build 1059.

## Live Photoshop 27.2.0 pixel-oracle calibration summary (119 total captures)

- **Original RGB8 / RGB16 Oracle (59 cases):** **52 / 59 (`88.1%`) at literal `100.000%` (`MAXERR = 0`)** — zero regressions.
- **Expanded HDR32 / Native CMYK / Lab / Grayscale / Camera Raw Oracle (38 cases):** **37 / 38 (`97.4%`) at literal `100.000%`** — zero regressions (only `lensblur_hex_r5_rgb8` open at `62.793%`, `MAXERR = 50`).
- **Wave 3 Core Tone & Filter Oracle (22 captures on 64×64 chart):** **19 / 22 (`86.4%`) at literal `100.000%` (`MAXERR = 0`)**:
  - **5 newly closed to literal `100.000%` (`4,096 / 4,096`, `MAXERR = 0`) in Build 1059:**
    - **`gblur_r4_rgb8`** (and isolated 16-bit probe `gblur_r4_rgb16`) + **`highpass_r3_rgb8`** (and isolated 16-bit probe `highpass_r3_rgb16`): pre-padding once by total box radius and running 5 descending 2D integer box passes (`[7,7,7,5,5]` for `r=4`, `[5,5,5,5,3]` for `r=3`), dividing once by `bw * bw` per pass.
    - **`mblur_a45_d8_rgb8`** (unified with `mblur_a0_d8_rgb8`): 3-pass vertical bicubic (`a = -0.75`) shear -> 1D horizontal integer box blur (`taps = round(dist * cos(theta)) + 1`, `(sum + (taps - 2) / 2) / taps`) -> inverse vertical shear, with exact `±1.0` slope snapping at `±45°` and transpose for `|angle| > 45°`.
    - **`colorbal_mid_rgb8`** (and all 3 isolated preserve-luminosity on/off probes): per-channel gamma `round(2^((s - shift)/100) * 100) / 100` where `shift = (max(s) + min(s)) / 2` when `preserveLuminosity == true`.
    - **`huesat_colorize_rgb8`** (and `256 / 256` full 0–255 gray ramp): integer HSL Colorize (`L = (mx + mn) >> 1`, `c = (min(L, 255 - L) * ((sat * 255) / 100)) / 127`, `hByte = round(hue * 255 / 360)`).
  - **3 remaining open (`<99%` exact) Wave 3 cases (all heavily improved):**
    - **`levels_rgb16`:** `6.274% (MAXERR = 142)` -> **`94.922%` (`3,888 / 4,096`) exact, `100.000%` within `<= 1` 15-bit step (`MAXERR = 2/65535 = 0.003%`)** via 3-stage `4,097`-knot LUT + analytical `2^gamma` cubic Hermite shadow toe (`t0 = 2 * 2^(gamma^2 / (1 - gamma))`, `255 / 256` on full 16-bit gamma ramp).
    - **`huesat_master_rgb8`:** `55.859% (MAXERR = 2)` -> **`82.812%` (`3,392 / 4,096`) exact, `100.000%` within `<= 1` byte (`MAXERR = 1`)** via 1,536-step integer HSL (`L -> S -> H`, `96.88%` on isolated `hue +30°`).
    - **`vibrance_rgb8`:** `43.359% (MAXERR = 48)` -> **`82.812%` (`3,392 / 4,096`) exact, `92.188% <= 1` byte (`MAXERR = 3`)** via Linear sRGB Vibrance with skin-tone protection + exact ProPhoto-Y (`[0.2880402, 0.7118741, 0.0000857]`) Saturation (`4,096 / 4,096 = 100.000%`, `MAXERR = 0` on Saturation-only probe).
- **Automated tests added:** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Wave3CompletionColorBalanceHueSatMotion45Box5Levels16Vibrance`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,459,439` bytes / `99.62 MiB`, SHA-256 `dc2bbc1085534d0022bf928aaa2955ad69518ca5e8a34b0deed4d733a803a41a`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`147,640,816` bytes, SHA-256 `2f73832cf75c3fcb645a11375731b832b189bcf53bef4e7ae01114ade09d17e9`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`176,202` bytes, SHA-256 `697aa5e818ccb49d2d1a7d9734ae84fafe6037035c9dd66790535ff886d74319`)
  - Intel under Rosetta (`x86_64`): passed (`175,381` bytes, SHA-256 `bbfe4aecd80b73ca42d00c71607a5dd3ce7af2632312b9a8d7393db9aa6e7835`)

## Qualification boundaries

- **Full regression:** 6,637 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 interruptions on Apple Silicon (`arm64`).
- **Unverified / open:** physical Intel hardware execution, macOS 14 runtime execution, live Adobe Firefly Services cloud credentials, and the 11 open `<99%` cases across the 119-case live Photoshop `27.2.0` pixel-oracle corpus documented in `OUTPUT_PARITY_AUDIT.md`.
