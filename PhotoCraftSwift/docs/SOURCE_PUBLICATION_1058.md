# Photato build 1058 (Step 1058 — Wave 3 Live Photoshop 27.2.0 Pixel-Oracle Calibration: 103 / 119 at 100.000% Exact)

The complete optimized Apple Silicon regression ran all **6,652** tests: **6,636 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions (`690.3s`). Build 1058 fixes real Adobe Photoshop `27.2.0` Lab `OCIO` PSD import, closes all 6 remaining non-RGB Legacy Brightness/Contrast oracle cases plus Camera Raw Detail `detail_usm_rgb8` (lifting the 38-case expanded oracle from `30 / 38` to **37 / 38 = 97.4% at literal 100.000% exact**), and adds **22 new Wave 3 core filter & tone captures** calibrated via `PhotoshopCalibratedEngine.swift` (**14 / 22 at literal 100.000% exact**, lifting combined live Photoshop `27.2.0` parity from `82 / 97` to **103 / 119 = 86.6% at literal 100.000% exact**). GitHub's `main` and `development` branches both carry build 1058.

## Live Photoshop 27.2.0 pixel-oracle calibration summary (119 total captures)

- **Original RGB8 / RGB16 Oracle (59 cases):** **52 / 59 at literal `100.000%` (`MAXERR = 0`)** — zero regressions after upgrading `LayerMatting.swift` to image-mean Legacy Contrast pivot.
- **Expanded HDR32 / Native CMYK / Lab / Grayscale / Camera Raw Oracle (38 cases):** **37 / 38 (`97.4%`) at literal `100.000%`** (up from `30 / 38`):
  - Closed all **6 / 6** remaining non-RGB Legacy Brightness/Contrast captures (`cmyk8/16_bc_legacy_pos`, `lab8/16_bc_legacy_pos`, `gray8/16_bc_legacy_pos`) to **4,096 / 4,096 = 100.000% (`MAXERR = 0`)** using Photoshop's exact image-mean luminance pivot (`round(meanLuma8)` in RGB, CMYK inverted reflectance, and Gray/Lab channel 0; `mid15 = round(pivot8 * 32768 / 255)` in the `4,097`-entry 15-bit LUT).
  - Closed `detail_usm_rgb8` to **4,096 / 4,096 = 100.000% (`MAXERR = 0`)** by wiring unmasked 8/16-bit `Phase2CameraRawEngine.applyDetail` to `PhotoshopCalibratedEngine.unsharpMask`.
  - Only `lensblur_hex_r5_rgb8` (`62.793%`, `MAXERR = 50`) remains open in the expanded suite.
- **Wave 3 Core Tone & Filter Oracle (22 new captures on 64×64 chart):** **14 / 22 at literal `100.000%` (`MAXERR = 0`)**:
  - **100.000% exact (`MAXERR = 0`):** `invert_rgb8`, `invert_rgb16`, `threshold128_rgb8`, `posterize4_rgb8`, `levels_rgb8` (3-stage 8-bit integer LUT + linear shadow toe `t0 = 8.5/255`, `255/256` on full 0–255 ramp), `curves_scurve_rgb8`, `curves_scurve_rgb16` (15-bit rounded control points + `4,097`-entry LUT), `gblur_r1_5_rgb8`, `gblur_r2_rgb8`, `gblur_r2_rgb16` (exact 256-sum separable kernels `[66,52,29,11,3]` and `[48,44,31,17,8,3,1]`), `boxblur_r3_rgb8`, `mblur_a0_d8_rgb8` (`(sum + 3) / 9`), `usm_120_r1_5_rgb8`, `mosaic_c8_rgb8`.
  - **Open (`<99%` exact, 8 cases):** `gblur_r4_rgb8` (`81.421%` exact, `100.000% <= 1` byte, `MAXERR = 1`, 5-pass odd box `(5,5,7,7,7)` matching Photoshop 16-bit 1D impulse within `1/32768`), `highpass_r3_rgb8` (`78.149%` exact, `100.000% <= 1` byte, `MAXERR = 1`, 5-pass odd box `(3,5,5,5,5)`), `huesat_master_rgb8` (`55.859%`, `MAXERR = 2`), `vibrance_rgb8` (`43.359%`, `MAXERR = 48`), `mblur_a45_d8_rgb8` (`35.034%`, `MAXERR = 79`), `levels_rgb16` (`6.274%`, `MAXERR = 142/65535`), `colorbal_mid_rgb8` (`1.587%`, `MAXERR = 23`), `huesat_colorize_rgb8` (`0.024%`, `MAXERR = 2`).
- **Photoshop `27.2.0` Lab `OCIO` PSD import fix (`PSDCodec.swift`):** Accepts Photoshop's neutral unmanaged `OCIO` block (`Knd = "none"`, empty `display`/`view`) on `.lab` documents while continuing to reject active OpenColorIO configs.
- **Automated tests added:** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Wave3GaussianUSMMotionBlurLevelsAndCurves16Exact` and `Phase2ImagingTests.testLabPSDAllowsPhotoshop27_2_0NeutralUnmanagedOCIOBlock`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,431,248` bytes / `99.59 MiB`, SHA-256 `3a349513e373441a628f868b5d56c1a30275e09614ca652ed21ec3549b142b2f`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`147,574,512` bytes, SHA-256 `dcaffd24c780cbfc20e9ba4c07188d4dd476cfcec2e0aaadda3e87085e1dee97`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`176,202` bytes, SHA-256 `697aa5e818ccb49d2d1a7d9734ae84fafe6037035c9dd66790535ff886d74319`)
  - Intel under Rosetta (`x86_64`): passed (`175,381` bytes, SHA-256 `bbfe4aecd80b73ca42d00c71607a5dd3ce7af2632312b9a8d7393db9aa6e7835`)

## Qualification boundaries

- **Full regression:** 6,636 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 interruptions on Apple Silicon (`arm64`).
- **Unverified / open:** physical Intel hardware execution, macOS 14 runtime execution, live Adobe Firefly Services cloud credentials, and the 16 open `<99%` cases across the 119-case live Photoshop `27.2.0` pixel-oracle corpus documented in `OUTPUT_PARITY_AUDIT.md`.
