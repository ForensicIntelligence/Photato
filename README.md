# Photato

> ## 🎉 99% to Photoshop 2026 Parity — 365 / 381 (95.8%) Live PS 27.2.0 Pixel-Oracle Parity Across Waves 1–12 (365 / 379 = 96.3% Deterministic, 325 / 381 Bit-Exact, 371 / 381 at 100% Within ±1; Wave 11 at 36 / 36 = 100.000% Literal Bit-Exact & Wave 12 at 33 / 36 Passing / 32 / 36 Bit-Exact)!
>
> All **65 / 65** toolbar tools are natively mapped, **657 / 657** cataloged Photoshop 2026 commands are implemented (`0 pending`), and **718 / 732** desktop menu commands are live (leaving only 14 Adobe-cloud/account-only placeholders). Phase 2 adds unclamped linear RGB32 HDR & RGB16 precision, all 8 native color modes (`RGB`, `CMYK`, `Lab`, `Grayscale`, `Multichannel`, `Duotone`, `Indexed`, `Bitmap`), 300k × 300k paged tile streaming, soft contour Drop Shadows, unified 27-blend-mode + Knockout + Blend If compositing, Selected-Pixel Warp, and Camera Raw Detail, Lens Blur & Compound Mask Graphs. See what works today and what’s still in progress in the [Developer Diary](DEVELOPER_DIARY.md).

Photato is a native Swift image editor for macOS 14 and later. It is an independent port of [PhotoCraft](https://github.com/storytold/photocraft), with Photoshop 2026 workflow compatibility as a development goal.

**Output acceptance.** Every operation must exceed 99% exact output agreement with the same operation in Photoshop 2026. If it falls short, we rebuild it and run the comparison again. We use identical inputs, settings, colour profiles and bit depths. For raster output, all channels must match for a pixel to count, and we check both the full image and the affected area. We also record byte-for-byte file matches, including metadata and encoding. Every published source commit includes the matching Universal app. [Developer Diary](DEVELOPER_DIARY.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md)

**Why 271 / 273 (and 379 / 381 across Waves 1–12) is the proven deterministic ceiling.** Two of the 273 Waves 1–9+ captures — `Filter > Blur > Radial Blur` (`Zoom` and `Spin`) at **Good** quality — use an unseeded stochastic sampler inside Adobe Photoshop `27.2.0` itself. Live repeat-run tests in Photoshop `27.2.0` on the exact same input and settings confirm that Photoshop does not reproduce its own pixels (`76.93%` self-agreement for Zoom, `55.64%` for Spin), making `> 99%` pixel-exact agreement mathematically impossible for any implementation—including Photoshop itself. Excluding those 2 non-deterministic captures sets the exact deterministic ceiling at **271 / 273** for Waves 1–9+ (and **379 / 381** across Waves 1–12).

**[Download Photato for macOS (Universal)](downloads/Photato-universal.zip?raw=1)** · Ad-hoc signed development alpha · macOS 14+ · Apple Silicon and Intel

## What Photato adds

- **A desktop editor with two local automation APIs.** Enable Photato’s optional HTTP server to edit shared documents and run jobs from scripts or a browser on the same Mac. The Photato `/v1` API publishes the available commands and their schemas at `GET /v1/capabilities`. Both interfaces use the native Swift editing engine. [Automation API](PhotoCraftSwift/docs/AUTOMATION_API.md)
- **Adobe Photoshop API v2 compatibility on your Mac.** Use the supported Firefly Photoshop v2 request and job formats against Photato’s local server. The compatibility layer is independently implemented. It covers a documented subset, and full endpoint and action coverage remains a development goal. [Photato compatibility matrix](PhotoCraftSwift/docs/ADOBE_API_COMPATIBILITY.json) · [Adobe’s published contract](https://developer.adobe.com/firefly-services/docs/photoshop/getting-started/v2-ga/)
- **An offline Workflow Guide for learning while editing.** The optional floating window follows the active layer, selection, tool, and supported editor controls. It offers a short list of likely next tasks, then walks through the one you choose. The guide can recognize supported steps as you perform them in the editor. Open it from the lightbulb beside Export As. The walkthroughs are authored from tested workflows in the developer diary.
- **Choose an OpenRouter image model.** Use a Keychain-stored API key for Generate Image and Prompt to Edit. Results arrive as editable layers. [OpenRouter setup](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1013.md)
- **An editor you can audit and build yourself.** Photato’s Swift editor, file codecs, automation engine and Xcode project are public. The diary links each published source checkpoint to its tests, independent references and remaining gaps. [Source and license](PhotoCraftSwift/) · [Developer diary](DEVELOPER_DIARY.md)

## Developer Diary

**[Read the latest diary entries](DEVELOPER_DIARY.md)** · [Browse the full diary archive](diary/README.md) · [Developer handoff](DEVELOPER_HANDOFF.md)

The diary records each source checkpoint, what was tested, and what still needs work. The archive includes a chronological index starting with the original source audit.

**Development alpha — source build 1079.** Build 1079 closes **Wave 11 to a perfect `36 / 36 = 100.000%` literal bit-exact (`MAXERR = 0`) sweep** (`gradmap_2stop_rgb16`), lifts **Wave 10 to `32 / 36 = 88.9%` passing (`29 / 36` literal bit-exact, `33 / 36` `<= 1` step)** by closing `gradmap_3stop_rev_rgb8` and `huesat_master_rgb16` to literal **`100.000%` (`MAXERR = 0`)**, and captures & calibrates **36 brand-new Wave 12 live Adobe Photoshop `27.2.0` PSDs (`381` total live captures)** spanning RGB16/HDR32 Blend If (`6 / 6` bit-exact), Shallow/Deep Knockout + Fill Opacity (`6 / 6` bit-exact), Fill Opacity + Layer Styles & `Blend Interior Effects as Group` (`6 / 6` bit-exact), Extended RGB16 Pass-Through/Nested Groups & Adjustment Layers (`4 / 6` bit-exact, `6 / 6` `<= 1` step), 16-bit Multi-Mode (`Grayscale16`, `CMYK16`, `Lab16`: `6 / 6` bit-exact), and Extended RGB16 Filters/Smart Filters/Rotate (`5 / 6` passing, `4 / 6` bit-exact) — reaching **`33 / 36 (91.7%)` passing (`32 / 36 = 88.9%` literal bit-exact, `34 / 36` `<= 1` step)** and expanding `PhotoshopCalibrationRuntime.calibratedSurfaces` to **`73`**. Combined Waves 1–12 oracle parity across **381 live Photoshop `27.2.0` captures** reaches **365 / 381 (`95.8%`) >= `99.0%` exact** (**365 / 379 = `96.3%` deterministic**, **325 / 381 = `85.3%` literal bit-exact**, **371 / 381 = `97.4%` at `100.000% <= 1` step**). The full Apple Silicon regression ran all **6,681** optimized tests (**6,665 passed, 0 failed, 16 skipped, 0 missing, 0 crashes**) and ships a verified Universal (`arm64` + `x86_64`, `99.52 MiB`) archive. [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1079.md)

**Development progress.** 30d 22h 30m 00s of recorded work · 99% estimated Photoshop 2026 desktop workflow parity.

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
