# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **947** · The 10 most recent entries, newest first.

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

## 2026-11-30 — Step 944 — Read saved mask coverage over opaque backgrounds

Recover coverage from three-channel Photoshop previews with a proven opaque backdrop. Keep named alpha channels and restore merged transparency if the backdrop is hidden. Both independent optimized replays matched the saved pixels. The broader Intel test hit the same Workflow Guide check.

[Build 945 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md).

## 2026-11-30 — Step 943 — Match filtered pixel masks in layered RGB8 output

Use translated RGB8 pixel-mask coverage after density and feather. Both independent optimized replays matched the merged reference. The broader Intel test had a Workflow Guide popup failure. It passed three isolated reruns on the same binary.

[Build 945 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md).

## 2026-11-30 — Step 942 — Use the pixel masks on neighboring raster layers

Use translated unfeathered grayscale neighbor masks in the saved layer order. Both architectures passed 908 checks and preserved the neighboring mask planes and merged samples.

[Build 945 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md).

## 2026-11-30 — Step 941 — Recover editable masks on layers with translucent pixels

Reverse the separate raw-pixel alpha and layer-opacity steps. The Photoshop layer uses varying stored alpha and 82% opacity. Both architectures passed 907 checks and matched each merged pixel on the reference.

[Build 945 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md).

## 2026-11-30 — Step 940 — Read mask coverage from ZIP-compressed Photoshop previews

Photato now recovers editable vector mask coverage from Raw, PackBits, ZIP and predicted ZIP merged previews in eligible layered RGB8 files.

The four-layer Photoshop reference matched all 23,240 merged RGB pixels and alpha samples in PSD and PSB, before and after rasterizing the center vector mask. The ZIP tests recoded the saved Photoshop preview and retained the same original samples.

The rasterized editable mask differs by one byte at 15 samples. More than one original mask value can reproduce the saved color and alpha at those positions. Other stack structures, mask settings and color modes still need qualification.

Both optimized Mac slices passed 906 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `447aa1f6371871f14cf8ee5a70c068847cb5dd47abad0c1b7d74c64a9da601f5`.

**Development progress.** 25d 2h 32m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-940) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_940.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 939 — Use merged color to resolve visible mask differences

Check candidate mask values against the stored RGB when the saved alpha permits multiple values. The two visible differences in the four-layer reference are resolved with Raw and PackBits merged previews. Both optimized architectures passed 905 selected checks.

[Build 940 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_940.md).

## 2026-11-30 — Step 938 — Recover mask coverage between translucent raster layers

Recover the range of valid mask values in layer order with partially opaque rasters above and below the target. Both optimized architectures passed 905 selected checks. The four-layer comparison matched all merged alpha samples and differed by one byte at two merged RGB pixels.

[Build 940 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_940.md).
