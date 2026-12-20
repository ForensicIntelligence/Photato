# Photato

> ## Photato `v0.8.1` (Build `1095`) — Unified with Russet `v0.8.1` · 99.0% Deterministic Photoshop 2026 (`27.2.0`) Parity
>
> **Live Pixel-Oracle Parity:** **411 / 417 (`98.6%` raw) · 411 / 415 (`99.0%` deterministic ceiling)** across Waves 1–13 (**374 / 417 = `89.7%` literal bit-exact**, **412 / 417 = `98.8%` within `<= 1` LSB**, **Waves 10–13 `144 / 144 = 100.0%` passing**). Radial Blur `Zoom` reaches **`98.76% <= 1`** vs PS `27.2.0` `Good` mean (`MaxErr 29.28 -> 2.24`), and Perona-Malik Smart Blur reaches **`94.78% <= 1`** (`MAE 0.688 -> 0.337`).
>
> **Full Feature, Action, Scripting & Plugin Parity:** **65 / 65** toolbar tools natively mapped, **657 / 657** cataloged Photoshop 2026 commands implemented (`0 pending`), **718 / 718** non-cloud desktop menu commands live (`732` total including 14 Adobe CC/account placeholders), **11 / 11** PanosFX `.atn` action packs (`132` actions, `7,109` steps, `0` unsupported verbs), **ExtendScript (`.jsx`)**, **UXP (`batchPlay` + HTML `<script src>`)**, **Adobe `.8bf` FilterRecord C-ABI** plugin host with **Rosetta 2 `x86_64` out-of-process bridge (`64 / 64` bit-exact)**, **Hybrid BiRefNet-Lite + Apple Vision Remove Background**, unclamped linear RGB32 HDR & RGB16 precision, all **8 native color modes**, 300k × 300k paged tile streaming, and unified **27-blend-mode + Knockout + Blend If** compositing. See the complete record in the [Developer Diary](DEVELOPER_DIARY.md).

Photato is a native Swift image editor for macOS 14 and later, version-unified at **`v0.8.1`** with its cross-platform pure-Rust companion [Russet `v0.8.1`](https://github.com/ForensicIntelligence/Russet) (macOS, Windows, and Linux on `x86_64` & `ARM64`). It is an independent port of [PhotoCraft](https://github.com/storytold/photocraft), engineered for Adobe Photoshop 2026 (`27.2.0`) visual, behavioral, and pixel-level compatibility.

### Parity Scoreboard (`v0.8.1` vs. Adobe Photoshop `27.2.0`)

| Area | Photato `v0.8.1` (Swift + Metal) | Russet `v0.8.1` (Pure Rust + wgpu) |
|---|---|---|
| **Live PS `27.2.0` Automated PSD Oracles (Waves 1-13)** | **411 / 417 (`98.6%` raw) · 411 / 415 (`99.0%` deterministic)** | **420 / 420 (`100.0%`) unique live PS PSDs passing** (`1.14 s`) |
| **Literal Bit-Exact (`MAXERR = 0`) / `<= 1` LSB** | **374 / 417 bit-exact (`89.7%`) · 412 / 417 `<= 1` (`98.8%`)** | **373 / 420 bit-exact (`88.8%`) · 414 / 420 `<= 1` (`98.6%`)** |
| **Waves 10-13 Consecutive Passing** | **144 / 144 (`100.0%`, `141 / 144` bit-exact)** | **144 / 144 (`100.0%`, `139 / 144` bit-exact)** |
| **Radial Blur `Zoom` (vs PS `Good` Mean) & Smart Blur** | **`98.76% <= 1`** (`MaxErr 2.24`) · **`94.78% <= 1`** (`MAE 0.337`) | Identical `[0, w-2]` bilinear & Perona-Malik Neumann kernels |
| **Tools / Desktop Menus / Commands** | **65 / 65** tools · **718 / 718** non-cloud menus · **657 / 657** catalog | **65 / 65** tools · **718 / 718** non-cloud menus · **732 / 732** dispatched |
| **Actions (`.atn`), Scripting & Plugins** | **11 / 11** PanosFX packs · `.jsx` · UXP · **`.8bf` + Rosetta 2 `x86_64`** | **11 / 11** PanosFX packs · `.jsx` · UXP · **`.8bf` + Rosetta 2 `x86_64`** |
| **Core 30-Algorithm Optimization Gate** | **`20.73×` faster** (`2,245 ms -> 108.3 ms`, **`30 / 30` 0-bit exact**) | **`2.51×` faster** (`201.8 ms -> 80.4 ms`, **`30 / 30` 0-bit exact**) |
| **Automation APIs & AI** | **348** `/v1` + Adobe `/v2` + Web Studios + BYOK Cloud AI + BiRefNet-Lite | **348 / 348** Photato `/v1` wire-compatible (`+ 369` aliases) + Adobe `/v2` + Web Studios + BYOK AI |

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

**Development alpha — source build 1095.** Unified Release **`v0.8.1`** (aligned with pure-Rust [Russet `v0.8.1`](https://github.com/ForensicIntelligence/Russet)) delivers Radial Blur `Draft`/`Good`/`Best` (`Zoom` `98.76% <= 1` vs PS `Good` mean), per-channel Perona-Malik Smart Blur (`94.78% <= 1`, `MAE 0.337`), out-of-process Rosetta 2 `x86_64` `.8bf` plugin execution (`64 / 64` bit-exact), ExtendScript (`.jsx`) + UXP (`batchPlay`/HTML) hosting, Hybrid BiRefNet-Lite + Apple Vision Remove Background, full-size macOS 27 adjustment/filter preview panels, and the `20.73x` calibrated core algorithm speedup (`30 / 30` literal 0-bit SHA-256 pixel matches), retaining **411 / 417 (`98.6%` raw / `411 / 415 = 99.0%` deterministic; `374 / 417` bit-exact; `412 / 417` `<= 1` step)** live PS `27.2.0` parity in a signed Universal (`arm64` + `x86_64`, `84.25 MiB`) macOS 14+ app bundle. [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1095.md)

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
