# Source Publication 1093: 0-Bit-Exact Core Algorithm Optimization Pass (20.73x Faster Across 30 Calibrated Algorithms, Mirrored with Russet v0.3.2)

- **Build:** `1093` (base `1092`, commit `d897946753a767dfb144efa83b43096a8a4664bf`)
- **Date:** `2026-12-17`
- **Status:** Verified and published on `main` and `development` alongside pure-Rust [Russet `v0.3.2`](https://github.com/ForensicIntelligence/Russet) (commit `e239291`), which mirrors every verified `>= 5%` algorithmic optimization and 0-bit SHA-256 verification benchmark (`201.84 ms -> 80.35 ms`, `2.51x` faster overall, `30 / 30` `EXACT(0-bit)`, `130 / 130` live Photoshop `27.2.0` oracle cases passing).

## Summary of changes

- **`PhotoshopCalibratedEngine.swift` (16 algorithms optimized):** Parallel `O(W*H)` sliding-window integer `boxBlur` (`.u8`/`.u16`), parallel Huang sliding-column 256-bin histogram + 16-bin coarse bucket `median` & `dustAndScratches`, 256-entry Colorize & 1530-entry 6-range `hueSaturation` LUTs, parallel packed `desaturate` / `channelMixer` / `selectiveColor` / `equalize`, fused single-pass parallel `sharpenEdges` & `despeckle`, zero-alloc unrolled parallel `smartBlur`, parallel `convolve3x3Cross` / `emboss` / `findEdges` / `renderDistort` (`polarCoordinates`, `shear`, `zigzag`, `ripple`), and parallel LUT-assisted `radialBlurZoom` & `radialBlurSpin`.
- **`PhotoshopCalibratedWave8.swift` (10 algorithms & gallery helpers optimized):** Replaced `O(N log N)` full-image tuple sort in `autoColor` with parallel `O(N)` 25,501-bin integer luma bucket selection; parallelized all 5 stages of `oilPaint` with single-evaluation bilinear weights per LIC step; shared read-only dot bitmap table + 3-channel parallel `colorHalftone`; parallel packed `gradientMap`, `galleryMedianPlane` (Huang + 16-bin coarse bucket), `galleryMaxMinPlane` (separable H+V), `galleryBoxClamp`, `glowingEdges`, `halftonePatternDot`, and `plasticWrap`.
- **`PhotoshopCalibratedWave9.swift` (2 algorithms optimized):** Parallel packed separable `resize` (`.u8`/`.u16`) and lock-free `sample1DPtr` parallel `transformAffine` (`.u8`/`.u16`).
- **`Phase2CompositingEngine.swift` (1 algorithm optimized):** Parallel packed RGBA8 rows in `compositeAdvancedLayer`.
- **Deterministic Benchmark & Bit-Exactness Harness (`AlgoOptimizationBenchTests.swift`):** Captures and verifies exact SHA-256 pixel digests (`30 / 30` `EXACT(0-bit)`) and Release `-O` median timings across all 30 benchmarked algorithms (`2,245.03 ms -> 108.28 ms`, `20.73x` faster overall; individual speedups from `4.17x / +76.0%` up to `96.99x / +99.0%`).

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,795,792` bytes / `99.94 MiB`, strictly below GitHub's `100 MiB` limit, SHA-256 `10817f6a745e35fd9ee7b40f8688f69f0dc84902248b6617e0e48bf2558f16e2`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`144,327,376` bytes, SHA-256 `18263192a8c6ed1d842b74080a3c7546ed5ad2ae693ae9399be1b0efacc9525c`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,938` bytes, SHA-256 `cb96a4bcb8c36f99666c7c5d42e0a53ca759dc86c593b5a5518474a8f9380b9a`)
  - Intel under Rosetta (`x86_64`): passed (`173,231` bytes, SHA-256 `40b8736c43bdac31ec6ca44f3349f6082851f8518e30f9e6e0aba3a9a9ae4f4b`)

## Qualification boundaries

- **Regression:** Full `PhotoCraftCoreTests` Release suite passed **1,610 / 1,610** (`0` failures, `0` skips), including `AlgoOptimizationBenchTests` (`30 / 30` `EXACT(0-bit)` SHA-256 match), `Phase2PhotoshopOracleTests` (`31 / 31`), and `GradientTests` + `RecordedGradientTests` (`+1` new test, **6,707** total catalog tests).
- **Live Photoshop `27.2.0` oracle coverage:** Retains **411 / 417 (`98.6%` raw / `411 / 415 = 99.0%` deterministic; `374 / 417` literal bit-exact; `412 / 417` `<= 1` step)** across Waves 1-13.
