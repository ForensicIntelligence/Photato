# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **934** · The 10 most recent entries, newest first.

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

## 2026-11-30 — Step 930 — Preserve empty and painted Photoshop mask channels

Editable PSD and PSB saves preserve Photoshop’s empty and painted pixel masks beside a linked Reveal All vector mask. The first brush stroke stores just its affected region.

Each export matched all 2,226 samples in each of the two mask channels, all 19,200 editable RGBA pixels and all 19,200 merged RGB pixels for the painted-mask reference. The empty and painted mask records also match. Photoshop reopened the PSB and exposed both editable mask controls.

Both optimized Mac slices passed 890 selected tests. The signed Universal macOS 14+ app passed signature and offscreen launch checks. The ZIP SHA-256 is `272e8fe3ccdb48516ea65c16d485b2c801b801c834bb5e8d1740c21c2125f3b7`.

**Development progress.** 24d 23h 39m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-930) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_930.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 929 — Rasterize fill content and keep its masks

Layer → Rasterize → Fill Content converts Solid Color, Gradient Fill and Pattern Fill layers to pixels while keeping their pixel and vector masks. Undo restores the editable fill.

Both optimized Mac slices matched all 19,200 editable RGBA pixels, 19,200 merged RGB pixels and 60 vector path bytes against the captured Photoshop RGB8 Solid Color result in PSD and PSB.

Both slices passed 888 selected tests. The signed Universal macOS 14+ application passed signature and offscreen launch checks. The ZIP SHA-256 is `4b1471caee511b6fdc6fd5b84b1d66e1ee01c6fd607ac00d72f2ac1c3357ebc1`.

**Development progress.** 24d 23h 27m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-929) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_929.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 928 — Preserve the bounds of masks made from selections

Reveal Selection and Hide Selection create paintable pixel masks in the selection’s document-space bounds. Photato’s authenticated API exposes the five native layer-mask creation commands with shared Undo and targeting.

The matched Photoshop workflow created a 56 × 36 pixel mask, rasterized the existing vector mask, and exported PSD and PSB. Each format matched 2,016 stored mask values, 3,901 editable layer pixels and 23,240 merged pixels.

Both architectures passed 882 selected tests. The signed Universal macOS 14+ download passed verification and offscreen launch on both architectures. SHA-256 062126ab044a61e6099113df735b2c7c0ca1643c08b7e6eccdd8f4e65b95692c.

**Development progress.** 24d 23h 0m 15s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-928) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_928.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 927 — Keep pixel-mask bounds when rasterizing vector masks

Layer → Rasterize → Vector Mask preserves an existing pixel mask’s authored bounds when the full vector coverage is available. Reveal All and Hide All can also attach vector masks to a locked Background, converting it to Layer 0 in one Undo.

With full stored vector coverage, each PSD and PSB export matched all 2,016 mask samples, 3,901 editable layer pixels and 23,240 merged pixels. The standalone and Reveal All conversions also matched 28,541 mask samples, 7,802 editable pixels and 46,480 merged pixels per format.

Both architectures passed 878 selected tests. The signed Universal macOS 14+ download passed verification and offscreen launch on both architectures. SHA-256 acf0e11eb9d6a74d9061ea756c1bb8daaf88b8ceea659a6765307d9f01aa5aa7.

**Development progress.** 24d 22h 43m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-927) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_927.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 926 — Implement Rasterize Vector Mask and record qualification failure

Layer › Rasterize › Vector Mask and the Photato API converted an editable vector mask to a paintable layer mask in one Undo. Both optimized architectures matched the Photoshop standalone and Reveal All fixtures, including all 28,541 mask samples per format.

Intel passed 876 selected tests. Apple Silicon passed 875 of 876. The Workflow Guide test for highlighting Save Selection controls failed on two attempts. This candidate was held. Build 927 reran the check successfully on both architectures and includes the feature.

[Build 927 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_927.md)

## 2026-11-30 — Step 925 — Preserve Photoshop vector-mask coverage through editable saves

Photato keeps the raster coverage saved with an editable Photoshop vector mask. The mask path stays editable. Whole-pixel moves carry the saved coverage with the path, and geometry changes regenerate the coverage.

Four Photoshop RGB8 captures matched in PSD and PSB on both architectures. Each format matched all 17,762 editable raster pixels, 14,013 stored mask samples and 92,960 merged pixels. A separate reopen and nudge matched the vector path, stored mask and all 23,240 merged pixels in each format.

Both architectures passed 873 selected tests. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 cfe5a31239a2fe33b4d3b359ce5840d591b3e92eb78da737b9f7d11231e24991.

**Development progress.** 24d 21h 38m 9s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-925) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_925.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
