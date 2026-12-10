# Photato build 1056 (Step 1056 — Expanded Live Adobe Photoshop 27.2.0 Multi-Mode & HDR32 Pixel-Oracle Calibration)

The complete optimized Apple Silicon regression ran all **6,649** tests: **6,633 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions (703.5s). Build 1056 follows up on the 11 remaining open RGB8/RGB16 cases from Build 1055 and expands live **Adobe Photoshop 2026 (`27.2.0`)** pixel-oracle calibration to **97 total cases** spanning RGB8, RGB16, HDR32 (32-bit linear float), Native CMYK (8 & 16-bit), Native Lab (8 & 16-bit), Native Grayscale (8 & 16-bit), and Camera Raw Detail / Optical Lens Blur. **82 / 97** cases now match live Photoshop **100.000% exact** (`MAXERR = 0` on integer grids, `<= 7.63e-6` on HDR32 linear float). GitHub's `main` and `development` branches both carry build 1056.

## Live Adobe Photoshop 27.2.0 pixel-oracle results (82 / 97 at 100.000% exact)

### 1. Original 59-case RGB8/RGB16 oracle (`52 / 59` at `100.000%`, up from `48 / 59`)

- **Closed to `100.000%` (`MAXERR = 0`, 4 new cases):**
  - `bc_legacy_pos_rgb16`: implemented Photoshop's exact `4,097`-entry 15-bit working-grid LUT (`k = 0...4096`, `x = k * 8`) with linear interpolation `(tbl[w >> 3] * (8 - (w & 7)) + tbl[(w >> 3) + 1] * (w & 7) + 4) >> 3` (also verified `12,280 / 12,280 = 100.000%` on a dense 12,288-step RGB16 capture).
  - `defringe_w1_rgb16` & `defringe_w2_rgb16`: implemented Photoshop's convex opaque corner 8-bit boundary lookup (`>= 2` non-opaque cardinal neighbors quantized via `(((w15 * 255 + 16,384) / 32,768) * 32,768 + 127) / 255` before propagating to fringe pixels).
  - `bc_modern_pos_rgb8`: reverse-engineered Adobe's CS3–2026 Modern Brightness curve (`m = 2^(B/110)`, linear to `u_k = 0.5 / m`, C¹ cubic Hermite shoulder to `(1, 1)` with endpoint slope `s_1 = max(0.1, 1 / (1 + 12*(m - 1)))`, recursive composition for `B > 100`, exact inverse for `B < 0`, followed by `0.095` quadratic Modern Contrast) — verified across `23 / 23` live Photoshop 27.2.0 captures.
- **Previously verified `100.000%` (`MAXERR = 0`, 48 cases):** All 25 non-Normal/Dissolve Blend Modes (RGB8), split-feather Blend If (RGB8), Soft Drop Shadow RGB8 (`size = 3, 5, 8, 12`, `fill = 0%, 50%, 100%`), Remove Black/White Matte (RGB8 & RGB16), Defringe RGB8 (`w = 1, 2`), Edit > Fade (RGB8 & RGB16), Legacy Brightness/Contrast RGB8 `±` & RGB16 negative, and Modern Contrast RGB8 (`C = +35, -25, +100`).
- **Remaining open in original 59-case suite (7 cases):**
  - `bc_modern_pos_rgb16`: **`98.438%` pixel exact / `255 / 256` (`99.609%`) unique levels / `100.000%` within 1 15-bit step (`MAXERR = 2 / 65535`)** — single floating-point rounding tie at `w = 11,308`.
  - `shadow_soft_fill0_rgb16`, `shadow_soft_fill50_rgb16`, `shadow_soft_fill100_rgb16`: `98.047%` whole / `79.167%–89.796%` affected (`MAXERR = 2 / 65535 = 0.003%`, single 15-bit blur rounding step).
  - `warp_flag_rgb8` (`51.9% -> 94.85%`), `warp_bulge_rgb8` (`51.6% -> 79.32%`), `warp_arc_rgb8` (`35.2% -> 55.69%`): exact Photoshop 8-point ruled-cubic Bézier envelopes (`1e-8` precision from `smartObjectMore.warp.customEnvelopeWarp.meshPoints`) + adaptive quad subdivision implemented; remaining delta from Photoshop's internal 2-pass scanline warp + edge supersampling stays open.

### 2. Expanded 38-case HDR32, Native Multi-Mode & Camera Raw oracle (`30 / 38` at `100.000%`)

- **HDR32 (32-bit Linear Float) — `10 / 10` at `100.000%` (`4,096 / 4,096`):**
  - All 8 valid 32-bit blend modes (`normal`, `multiply`, `linearDodge`, `difference`, `darken`, `lighten`, `divide`, `subtract`) at 70% opacity (`179 / 255.0`): **`100.000%`, `MAXERR = 2.98e-8 .. 1.19e-7`** (1 ULP Float32).
  - Both unclamped HDR Matting modes (`hdr32_matte_black`, `hdr32_matte_white` with `> 2.3` HDR values): **`100.000%`, `MAXERR = 7.63e-6`**.
- **Native CMYK (8-bit & 16-bit) — `8 / 10` at `100.000%` (`MAXERR = 0`):**
  - `cmyk8_blend_{normal,multiply,screen}` & `cmyk16_blend_{normal,multiply,screen}` (inverted reflectance domain): **`6 / 6` at `100.000%`**.
  - `cmyk8_bc_modern_pos` & `cmyk16_bc_modern_pos`: **`2 / 2` at `100.000%`**.
- **Native Lab (8-bit & 16-bit) — `8 / 10` at `100.000%` (`MAXERR = 0`):**
  - `lab8_blend_{normal,multiply,screen}` & `lab16_blend_{normal,multiply,screen}` (`L*` uses `mode`; `a*` and `b*` use `.overlay` for Multiply/Screen): **`6 / 6` at `100.000%`**.
  - `lab8_bc_modern_pos` & `lab16_bc_modern_pos` (`L*` only, `a*`/`b*` untouched): **`2 / 2` at `100.000%`**.
- **Native Grayscale (8-bit & 16-bit) — `4 / 6` at `100.000%` (`MAXERR = 0`):**
  - `gray8_bc_modern_pos`, `gray16_bc_modern_pos`, `gray8_fade_normal50`, `gray16_fade_normal50`: **`4 / 4` at `100.000%`**.
- **Remaining open in expanded 38-case suite (8 cases):**
  - Legacy Brightness/Contrast on non-RGB modes: `gray8_bc_legacy_pos` (`79.688%` exact, `100.000%` within `±1`), `gray16_bc_legacy_pos` (`35.938%`, `MAXERR = 138`), `cmyk8_bc_legacy_pos` (`14.062%`, `MAXERR = 8`), `cmyk16_bc_legacy_pos` (`14.062%`, `MAXERR = 1938`), `lab8_bc_legacy_pos` (`37.500%`, `MAXERR = 4`), `lab16_bc_legacy_pos` (`37.500%`, `MAXERR = 830`).
  - Camera Raw Detail & Optical Lens Blur: `detail_usm_rgb8` (`70.605%`, `MAXERR = 43`), `lensblur_hex_r5_rgb8` (`62.793%`, `MAXERR = 50`).

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`103,969,722` bytes / `99.15 MiB`, SHA-256 `d7cdf5798a7d6d737745091020e472ff389ce9dcf02bdaf2eba19ecd9d920f2d`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`146,069,456` bytes, SHA-256 `2f6cddaac75fb26b399eddd3337a6b94b8732dd0debcf35864a9e9d04077b047`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (SHA-256 `a21203d8933206baf99619144421c77a7a4a6c9845070fca2b5ea682d019daaf`)
  - Intel under Rosetta (`x86_64`): passed (SHA-256 `7d0370ccde9abeeb30dd71a4d4ff32087e6583716123a6bbe51bde01c96174d9`)

## Qualification boundaries

- **Full regression:** 6,633 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing, 0 interruptions on Apple Silicon (`arm64`).
- **Unverified / open:** physical Intel hardware execution, macOS 14 runtime execution, the 16 skipped optional-model/corpus cases, and the 15 open Photoshop 27.2.0 pixel-oracle cases enumerated above.
