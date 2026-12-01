# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **954** · The 10 most recent entries, newest first.

## 2026-11-30 — Step 954 — Match Photoshop group-end records in PSD and PSB

Photato writes Photoshop-compatible structural closing records for layer groups in PSD and PSB.

The independent file audit matched all 130 group-end records in 60 exports. It checked the name, bounds, ordered channels, flags, blend header and section-divider bytes. Both Mac architectures also matched all merged colour and alpha samples in the 60 comparisons.

Rasterized child-mask samples still differ by up to one byte. The lowest affected-mask match is 99.809%. This audit covers the tested structural fields and pixels. Some other metadata differs across editors.

Both optimized Mac slices passed 927 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d33db1665d5be717273db32b385e23203eb89e66fcd4f07038ccfe27b671dd92`.

**Development progress.** 25d 5h 57m 23s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-954) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_954.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 953 — Preserve folder opacity beneath other layers

Photato preserves editable masks in reduced-opacity Pass Through folders beneath other layers and in nested or successive folders.

Both Mac architectures matched all 23,240 merged colour and alpha pixels in each of 60 Photoshop PSD and PSB comparisons. The samples cover a partially transparent top raster, hidden and translucent backdrops, and nested or successive opacity scopes.

The affected child-mask regions matched at least 99.809%. Individual differences are at most one byte. The group-end visibility flag and exact editable mask samples remain open in this build.

Both optimized Mac slices passed 926 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `273242c547914cf56bbe758102cff4e10628a782447f644b9ba1ca97007ab130`.

**Development progress.** 25d 5h 40m 53s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-953) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_953.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 952 — Keep folder masks editable over transparency

Photato preserves editable masks in reduced-opacity Pass Through folders over translucent layers and transparency.

Both Mac architectures matched all 23,240 merged colour and alpha pixels in each of 60 Photoshop PSD and PSB comparisons. The samples cover opacity at 33%, 57%, and 80%, with each of the three child masks rasterized separately and together.

The affected child-mask regions matched at least 99.790%. Individual differences are at most one byte. The group-end visibility flag, additional group arrangements and exact editable mask bytes remain open in this build.

Both optimized Mac slices passed 924 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `28904e3700318899cc89ff1be8f1f317a9e0c3732d459dfa9c1f4171ccf79a71`.

**Development progress.** 25d 5h 26m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-952) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_952.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 951 — Preserve editable masks at reduced folder opacity

Photato preserves editable masks in reduced-opacity Pass Through folders over opaque layers.

Both Mac architectures matched all 23,240 merged RGB pixels in each of 30 Photoshop PSD and PSB comparisons. The examples cover opacity at 33%, 57%, and 80%, with each of the three editable masks rasterized individually and together.

Rasterized editable masks differ by at most one byte per changed sample. The lowest exact result across the affected mask areas is 99.805%. This build verifies opaque backdrops. Transparent backdrops, additional group arrangements and exact editable coverage remain open in this checkpoint.

Both optimized Mac slices passed 922 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `2a6962ceb1a5cd287de528f28d6abbeb6d3a97a241076a3e91a56b7a6df7400f`.

**Development progress.** 25d 5h 17m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-951) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_951.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 950 — Preserve editable masks in nested Pass Through folders

Photato preserves editable masks inside nested Pass Through folders.

Both Mac architectures matched Photoshop 27.2.0 in 20 PSD and PSB comparisons with two nested folders at full opacity. Each of the 23,240 merged RGB pixels matched over opaque and translucent backdrops, along with the translucent alpha plane. The tests cover editable saves and individual and combined mask rasterization.

Rasterized target masks differed by one byte at 26–40 samples per mask. A group-end flag also differed. The separate 57% folder-opacity control still differed from Photoshop in this build.

Both optimized Mac slices passed 920 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `80de2e9dbc065b4034294559f6423a66ee9045c32cd33630688bd79dec48127b`.

**Development progress.** 25d 5h 1m 24s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-950) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_950.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 949 — Build Photato inside the Xcode script sandbox

Xcode now generates the app icon and compiles optional Core ML assets in its writable temporary directory. The maintained project and XcodeGen spec declare the wrapper inputs and preserve macOS 14 support. Universal Debug built with script sandboxing enabled. Model output matched all 147,456 Sky and 5,146,800 Landscape CPU samples. The build also verified adding and removing the optional People Parts and Local Upscale assets.

[Build 949 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_949.md).

## 2026-11-30 — Step 948 — Retain vector-only coverage in neighboring layers

Photato preserves the merged color when editable masks sit next to a vector-only mask in an RGB8 layer stack.

Photoshop 27.2.0 saved three owned examples with the vector-only layer below, between, or above the editable masks. Both Mac architectures matched all 23,240 merged RGB pixels in each of 24 PSD and PSB comparisons. The vector-only neighbor kept its saved coverage while each target was rasterized alone and with the other targets.

Rasterized target masks differed by one byte at 28–40 samples per mask. The comparisons verify the visible output and the unchanged vector-only layer. Exact rasterized samples and other layer geometries still need verification.

Both optimized Mac slices passed 918 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `b806b492287a73dc60e8608470424ef5002a4b36e4459385cacd38d075220e7e`.

**Development progress.** 25d 4h 44m 59s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The Xcode Debug build needed a local script sandbox override for the icon conversion. The older archive paths listed by the strict historical evidence check are still unavailable in the public checkout. This checkpoint adds no new missing references.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-948) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_948.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 947 — Recover three and four overlapping editable masks

Photato preserves saved RGB8 color and alpha in layered files with three or four overlapping editable masks.

Photoshop 27.2.0 saved two owned examples with translucent and opaque backdrops. Both Mac architectures matched all 23,240 merged RGB and alpha samples in each of 22 PSD and PSB comparisons. The comparisons include the editable files, individual mask rasterizations, and rasterizing every mask.

Rasterized editable masks differed by one byte at 26–39 samples per mask. Independent recomposition confirmed that both sets of editable values produce the same preview at all 88 and 133 affected positions. Exact editable mask values and extended group configurations still need verification.

Both optimized Mac slices passed 917 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d50d26c53c9f665ad728bbaf5c7472dd2bdad6d2567950bedf103ad84ea1ab07`.

**Development progress.** 25d 4h 28m 18s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-947) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_947.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 946 — Recover paired masks over translucent backdrops

Photato preserves the saved RGB8 color and alpha when two editable masks overlap over transparent or translucent content.

Three owned Photoshop references cover a hidden underlay, a grid with varying opacity, and a grid that is opaque on half the canvas. All 23,240 merged RGB pixels and alpha samples match in each of 24 PSD and PSB comparisons, including when either mask or both masks are rasterized.

The rasterized lower masks differ by one byte at 33–36 samples per reference. The upper masks differ by one byte at 27–28 samples. Enumerating compatible coverage values confirms that both editable pairs produce the same saved color and alpha at the differing positions. Exact editable mask bytes and larger stacks require further checks.

Both optimized Mac slices passed 915 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `4efecc939ca4a4c238be82e0160315617361fea2cc552a09b21e80a741d46f36`.

**Development progress.** 25d 4h 9m 37s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-946) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_946.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 945 — Recover both masks in overlapping RGB8 layers

Photato preserves the saved RGB8 composite when two editable masks overlap over an opaque backdrop.

Four owned Photoshop references cover overlapping layers and masks that cross the right, lower, or upper-left canvas edge. All 23,240 merged RGB pixels match in each of 32 PSD and PSB comparisons, including after rasterizing either mask or both.

The rasterized lower masks differ by one byte at 36–37 samples per reference. The upper masks differ by one byte at 26–33 samples. Thirty differences are outside the merged preview. Enumerating the compatible values confirms that both editable values yield the same saved color inside the preview. Full editable mask byte agreement and translucent or more complex stacks remain open at this checkpoint.

Both optimized Mac slices passed 913 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `67c38eaa7e3aaf832ad90de4f8d2df8069758c2cd789b4e46e0c2bf0400efdee`. The Workflow Guide tests that failed in the intermediate builds passed as part of this checkpoint.

**Development progress.** 25d 3h 54m 36s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-945) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
