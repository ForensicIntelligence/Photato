# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **997** · The 10 most recent entries, newest first.

## 2026-12-01 — Step 997 — Keep RGB32 vector masks on separate layers

Photato keeps the saved coverage of curved RGB32 vector masks on multiple eligible Normal raster layers when their footprints are separate. The paths remain editable, including when the layers run off the canvas.

Each optimized architecture matched all 140,400 pixels across four Photoshop references after opening and after rasterizing the masks. All 34,720 observed mask samples matched. Independent readers verified another 561,600 merged pixels across 16 PSD and PSB exports.

The overlapping-layer control matched 34,463 of 35,100 pixels. Coverage that the preview leaves unobservable still uses the editable path.

Both Mac architectures passed 1,005 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `e1f814d030116b00803876bae2f2101b86d8272a0c035a87e82d88c361cc56e4`.

**Development progress.** 25d 19h 16m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-997) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_997.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 996 — Preserve observable coverage on clipped RGB32 masks

Clipped and partly transparent RGB32 pixel layers can keep the vector-mask samples visible in the saved Photoshop composite. The editable path supplies coverage at missing positions. The native format marks that distinction.

Both optimized architectures matched all 215,424 reference pixels across twelve Photoshop documents on opening and after rasterizing. Independent reads confirmed all 861,696 pixels in 48 editable or rasterized PSD and PSB exports.

The two partial-coverage references leave 840 samples beyond the canvas and 27 hidden by transparent source pixels. Those positions use the editable path. The existing APIs negotiate native archive version 126 for this coverage.

Both Mac architectures passed 1,004 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `75ae3968e17c9619771a5706755fa3aa6725d58eec063ea1ecab8764ce272873`.

**Development progress.** 25d 18h 53m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-996) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_996.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 995 — Recover curved masks on placed RGB32 layers

Photato can recover the saved coverage of an editable curved vector mask on a placed RGB32 pixel layer. The layer offset, opacity and original pixel alpha stay independent.

Each optimized architecture matched 179,308 of 179,520 reference pixels across ten Photoshop documents and all 47,880 recovered mask samples. Nine documents matched every pixel through opening and rasterization. Independent reads matched 646,272 pixels across 36 editable or rasterized PSD and PSB exports.

A clipped-path control still differs at 212 pixels. The saved preview also leaves 40 coverage samples unobservable in the transparent-edge holdout. Both cases retain their editable paths.

Both Mac architectures passed 1,002 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `c2342fec61f8ba3d1eb1b4996ff56a6bbb98d377050ea5ec522237fc092797ef`.

**Development progress.** 25d 18h 37m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-995) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_995.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 994 — Keep saved curved RGB32 masks editable

Photato now retains the curved RGB32 vector-mask samples that an eligible Photoshop PSD or PSB saved in its real merged preview. The vector path remains editable.

Both optimized architectures matched all 270,000 RGBA pixels from 27 Photoshop documents on opening and after rasterization. Independent readers confirmed all 108 editable and rasterized PSD and PSB exports. A separate Photoshop-authored PSB matched 10,000 of 10,000 pixels.

The source case requires one opaque Normal raster and a real merged alpha plane. The geometry check rejects contradictory saved alpha. Exact coverage for newly authored or changed curves remains open.

Both Mac architectures passed 1,001 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `6a74412015cc9b9367624b8cadadaffd3463bf1c748cb55cee8987bc9763fc7b`.

**Development progress.** 25d 18h 11m 36s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-994) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_994.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 993 — Keep RGB32 vector density when rasterizing

Rasterize Vector Mask now keeps reduced density and feather coverage across placed RGB32 raster layers, including pixels outside the canvas.

Both optimized architectures matched 179,631 of 180,000 RGBA pixels across 18 Photoshop cases. Twelve matched every pixel. Independent PSD and PSB checks reproduced the same counts. The outside-canvas rectangle with 12.25 px of feather reached 9,999 of 10,000 exact pixels.

An authored feathered mask on a 300,000 × 300,000 canvas retained all 7,717 compared viewport pixels and used 1,152 bytes of allocated mask sample storage. The curved cutout without saved coverage matched 9,643 of 10,000 pixels. Exact authored curves remain open.

Both Mac architectures passed 1,000 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `3510d5fa14a4bb830bc50e17efdcd465253d4d523d60709b6d04ed19b616930f`.

**Development progress.** 25d 17h 51m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-993) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_993.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 992 — Generate coverage from straight RGB32 vector paths

Photato now generates Float32 coverage for editable straight-sided vector masks on RGB32 raster layers when the document lacks a saved coverage plane.

The nine straight-path Photoshop holdouts improved from 88,115 to 89,876 exact RGBA pixels out of 90,000. Both architectures reproduced the result in the live compositor and in independently decoded PSD and PSB exports. The axis-aligned rectangle matched every pixel.

At the mask edge, 2,091 of 2,215 relevant pixels matched. Two 300,000 × 300,000 viewport checks matched across their 1,911 overlapping pixels. The 64 × 64 viewport used 256 KiB. Six curved-path references retained their previous output, with 58,263 of 60,000 exact pixels. Exact coverage for authored curves and residual straight-edge samples remains open.

Both Mac architectures passed 999 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `550d91bb8677a326d19e562a961fa50288f195b7773147aa55e6f995901a88bd`.

**Development progress.** 25d 17h 32m 47s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-992) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_992.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 991 — Match more saved RGB32 vector feather settings

Photato now applies the measured Float32 feather and density arithmetic at additional radius settings for saved RGB32 vector masks.

Both optimized builds preserved 62,469 saved coverage samples. Across 21 Photoshop references, 209,715 of 210,000 RGBA pixels matched exactly. The 12.25 px case at 72% density improved from zero to 9,998 of 10,000 exact pixels.

Five translated viewports on a 300,000 × 300,000 document reproduced all 50,000 samples. Editable paths without a saved mask plane and the remaining feather sample differences are open.

Both Mac architectures passed 998 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `44959c3ed9e60d18a3b5ce633f8053a90a217961e0531b198c2435145f86542a`.

**Development progress.** 25d 17h 11m 44s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-991) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_991.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 990 — Retain saved RGB32 vector mask samples

Photato now retains Photoshop’s stored vector-mask coverage when opening supported RGB16 and RGB32 pixel layers in PSD and PSB.

Both optimized slices preserved all 24,966 stored RGB32 mask samples. Five owned PSDs matched all 50,000 RGBA pixels. The unfeathered path without a saved plane matched 9,809 of 10,000 pixels. A separate 12.25 px feather case kept the raw mask samples and still differed in the merged result.

Both optimized architectures passed 997 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `f8197ad90b53485fbd9c2aeb29f3ac607166023ea8b6e84005e5b7d507163924`.

**Development progress.** 25d 16h 51m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-990) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_990.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 989 — Retain saved RGB16 vector mask samples

Both optimized slices preserved all 1,216 stored RGB16 mask samples and matched all 4,096 unfiltered pixels. After Shape Blur, alpha still matched at all 4,096 pixels. The color result matched 3,852 complete pixels, with a maximum difference of eight stored sample units.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-989) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_990.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 988 — Preview Shape Blur through editable vector masks

Shape Blur now includes editable vector masks on eligible layers and groups in its early preview.

The preview keeps the vector mask in document coordinates with its density, feather, and paired pixel mask. A separate viewport check matched all 3,072 pixels against Photato Apply while retaining the editable mask.

The Photoshop radius-nine trapezoid with an editable vector mask matched 57 of the 303 changed editable pixels. The separate large concave L case still matched all 12,590,081 RGB16 pixels on both optimized slices.

Both optimized Mac slices passed 994 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `f0b3c658e00214a24a8cb99f44d65431308b1c49d6e51a8b28f0c9dc304c668a`.

**Development progress.** 25d 16h 23m 32s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-988) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_988.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
