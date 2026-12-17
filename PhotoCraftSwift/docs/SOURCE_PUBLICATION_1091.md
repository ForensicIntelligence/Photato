# Source Publication 1091: Halftone Pattern Dot Live PS 27.2.0 Bit-Exact Fix (411/415 = 99.0% Deterministic) & Native Noise-Type Gradients (Mirrored with Russet v0.3.0)

- **Build:** `1091` (base `1090`, commit `c7d93d3b308b0d7506e7e5535b2e928ff0fe1261`)
- **Date:** `2026-12-17`
- **Status:** Verified and published on `main` and `development` alongside pure-Rust [Russet `v0.3.0`](https://github.com/ForensicIntelligence/Russet) (which completes Waves O1, R1a, R1b, R2, and P1: 130/130 live PS 27.2.0 PSD oracle passes, unified 718/718 menu catalog, exhaustive 65/65 toolbar handlers, full Layer Style/Blur Gallery/adjustment dialog parity, native Noise-type gradients, and 369 `/v1` API commands).

## Summary of changes

- **Halftone Pattern (Dot) Live PS `27.2.0` Calibration (`PhotoshopCalibratedWave8.swift`):** Fixed `halftonePatternDot` pre-blur kernel sizing to Photoshop's exact `box(sz + 1)` (`pad = sz`, `lo = -(sz / 2)`) discovered during the Wave O1 cross-engine live PS `27.2.0` PSD pixel-oracle audit. Lifts `fg_halftone_dot_rgb8` (`size = 4`) from `11.94%` to literal **`100.000%` bit-exact (`MAXERR = 0`)**, advancing Photato's combined live Photoshop `27.2.0` parity across **417 captures (Waves 1-13)** to **411 / 417 (`98.6%` raw / `411 / 415 = 99.0%` deterministic; `374 / 417` literal bit-exact; `412 / 417` `<= 1` step)**.
- **Native Noise-Type Gradients (`Gradient.swift`, `GradientTests.swift`):** Implemented full native Photoshop Noise-type gradient evaluation (`NoiseGradientColorModel` for `.rgb`, `.hsb`, `.lab`, `NoiseGradientSpec` with roughness `0...100`, deterministic seed, channel min/max bounds, `restrictColors` gamut/saturation clamping, and `addTransparency` independent alpha noise channel, plus `GradientDefinition.noise` and `GradientRamp.sampleNoise`), algorithm-for-algorithm identical to Russet `v0.3.0`. Added `GradientTests.testNoiseGradientRGBHSBLabRestrictAndTransparency`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,762,673` bytes / `99.91 MiB`, strictly below GitHub's `100 MiB` limit, SHA-256 `a95bd83c0a3b3137c71127958b47f8391c8984c991e2d6e74cf69d57adb16eb9`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`144,294,320` bytes, SHA-256 `d6e2464b74e791ea20c091a3ad10eee6c218fbb04647ff7204e4da36b483d3e5`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,938` bytes, SHA-256 `cb96a4bcb8c36f99666c7c5d42e0a53ca759dc86c593b5a5518474a8f9380b9a`)
  - Intel under Rosetta (`x86_64`): passed (`173,231` bytes, SHA-256 `40b8736c43bdac31ec6ca44f3349f6082851f8518e30f9e6e0aba3a9a9ae4f4b`)

## Qualification boundaries

- **Regression:** **41 / 41** targeted Release tests passed (`31 / 31` `Phase2PhotoshopOracleTests` + `7 / 7` `GradientTests` [`+1` new] + `3 / 3` `RecordedGradientTests`; `0` failures, `0` crashes; full catalog **6,705** tests).
- **Live Photoshop `27.2.0` oracle coverage:** Advances to **411 / 417 (`98.6%` raw / `411 / 415 = 99.0%` deterministic; `374 / 417` literal bit-exact; `412 / 417` `<= 1` step)** across Waves 1-13.
