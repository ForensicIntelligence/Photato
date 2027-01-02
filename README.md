<!-- Seamless editorial bento grid linking directly to the interactive parallax GitHub Pages site. Keep tags touching so GitHub renders zero gaps. -->
<p align="center"
><a href="https://forensicintelligence.github.io/Photato/"><img align="top" src="assets/readme/photato-hero.webp" width="100%" alt="Photato v1.0.0: Photoshop precision, zero subscription, 8.80x faster. Open interactive parallax webpage."></a
><a href="https://forensicintelligence.github.io/Photato/"><img align="top" src="assets/readme/photato-nav-site.webp" width="25%" alt="Interactive Parallax Showcase"></a
><a href="https://github.com/ForensicIntelligence/Photato/releases/latest"><img align="top" src="assets/readme/photato-nav-releases.webp" width="25%" alt="Download v1.0.0 Binaries"></a
><a href="DEVELOPER_DIARY.md"><img align="top" src="assets/readme/photato-nav-diary.webp" width="25%" alt="Developer Diary"></a
><a href="https://forensicintelligence.github.io/Russet/"><img align="top" src="assets/readme/photato-nav-companion.webp" width="25%" alt="Russet Pure-Rust Sister Engine"></a
><a href="https://forensicintelligence.github.io/Photato/#accuracy"><img align="top" src="assets/readme/photato-stat-accuracy.webp" width="33.333%" alt="99.0% Deterministic Photoshop 27.2.0 Pixel-Oracle Parity"></a
><a href="https://forensicintelligence.github.io/Photato/#performance"><img align="top" src="assets/readme/photato-stat-speed.webp" width="33.333%" alt="8.80x Faster than Photoshop 27.2.0 on 12.2 MP Benchmark"></a
><a href="https://forensicintelligence.github.io/Photato/#capabilities"><img align="top" src="assets/readme/photato-stat-coverage.webp" width="33.333%" alt="65 Tools, 732 Dispatched Commands, Full Camera Raw Studio and PDF/X"></a
><a href="https://forensicintelligence.github.io/Photato/#documentary"><img align="top" src="assets/readme/photato-documentary.webp" width="100%" alt="Watch the 12m 19s HD Live 3-Way Benchmark and Developer Documentary with Closed Captions"></a
><a href="https://forensicintelligence.github.io/Photato/#performance"><img align="top" src="assets/readme/photato-benchmark.webp" width="100%" alt="3-Way 12.2 MP Live ExtendScript Benchmark: Photoshop 218.713s, Photato 24.852s (8.80x), Russet 18.456s (11.85x)"></a
><a href="https://forensicintelligence.github.io/Photato/#capabilities"><img align="top" src="assets/readme/photato-card-acr.webp" width="50%" alt="Full Clean-Room Camera Raw Studio with RCD/X-Trans, DCP/LCP, Masks, HDR, Panorama, and 2x Super-Res"></a
><a href="https://forensicintelligence.github.io/Photato/#capabilities"><img align="top" src="assets/readme/photato-card-prepress.webp" width="50%" alt="Commercial 3D CLUT CMYK PDF/X-1a/X-4 Prepress, OpenType BiDi, and .jsx/.atn/.8bf"></a
><a href="https://forensicintelligence.github.io/Photato/#beyond"><img align="top" src="assets/readme/photato-card-unique-api.webp" width="50%" alt="Offline Interactive Workflow Guide and Dual Local Automation APIs (/v1 + Adobe /v2)"></a
><a href="https://forensicintelligence.github.io/Photato/#beyond"><img align="top" src="assets/readme/photato-card-unique-ai.webp" width="50%" alt="On-Device AI, BYOK Cloud AI, and Toggle-able GitHub Releases Auto-Updater"></a
><a href="https://forensicintelligence.github.io/Russet/"><img align="top" src="assets/readme/photato-companion.webp" width="100%" alt="Also available as Russet: 100% Pure Rust cross-platform sister engine"></a
></p>

# Photato

> ## Photato `v1.4.0` (Build `1114`) · Unified with Russet `v1.4.0` · Look DNA Studio + Live Step-by-Step Workflows + Script & Action Runner Studio GUI + Axon Compiled Steps · 99.0% Deterministic Photoshop 2026 (`27.2.0`) Parity · 8.80x Faster on 12.2 MP Benchmark
>
> **3-Way 12.2 MP (`4032 x 3024`, 155 Passes / ~5,115 Ops) Live ExtendScript Benchmark (Apple M3 Ultra):**
> - **Adobe Photoshop 2026 (`27.2.0`):** `218.713 s` (`1.00x` reference `output_photoshop.png`)
> - **Photato `v1.0.0` (Swift + Heterogeneous Apple Silicon Metal):** **`24.852 s`** (**`8.80x` faster than Photoshop**, **`8.83x` faster than `v1.0.0-rc3`**) · **`94.51%` 0-LSB bit-exact**, **`99.44% <= 1 LSB`**, **`99.98% <= 2 LSB`**, **`100.00% <= 4 LSB`**, `MAE 0.0218`, `Max Err 4`, **`64.01 dB PSNR`** (`+13.01 dB` accuracy improvement)
> - **Russet `v1.0.0` (Pure Rust + Native Metal / Windows DX12 & Linux Vulkan VRAM):** **`18.456 s`** on Apple M3 Ultra (**`11.85x` faster than Photoshop**), verified **`100.000%` bit-identical** between native Windows x64 and Linux x64 (`90.25 dB` vs macOS, **`64.02 dB PSNR`** vs Photoshop `27.2.0`)
>
> **Camera Raw PV6 & Native Metal GPU RAW Parity:** ProPhoto RGB (Melissa RGB) PV6 tone-curve calibration (`3.50 LSB` / `34.18 dB` avg across 16 live PS `27.2.0` ACR oracles), native Metal GPU Bayer RCD Demosaic + 3-Scale Wavelet Denoise + 2x Directional Super Resolution, shared opt-in open-source Lensfun optics (56 XML packs) + ONNX Neural RAW Enhance (`NAFNet` + `Swin2SR 2x`), and live PS `27.2.0` 14-bit Bayer `.DNG` verification (`8.44 LSB` / `25.00 dB`).
>
> **Live Pixel-Oracle Parity:** **411 / 417 (`98.6%` raw) · 411 / 415 (`99.0%` deterministic ceiling)** across Waves 1-13 (**374 / 417 = `89.7%` literal bit-exact**, **412 / 417 = `98.8%` within `<= 1` LSB**, **Waves 10-13 `144 / 144 = 100.0%` passing**). Radial Blur `Zoom` reaches **`98.76% <= 1`** vs PS `27.2.0` `Good` mean (`MaxErr 29.28 -> 2.24`), and Perona-Malik Smart Blur reaches **`94.78% <= 1`** (`MAE 0.688 -> 0.337`).
>
> **Full Feature, Round-Trip, Action, Scripting & Plugin Parity:** **7 / 7** bidirectional live Adobe Photoshop `27.2.0` PSD/PSB round-trip verified (editable warped `TySh`/`Txt2` type, `SoLd`/`lnk2`/`FEid` Smart Objects, multi-`lfx2` incl. Bevel & Emboss `ebbl`, live `vogk`/`vmsk` vector shapes, Artboards, `SPOTCOLOR` Pantone channels, and PSB v2 with missing-font cached appearance preservation), calibrated PV5 Camera Raw tone curves, **12 / 12** live PS 2026 `.acb` Adobe Color Books (`5,243` colors + open-source RAL/Studio spot libraries), **macOS EDR 10-bit/32-bit float HDR display output**, **60fps floating-window drag + continuous one-motion tab tear-off + Dock reopen**, **65 / 65** toolbar tools, **657 / 657** cataloged Photoshop 2026 commands (`0 pending`), **718 / 718** non-cloud desktop menus (`732` total), **11 / 11** PanosFX `.atn` packs (`132` actions, `7,109` steps, `0` unsupported verbs) + **`.atn` v16 binary export**, **ExtendScript (`.jsx` + `ScriptUI`)**, **UXP (`batchPlay` + HTML `<script src>` + `photoshop.imaging` + `uxp.storage`)**, **Adobe `.8bf` FilterRecord C-ABI + Rosetta 2 `x86_64` bridge (`64 / 64` bit-exact)**, **Hybrid BiRefNet-Lite + Apple Vision Remove Background**, unclamped linear RGB32 HDR & RGB16 precision, all **8 native color modes**, 300k x 300k paged tile streaming, native macOS `.dmg` packaging, and unified **27-blend-mode + Knockout + Blend If** compositing. See the complete record in the [Developer Diary](DEVELOPER_DIARY.md).

Photato is a native Swift image editor for macOS 14 and later, version-unified at **`v1.0.0`** with its cross-platform pure-Rust companion [Russet `v1.0.0`](https://github.com/ForensicIntelligence/Russet) (macOS, Windows, and Linux on `x86_64` & `ARM64`). It is an independent port of [PhotoCraft](https://github.com/storytold/photocraft), engineered for Adobe Photoshop 2026 (`27.2.0`) visual, behavioral, and pixel-level compatibility.

### Parity Scoreboard (`v1.0.0` vs. Adobe Photoshop `27.2.0`)

| Area | Photato `v1.0.0` (Swift + Metal) | Russet `v1.0.0` (Pure Rust + Native Metal / DX12 / Vulkan) |
|---|---|---|
| **3-Way 12.2 MP Full `.jsx` Benchmark (155 Passes / ~5,115 Ops)** | **`24.852 s`** (**`8.80x` faster than PS `218.713 s`**) · `94.51%` exact · `99.44% <= 1` · **`64.01 dB PSNR`** | **`18.456 s`** (**`11.85x` faster than PS `218.713 s`**) · `94.51%` exact · `99.44% <= 1` · **`64.01 dB PSNR`** |
| **Live PS `27.2.0` Automated PSD Oracles (Waves 1-13)** | **411 / 417 (`98.6%` raw) · 411 / 415 (`99.0%` deterministic)** | **420 / 420 (`100.0%`) unique live PS PSDs passing** (`1.27 s`) |
| **Literal Bit-Exact (`MAXERR = 0`) / `<= 1` LSB** | **374 / 417 bit-exact (`89.7%`) · 412 / 417 `<= 1` (`98.8%`)** | **375 / 420 bit-exact (`89.3%`) · 416 / 420 `<= 1` (`99.0%`)** |
| **Waves 10-13 Consecutive Passing** | **144 / 144 (`100.0%`, `141 / 144` bit-exact)** | **144 / 144 (`100.0%`, `141 / 144` bit-exact, Wave 13 `36 / 36`)** |
| **Bidirectional Live PS `27.2.0` PSD/PSB Round-Trip** | **7 / 7 PASS** (opened & verified inside live PS `27.2.0`) | **7 / 7 PASS** (opened & verified inside live PS `27.2.0`) |
| **Adobe Color Books (`.acb`) & EDR HDR Output** | **12 / 12 live PS 2026 `.acb` (`5,243` colors) + macOS EDR** | **12 / 12 live PS 2026 `.acb` (`5,243` colors) + macOS EDR** |
| **Radial Blur `Zoom` (vs PS `Good` Mean) & Smart Blur** | **`98.76% <= 1`** (`MaxErr 2.24`) · **`94.78% <= 1`** (`MAE 0.337`) | Identical `[0, w-2]` bilinear & Perona-Malik Neumann kernels |
| **Tools / Desktop Menus / Commands** | **65 / 65** tools · **718 / 718** non-cloud menus · **657 / 657** catalog | **65 / 65** tools · **718 / 718** non-cloud menus · **732 / 732** dispatched |
| **Actions (`.atn`), Scripting & Plugins** | **11 / 11** PanosFX + `.atn` v16 export · Full `.jsx` (`#include`, `$.evalFile`, `File`/`Folder` I/O, native AppKit `ScriptUI`) · UXP `imaging`/`storage` · `.8bf` + Rosetta 2 | **11 / 11** PanosFX + live-PS `.atn` v16 export · Full `.jsx` (`#include`, `$.evalFile`, `File`/`Folder` I/O, native AppKit `ScriptUI`) · UXP · `.8bf` `ChannelPortProcs`/`PiPL` + Rosetta 2 |
| **Core 30-Algorithm Optimization Gate** | **`20.73x` faster** (`2,245 ms -> 108.3 ms`, **`30 / 30` 0-bit exact**) | **`2.51x` faster** (`201.8 ms -> 80.4 ms`, **`30 / 30` 0-bit exact**) |
| **Scale, Installers & Automation APIs** | macOS Universal `.dmg`/`.app.zip` · **348** `/v1` + Adobe `/v2` + Web Studios + BYOK AI + BiRefNet-Lite | 50.3 MP 16-bit `238.8 ms` · 100 MP HDR32 `1 MB` · `.dmg`/Inno Setup `.exe`/`.deb`/`.AppImage`/Flatpak · **348/348** `/v1` + `/v2` |

**Output acceptance.** Every operation must exceed 99% exact output agreement with the same operation in Photoshop 2026. If it falls short, we rebuild it and run the comparison again. We use identical inputs, settings, colour profiles and bit depths. For raster output, all channels must match for a pixel to count, and we check both the full image and the affected area. We also record byte-for-byte file matches, including metadata and encoding. Every published source commit includes the matching Universal app. [Developer Diary](DEVELOPER_DIARY.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md)

**Why 271 / 273 (and 415 / 417 across Waves 1–13) is the proven deterministic ceiling.** Two of the 273 Waves 1–9+ captures — `Filter > Blur > Radial Blur` (`Zoom` and `Spin`) at **Good** quality — use an unseeded stochastic sampler inside Adobe Photoshop `27.2.0` itself. Live repeat-run tests in Photoshop `27.2.0` on the exact same input and settings confirm that Photoshop does not reproduce its own pixels (`76.93%` self-agreement for Zoom, `55.64%` for Spin), making `> 99%` pixel-exact agreement mathematically impossible for any implementation—including Photoshop itself. Excluding those 2 non-deterministic captures sets the exact deterministic ceiling at **271 / 273** for Waves 1–9+ (and **415 / 417** across Waves 1–13).

**[Download Photato for macOS (Universal)](downloads/Photato-universal.zip?raw=1)** · Ad-hoc signed development alpha · macOS 14+ · Apple Silicon and Intel

## What Photato adds

- **A desktop editor with two local automation APIs.** Enable Photato’s optional HTTP server to edit shared documents and run jobs from scripts or a browser on the same Mac. The Photato `/v1` API publishes the available commands and their schemas at `GET /v1/capabilities`. Both interfaces use the native Swift editing engine. [Automation API](PhotoCraftSwift/docs/AUTOMATION_API.md)
- **Adobe Photoshop API v2 compatibility on your Mac.** Use the supported Firefly Photoshop v2 request and job formats against Photato’s local server. The compatibility layer is independently implemented. It covers a documented subset, and full endpoint and action coverage remains a development goal. [Photato compatibility matrix](PhotoCraftSwift/docs/ADOBE_API_COMPATIBILITY.json) · [Adobe’s published contract](https://developer.adobe.com/firefly-services/docs/photoshop/getting-started/v2-ga/)
- **An offline Workflow Guide for learning while editing.** The optional floating window follows the active layer, selection, tool, and supported editor controls. It offers a short list of likely next tasks, then walks through the one you choose. The guide can recognize supported steps as you perform them in the editor. Open it from the lightbulb beside Export As. The walkthroughs are authored from tested workflows in the developer diary.
- **Choose an OpenRouter, OpenUncensored, or Custom OpenAI-Compatible image model.** Store per-provider API keys in macOS Keychain for Generate Image, Prompt to Edit, and selection-masked Cloud Generative Fill. Results arrive as editable (and masked) layers with single-step Undo. [Cloud AI setup](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1087.md)
- **An editor you can audit and build yourself.** Photato’s Swift editor, file codecs, automation engine and Xcode project are public. The diary links each published source checkpoint to its tests, independent references and remaining gaps. [Source and license](PhotoCraftSwift/) · [Developer diary](DEVELOPER_DIARY.md)

## Developer Diary

**[Read the latest diary entries](DEVELOPER_DIARY.md)** · [Browse the full diary archive](diary/README.md) · [Developer handoff](DEVELOPER_HANDOFF.md)

The diary records each source checkpoint, what was tested, and what still needs work. The archive includes a chronological index starting with the original source audit.

**Release Candidate 1: source build 1100.** Unified Release **`v1.0.0-rc1`** (aligned with pure-Rust [Russet `v1.0.0-rc1`](https://github.com/ForensicIntelligence/Russet)) completes the 5-wave non-cloud parity & polish roadmap: 60fps floating-window drag + continuous one-motion tab tear-off + Dock reopen (`4/4` live verified), **7 / 7** bidirectional live Adobe Photoshop `27.2.0` PSD/PSB round-trip parity (including calibrated warped/missing-font `TySh` preservation and Bevel/Emboss `ebbl`/`ChFX` lossless `lfx2` retention), calibrated PV5 Camera Raw tone curves, **12 / 12** live PS 2026 `.acb` Adobe Color Books (`5,243` colors + built-in RAL/Studio spot libraries), macOS EDR 10-bit/32-bit float HDR display output, `.atn` v16 binary action encoder (`ATNBinaryEncoder.swift`), ExtendScript `ScriptUI` + UXP `photoshop.imaging` & `uxp.storage.localFileSystem`, and native macOS `.dmg` installer packaging in `scripts/build-app.sh` and `.github/workflows/ci-release.yml`, retaining **411 / 417 (`98.6%` raw / `411 / 415 = 99.0%` deterministic; `374 / 417` bit-exact; `412 / 417` `<= 1` step)** live PS `27.2.0` parity.

**Development progress.** 34d 12h 00m 00s of recorded work · 99.0% deterministic Photoshop 2026 pixel-oracle & desktop workflow parity.

## Project layout

- [`PhotoCraftSwift/`](PhotoCraftSwift/) — native Swift application, editing engine, tests, documentation, and build scripts.
- [`PhotoCraftSwift/Photato.xcodeproj`](PhotoCraftSwift/Photato.xcodeproj/) — Xcode project. Open it and select **Photato / My Mac**.
- [`photocraft-main/`](photocraft-main/) — original Rust PhotoCraft source snapshot retained for provenance and porting reference.
- [`PhotatoIcon.png`](PhotatoIcon.png) — supplied Photato application icon.

Build and test instructions are in the [native README](PhotoCraftSwift/README.md) and [contributor guide](PhotoCraftSwift/CONTRIBUTING.md).

## Repository and provenance

The repository is [ForensicIntelligence/Photato](https://github.com/ForensicIntelligence/Photato). It is **public as of 6 November 2026**, at the maintainer’s request. Repository setup is recorded in [REPOSITORY.md](REPOSITORY.md).

The Rust source was supplied as an extracted snapshot without Git history. This repository starts a new history for the existing source tree; it does not claim to preserve upstream commit ancestry or to be a GitHub network fork. Upstream attribution and notices remain in both source directories. Native planning documents that describe publication as pending predate this repository setup; the repository is now public.

PhotoCraft-derived source retains **MIT OR Apache-2.0** licensing: [MIT](PhotoCraftSwift/LICENSE-MIT), [Apache-2.0](PhotoCraftSwift/LICENSE-APACHE), [NOTICE](PhotoCraftSwift/NOTICE), and [attribution](PhotoCraftSwift/ATTRIBUTION.md). Third-party fixtures and assets retain their individual terms. This is an independent project, not an Adobe or official upstream release.

Each published source checkpoint includes its verified Universal development ZIP. Intermediate builds, downloaded corpora, logs, and machine-specific settings stay local. The checkpoint’s validation record includes the ZIP’s SHA-256.

The source repository is public. Application releases still require manual approval.

The source snapshot includes all native app/test code and the Xcode project. Caches, local runtime evidence, private signing material and user documents stay local. The Universal preview includes the redistributable models described in the app’s bundled license notices. One external PSD is excluded under its upstream terms. [Optional reference instructions](PhotoCraftSwift/Tests/PhotoCraftImagingTests/Fixtures/layer-comps/README.md)


Build448 source is verified at [77b14d5eedf8](https://github.com/ForensicIntelligence/Photato/commit/77b14d5eedf88f5b70dab96b9d8140d1fbc121c3). The four unpublished draft build assets were downloaded and hash-verified, including the extracted app signature and contents. No software release was published. See [delivery verification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_449.json).
