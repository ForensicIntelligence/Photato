# Source Publication 1095 — Photato v0.8.1 (Unified with Russet v0.8.1)

**Date:** 2026-12-20  
**Version:** `0.8.1` (Source Build `1095`, unified with [Russet `v0.8.1`](https://github.com/ForensicIntelligence/Russet))  
**Preview Archive:** `downloads/Photato-universal.zip` (`84.25 MiB`, Universal `arm64` + `x86_64`, macOS `14.0+`, ad-hoc signed)  
**Archive SHA-256:** `8b41af3595daec0917cde3171f432c119968878561a2913fad7fcf97ba96a937`

## Highlights (Steps 1094 – 1095)

1. **Unified Versioning (`v0.8.1`):** Aligned Photato (`v0.8.1`, Build `1095`) and pure-Rust Russet (`v0.8.1`) on a single shared version line across macOS, Windows, and Linux.
2. **Final Holdout & Plugin Bridge Closure (Step 1094):**
   - Calibrated **Radial Blur** (`Draft` / `Good` / `Best`) to Photoshop `27.2.0`'s exact `[0, w-2] x [0, h-2]` bilinear clamp (`Zoom` max error vs PS `Good` mean cut `29.28 -> 2.24`, **`98.76% <= 1`**).
   - Upgraded **Smart Blur** (`Low` / `Medium` / `High`) to per-channel Perona-Malik edge-gated anisotropic diffusion with `1..W-2, 1..H-2` Neumann border copy (`w5/smart_blur_r3_t25_rgb8` rose to **`94.78% <= 1`**, MAE halved `0.688 -> 0.337`).
   - Shipped the out-of-process **Rosetta 2 `x86_64` `.8bf` plugin worker bridge (`--run-8bf-worker`)**, live-verified by compiling a real `x86_64`-only C Adobe Filter SDK `.8bf` binary and achieving `64 / 64` bit-exact pixels.
   - Shipped **Photoshop ExtendScript (`.jsx`)**, **UXP (`batchPlay` + HTML `<script src>` / inline loader + shared Photato/Russet discovery)**, **Hybrid Remove Background & Select Subject** (MIT BiRefNet-Lite CoreML + Apple Vision + Uniform Backdrop Counter Punch-Out), exact clipboard/New-from-Clipboard sizing, fast parallel file open, tab tear-off & redocking, zoom-calibrated scrollbars, and negative Vibrance calibration.
3. **macOS 27 Interactive UX Fix & 3-Way Live Parity Proof (Step 1095):**
   - Fixed macOS 27 `NSPanel` sizing in `DocumentPreviewPanels.swift` (`host.preferredContentSize = size` + explicit `window.setContentSize(size)` + canvas-aligned placement) so floating `Hue/Saturation`, `Levels`, `Curves`, and filter preview panels always open full-size.
   - Verified simultaneous live interactive parity across Adobe Photoshop `27.2.0`, Photato `v0.8.1`, and Russet `v0.8.1` (Brush drawing + 50% stroke opacity ceiling, Eraser sculpting, optical Blend Modes, Clone Stamp + live `+` tracking crosshair, and live Hue/Saturation + Levels grading).

## Verified Parity Ledger

| Metric | Verified Result |
|---|---|
| Live Photoshop `27.2.0` 417-Capture Corpus (Waves 1–13) | **411 / 417 (`98.6%` raw) · 411 / 415 (`99.0%` deterministic)** |
| Literal `100.000%` Bit-Exact Captures (`MAXERR = 0`) | **374 / 417 (`89.7%`)** |
| `100.000%` Within `<= 1` LSB Step | **412 / 417 (`98.8%`)** |
| Waves 10–13 Consecutive Passing | **144 / 144 (`100.0%`, 141 / 144 bit-exact)** |
| Radial Blur `Zoom` vs PS `27.2.0` `Good` Mean | **`98.76% <= 1`** (`MaxErr 29.28 -> 2.24`) |
| Smart Blur `w5/smart_blur_r3_t25_rgb8` | **`94.78% <= 1`** (`MAE 0.688 -> 0.337`) |
| Toolbar Tools | **65 / 65 (`100%`)** across all 21 Adobe tool groups |
| Desktop Menu Commands | **718 / 718** non-cloud live (`732` incl. 14 Adobe CC placeholders) |
| Cataloged Command Matrix | **657 / 657 (`100%`)** |
| Adobe `.atn` Action Compatibility | **11 / 11** PanosFX packs (`132` actions, `7,109` steps, `0` unsupported verbs) |
| Plugin & Scripting Hosts | **ExtendScript (`.jsx`)**, **UXP (`batchPlay` + HTML)**, **`.8bf` native + Rosetta 2 `x86_64`** |
| Core 30-Algorithm Optimization Gate | **`20.73×` faster** (`2,245 ms -> 108.3 ms`, **`30 / 30` 0-bit SHA-256 exact**) |
| Companion Rust Port ([Russet `v0.8.1`](https://github.com/ForensicIntelligence/Russet)) | **`130 / 130` live PS `27.2.0` PSD oracles (`113 / 130` bit-exact)** |

[Machine-readable receipt](SOURCE_PUBLICATION_1095.json) · [Development record](DEVLOG.md#dev-step-1095)
