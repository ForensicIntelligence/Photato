# Photato build 1055 (Step 1055 — Live Adobe Photoshop 27.2.0 >99% Pixel-Oracle Calibration)

The complete optimized Apple Silicon regression ran all **6,645** tests: **6,629 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions (684.4s). Build 1055 calibrates newly implemented Phase 1 & Phase 2 kernels (`LayerMatting.swift` and `Phase2CompositingEngine.swift`) directly against **live Adobe Photoshop 2026 (`27.2.0`)** captures across 59 owned synthetic PSD cases (64×64 RGB8 & RGB16), checking strict `>99%` exact all-channel agreement on both the whole image and affected region. Exact `>99%` pass rate rose from **1 / 52** before calibration to **48 / 59 at literal 100.000% (`MAXERR = 0`)**. GitHub's `main` and `development` branches both carry build 1055.

## Live Adobe Photoshop 27.2.0 pixel-oracle results (48 / 59 at 100.000% exact)

### Verified 100.000% bit-exact (`MAXERR = 0`, 48 cases)

- **All 25 non-Normal/Dissolve Blend Modes (RGB8, 70% opacity, `opByte = 179`):** `multiply`, `screen`, `overlay`, `softLight`, `hardLight`, `colorDodge`, `colorBurn`, `linearBurn`, `linearDodge`, `difference`, `exclusion`, `darken`, `lighten`, `darkerColor`, `lighterColor`, `vividLight`, `linearLight`, `pinLight`, `hardMix`, `subtract`, `divide`, `hue`, `saturation`, `color`, `luminosity` — **102,400 / 102,400 pixels exact (`0` errors)**.
- **Split-feather Blend If (`blendif_split_rgb8`):** **100.000% (`0` errors)** using inclusive integer ramps and two-stage `This Layer` -> `Underlying Layer` pass-through attenuation.
- **Soft Drop Shadow RGB8 (`6 / 6` cases):** `size = 3, 5, 8, 12` and `fillOpacity = 0%, 50%, 100%` — **100.000% (`0` errors)** using Photoshop's exact zero-shift 2-pass symmetric integer box blur (`symmetricTwoPassBoxBlurInt`).
- **Layer Matting (`4 / 4` cases):** `Remove Black Matte` and `Remove White Matte` in both RGB8 and RGB16 — **100.000% (`0` errors)**.
- **Layer Defringe RGB8 (`2 / 2` cases):** `width = 1` and `width = 2` — **100.000% (`0` errors)**.
- **Edit > Fade (`4 / 4` cases):** `Normal 50%` and `Multiply 65%` in both RGB8 and RGB16 — **100.000% (`0` errors)**.
- **Brightness/Contrast (`6 / 9` cases):** Legacy RGB8 (`+40/+35`, `-30/-25`), Legacy RGB16 negative (`-30/-25`), and Modern Contrast RGB8 (`C = +35, -25, +100`) — **100.000% (`0` errors)**.

### Open cases remaining `<99%` exact (11 cases)

- **Defringe RGB16 (`defringe_w1_rgb16`, `defringe_w2_rgb16`):** `99.121%` whole / `96.545%` affected (`MAXERR = 64 / 65535 = 0.098%` on 36 corner-adjacent fringe pixels).
- **Soft Drop Shadow RGB16 (`shadow_soft_fill0/50/100_rgb16`):** `98.047%` whole / `79.167%–89.796%` affected (`MAXERR = 2 / 65535 = 0.003%`, single step on Photoshop's 15-bit working grid).
- **Legacy Brightness/Contrast RGB16 positive (`bc_legacy_pos_rgb16`):** `71.631%` whole (`MAXERR = 2 / 65535 = 0.003%`, single 15-bit step).
- **Modern Brightness shoulder (`bc_modern_pos_rgb8`, `bc_modern_pos_rgb16`):** `MAXERR = 3 / 255` (RGB8) and `680 / 65535` (RGB16) against Adobe's proprietary highlight-preserving brightness curve.
- **Selected-Pixel Warp (`warp_arc_rgb8`, `warp_bulge_rgb8`, `warp_flag_rgb8`):** `35.2%–51.9%` whole; requires Photoshop Bézier warp envelope + vacated-selection transparency calibration.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,951,648` bytes / `99.14 MiB`, SHA-256 `cd60bf952d5b4e5fc3fcf8bdc82f492387134bbb1f56411384df7e9bb1923bd7`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`146,019,264` bytes, SHA-256 `081f3e53194573cebdc4a2acad9981eb3174a25fddef27a57b660a36144b96cd`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (SHA-256 `a21203d8933206baf99619144421c77a7a4a6c9845070fca2b5ea682d019daaf`)
  - Intel under Rosetta (`x86_64`): passed (SHA-256 `7d0370ccde9abeeb30dd71a4d4ff32087e6583716123a6bbe51bde01c96174d9`)

## Qualification boundaries

- **Full regression:** 6,629 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 interruptions on Apple Silicon (`arm64`).
- **Unverified / open:** physical Intel hardware execution, macOS 14 runtime execution, the 16 skipped optional-model/corpus cases, the 11 open Photoshop 27.2.0 pixel-oracle cases enumerated above, and live Photoshop capture sweeps for Camera Raw Detail/Lens Blur/Mask Graphs and native CMYK/Lab/HDR32 Phase 2 operations.
