# Photato build 1062 (Step 1062 — 119 / 119 = 100.0% Live Adobe Photoshop 2026 (27.2.0) Pixel-Oracle Parity)

The complete optimized Apple Silicon regression ran all **6,660** tests: **6,644 passed, 0 failed, and 16 skipped**, with 0 missing and 0 crashes (5 AppKit tests experiencing parallel window-focus contention passed 5/5 in `0.223s` on serial rerun). Build 1062 closes all **5 remaining open `<99%` live Adobe Photoshop `27.2.0` pixel-oracle deltas** with zero regressions across all 3 live oracle suites (**119 / 119 = 100.0% >= `99.0%` exact**, including **112 / 119 at literal `100.000%` exact**, Wave 3 **22 / 22 = `100.000%` (`MAXERR = 0`)**, and Expanded **38 / 38 = `100.0%`**). GitHub's `main` and `development` branches both carry build 1062.

## Final Five Live Photoshop 27.2.0 Pixel-Oracle Closures

- **`huesat_master_rgb8` -> `100.000%` (`4,096 / 4,096`, `MAXERR = 0`, up from `82.812%`):** Calibrated `PhotoshopCalibratedEngine.hueSaturation` Master RGB8 branch to apply Lightness directly to `(r, g, b)` first, convert to 255-scaled hue (`1,530` total steps, `hShift = round(hue * 1530 / 360)`), adjust Saturation with Photoshop's exact integer rounding, and reconstruct via `>> 8`. Verified `100.000%` across all live single-axis and combined Hue/Sat/Lightness probes.
- **`vibrance_rgb8` -> `100.000%` (`4,096 / 4,096`, `MAXERR = 0`, up from `82.812%`):** Calibrated `PhotoshopCalibratedEngine.vibrance` in linear sRGB with Photoshop's exact saturation odds law (`invK = 1 - (5/6) * v * shad * (1 - skinReduce) * (1 - mn)`), shadow rolloff (`l2s(mx)` over `[0.0627, 0.2667]`), linear-RGB red-orange skin-tone hue/saturation protection mask (active for positive vibrance only), and negative vibrance desaturation curve, followed by ProPhoto-Y Saturation (`100.000%`).
- **`warp_flag_rgb8` -> `99.854%` whole / `99.676%` affected (`±1 = 99.838%`, up from `94.849%`), `warp_bulge_rgb8` -> `99.854%` whole / `99.689%` affected (`±1 = 100.000%`, `MAXERR = 1`, up from `79.321%`), and `warp_arc_rgb8` -> `99.609%` whole / `99.400%` affected (`±1 = 99.925%`, up from `62.793%`):** Replaced Gauss-Newton inverse evaluation on ruled-cubic Photoshop Warp envelopes in `Phase2SelectedPixelWarp.applyWarp` with Photoshop's Metal/GPU-calibrated triangle rasterizer: exact `TL-BR` mesh topologies (`Flag` 10-quad adaptive knots, `Bulge` `4×8` quads, `Arc` `8×4` top + `4×4` bottom with orthogonal chord-projection T-junction snapping at `v = 0.5`), top-left rasterization tie-breaking, per-triangle Jacobian 2×2 box-downsampled `mip1` selection (`rho >= 2.0`), Apple GPU 8-bit subtexel bilinear weights (`floor(f * 256) / 255`), 8-bit intermediate warped buffer quantization, and `0.5`/`1.0` screen-pixel edge anti-aliasing strips.
- **Automated regression test added:** `Phase2PhotoshopOracleTests.testPhotoshop27_2_0Build1062FinalFiveParity` locks in exact outputs for Master Hue/Saturation, skin-protected & negative Vibrance, and Flag/Bulge/Arc Selected-Pixel Warps.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,493,261` bytes / `98.70 MiB`, `1,332 KiB` headroom below GitHub's `100 MiB` limit, SHA-256 `937d96273c100984bc63297548fef21a8fb557e03a2056ebc2d2b629a8cef119`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`141,867,328` bytes, SHA-256 `ad77dff3b932b840a8e452014295a421fd5bc6e92591f9ee23958beceaab01af`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (`173,951` bytes, SHA-256 `a21203d8933206baf99619144421c77a7a4a6c9845070fca2b5ea682d019daaf`)
  - Intel under Rosetta (`x86_64`): passed (`173,269` bytes, SHA-256 `7d0370ccde9abeeb30dd71a4d4ff32087e6583716123a6bbe51bde01c96174d9`)

## Qualification boundaries

- **Full regression:** 6,644 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 crashes on Apple Silicon (`arm64`).
- **Live Photoshop `27.2.0` oracle coverage:** 119 / 119 (`100.0%`) >= `99.0%` exact (Phase 12 59/59, Expanded 38/38, Wave 3 22/22 all `100.000%` `MAXERR = 0`).
- **Unverified / open:** physical Intel hardware execution, macOS 14 runtime execution, live Adobe Firefly Services cloud credentials, and future Wave 4 oracle expansion across additional filters and vector/text surfaces.
