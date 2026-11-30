# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **940** · The 10 most recent entries, newest first.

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

## 2026-11-30 — Step 937 — Match masked RGB8 Normal layer composition

Normal RGB8 raster stacks with eligible editable masks use the integer compositor for display and PSD or PSB export.

Both formats reproduce every merged RGB pixel and alpha sample in the overlapping selection fixture before and after rasterization. A second reference with layer opacity at 58% and a translated grayscale mask also matches every merged RGB and alpha sample.

The overlapping fixture has 14 one-byte differences in its rasterized editable mask. Its saved merged color and alpha admit more than one original mask value at those positions. Other stack structures, mask settings and color modes still need qualification.

Both optimized Mac slices passed 904 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d7c021ef2ff006cac765a17d17356d79717469e87360e71e3b4ea2c3fc8114b6`.

**Development progress.** 25d 1h 34m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-937) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_937.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 936 — Keep recoverable mask coverage under overlapping rasters

Editable coverage retains the valid interval implied by Photoshop’s saved alpha under a single overlapping normal raster. Native archive 125 preserves those intervals. Both optimized architectures passed 903 selected checks. The Intel Landscape analysis uses the CPU path.

[Build 937 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_937.md).

## 2026-11-30 — Step 935 — Recover selection-mask coverage with disjoint visible layers

Recovery now accepts disjoint visible raster siblings and ignores hidden layers. An owned three-layer document matches its Photoshop merged output and both editable masks in PSD and PSB. Both optimized architectures passed 902 selected checks.

[Build 937 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_937.md).

## 2026-11-30 — Step 934 — Match reopened Photoshop selection mask rasterization

Reopened Reveal Selection and Hide Selection PSDs keep both editable masks. Rasterize Vector Mask now matches the saved Photoshop mask for both owned references.

Both stored mask channels, the editable layer pixels, the flattened image and merged alpha match in PSD and PSB. The rasterized Hide Selection case matches all 23,240 mask samples and stores the mask at the canvas origin. Native archive 124 preserves the required coverage.

Both optimized Mac slices passed 901 selected tests. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `0e868f1dfe6c23a95480eeb85f4ca688c0cbf0ba38a9f07aa70c49ac8618a201`.

**Development progress.** 25d 0h 48m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-934) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_934.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 933 — Recover isolated Reveal Selection coverage from saved alpha

The saved composite alpha recovers the exact mask inside the measured opaque layer. Both optimized reference replays passed. The Intel broad suite had one Camera Raw Landscape abort, so this checkpoint stayed in testing.

[Build 934 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_934.md).

## 2026-11-30 — Step 932 — Preserve cropped vector coverage after reopening Photoshop files

Keep the recorded part of Photoshop’s generated vector mask when a selection leaves a crop or an excluded region. The optimized suite passed 897 checks on each architecture. The first rasterized Reveal Selection comparison still had 32 one-value differences.

[Build 934 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_934.md).

## 2026-11-30 — Step 931 — Keep both Photoshop selection mask channels

Reveal Selection and Hide Selection keep both mask channels when saving PSD and PSB with an existing vector mask and its complete recorded coverage.

The Reveal Selection reference matched 2,016 generated and 2,016 editable samples. The Hide Selection reference matched 3,397 generated and 2,204 editable samples. Each export matched all 3,901 editable RGBA pixels and 23,240 merged RGB pixels.

Both optimized Mac slices passed 892 selected tests. The signed Universal macOS 14+ app passed signature and offscreen launch checks. The ZIP SHA-256 is `0fa7ab7f245261fc07d550ba77760bd1ed7f81f4dbd5c73d5cf1cf9709ef0439`.

**Development progress.** 25d 0h 1m 27s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-931) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_931.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
