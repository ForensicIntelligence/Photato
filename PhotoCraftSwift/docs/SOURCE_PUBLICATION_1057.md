# Photato build 1057 (Step 1057 — Dual Photato /v1 & Adobe Photoshop API v2 Web Studios)

The complete optimized Apple Silicon regression ran all **6,650** tests: **6,634 passed, 0 failed, and 16 skipped**, with 0 missing (690.3s; 1 AppKit batch `app_26` interrupted during `RecoverySourceTests` and passed 27/27 on isolated retry). Build 1057 adds a zero-dependency dual **Photoshop-on-the-Web API Showcase** under `web-studio/` and embeds all four web assets directly into Photato’s built-in same-origin HTTP server (`AutomationBrowser.swift`) so users can launch either studio directly from Photato’s API endpoint with zero CORS setup. GitHub's `main` and `development` branches both carry build 1057.

## Same-origin & standalone web studios added

- **Comparison Hub (`web-studio/index.html`, served at `/` and `/index.html`):** Architectural parity matrix comparing Photato’s stateful live `/v1` document API against Adobe’s stateless asynchronous `/v2/*` batch-job API (`POST` -> `HTTP 202` -> `/v2/status/{jobId}`).
- **Photato Native `/v1` Web Studio (`web-studio/photato-api-studio.html`, served at `/photato-api-studio.html` and `/photato`):** Interactive Photoshop-style browser editor with pointer tools (`Move`, `Rect/Ellipse Marquee`, `Brush`, `Eraser`, `Fill`, `Type`, `Eyedropper`), live Layers panel (thumbnails, visibility, opacity, 16 blend modes, Drop Shadow, Remove BG, Flatten), Build 1056–calibrated Modern Brightness/Contrast, Exposure/Saturation, Gaussian Blur, Unsharp Mask, Add Noise, Matting, Edit > Fade, Undo/Redo, and a live `/v1` HTTP Wire Inspector with copyable `curl`. Auto-detects `location.origin` when served natively by Photato and works out-of-the-box in Sandbox Mode.
- **Adobe Photoshop API v2 Studio (`web-studio/adobe-api-studio.html`, served at `/adobe-api-studio.html` and `/adobe`):** Covers all 6 published Adobe v2 job endpoints (`/v2/create-composite`, `/v2/execute-actions`, `/v2/edit`, `/v2/remove-background`, `/v2/generate-manifest`, `/v2/create-artboard`) with visual builders, editable JSON payloads, Before/After split comparison viewport, async `/v2/status/{jobId}` job queue, and target switching across the built-in Job Simulator, Photato’s local v2 adapter, and Adobe Firefly Services Cloud (`https://image.adobe.io/pie/psdService`).
- **CORS-free standalone proxy (`web-studio/serve.py`):** Optional zero-dependency Python 3 server forwarding `/proxy/photato/*` and `/proxy/adobe/*` when launching outside Photato’s built-in server.
- **Automated test (`AutomationTests.testSameOriginWebStudiosServeWithoutLeakingToken`):** Verified `25 / 25` release `AutomationTests` pass, confirming HTTP 200 delivery and zero bearer-token leakage across `/`, `/index.html`, `/photato-api-studio.html`, `/photato`, `/adobe-api-studio.html`, `/adobe`, and `/studio.css`.

## Universal preview verification

- **Archive:** `downloads/Photato-universal.zip` (`104,034,729` bytes / `99.22 MiB`, SHA-256 `c442e8a9a05cd1ac7984e257c33dcd9e090c30758474132e0afbca97a910c5fe`)
- **Universal binary:** `Photato Preview.app/Contents/MacOS/Photato` (`146,315,440` bytes, SHA-256 `f7abc5ee2ac656ad7c30ce3ff3e67617385886b1336fd80fad6585a16193bd6b`, slices `arm64` + `x86_64`, `minos 14.0`)
- **Signing:** ad hoc (`codesign --verify --deep --strict` passed)
- **Offscreen workspace launches (`--snapshot`):**
  - Apple Silicon (`arm64`): passed (SHA-256 `a21203d8933206baf99619144421c77a7a4a6c9845070fca2b5ea682d019daaf`)
  - Intel under Rosetta (`x86_64`): passed (SHA-256 `7d0370ccde9abeeb30dd71a4d4ff32087e6583716123a6bbe51bde01c96174d9`)

## Qualification boundaries

- **Full regression:** 6,634 passed, 0 failed, 16 skipped (14 optional on-device CoreML diffusion/upscaling tests + 2 large-corpus responsiveness tests), 0 missing on Apple Silicon (`arm64`); 1 AppKit batch (`app_26`) interrupted during `RecoverySourceTests` and passed 27/27 on isolated retry.
- **Unverified / open:** physical Intel hardware execution, macOS 14 runtime execution, live Adobe Firefly Services cloud credentials, and the 15 open Photoshop 27.2.0 pixel-oracle cases documented in `SOURCE_PUBLICATION_1056.md`.
