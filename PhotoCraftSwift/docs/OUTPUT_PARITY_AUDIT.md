# Photoshop 2026 output audit

Build 893 registers 812 primary menu paths, 56 tools and 309 native API commands. The source scan found
3,143 control constructions across 249 application files.
Dynamic menus, conditional controls and supported settings still need reconciliation. [Inventory record](OUTPUT_CONTROL_INVENTORY_893.json)

Build 973 matched 12,590,081 editable RGB16 pixels on each optimized slice in the large concave L Shape Blur reference. This includes every one of the 103 changed pixels. Build 974 reproduced the complete editable sample buffer and its SHA-256 on both optimized slices. Build 975 repeated the same pixel comparison on both slices after changing viewport navigation. The same comparison passed after the build 976 early viewport render. Build 977 reproduced that result with the selection-aware viewport in place. Build 978 repeated the exact large case on both architectures. Build 979 repeated the exact large case on both architectures. Build 980 repeated the exact large case on both architectures. Build 981 repeated the exact large case on both architectures. Build 982 repeated the exact large case on both architectures. Build 983 repeated the exact large case on both architectures. Build 984 repeated the exact large case on both architectures. Build 985 repeated the exact large case on both architectures. Build 986 repeated the exact large case on both architectures. Build 987 repeated the exact large case on both architectures. Build 988 repeated the exact large case on both architectures.

Build 988 matched 57 of 303 affected editable pixels in the separate Photoshop radius-nine trapezoid comparison on a layer with a live vector mask.

Build 987 checks the early preview of positioned and feathered pixel masks against Apply in Photato. The Adobe comparison for this mask workflow remains open.

Build 986 checks the early group and clipping preview against Apply in Photato. The Photoshop comparison for grouped Shape Blur remains open.

Build 972 matches all editable and merged samples in four RGB16 concave L Shape Blur references. The trapezoid is below the affected-region threshold, and the older strict RGB8 and RGB32 triangle differences remain.

The build 980 radius-nine trapezoid holdout matched 9,754 of 10,000 editable pixels and 57 of 303 affected pixels on each optimized architecture. The stored merged RGB has the same sample counts, with a maximum difference of eight stored words. [Qualification](SOURCE_PUBLICATION_980.md). Builds 981 through 985 reproduced those counts.

In a separate 50% opacity test, the build 981 Dissolve pattern matched 2,925 of 5,865 overlay pixels in Photoshop. Moving the Photoshop layer by one pixel right or down preserved every sample in the corresponding overlap at the same document coordinates. [Qualification](SOURCE_PUBLICATION_981.md). Build 982 repeated the same comparison. Build 985 repeated the comparison and preserved the pattern across overlapping Photato viewports.

Build 971 also matches stored mask data, editable paths and merged output in 128 RGB32 folder-mask composition comparisons. Build 970 matched 480 short-feather comparisons, and 312 earlier RGB16 group and mask comparisons match on both architectures.

| Measured operation | Cases | Evidence |
| --- | ---: | --- |
| RGB8 red-channel Normal Fill | 5 | All 30,720 layer pixels exact on both architectures |
| Add, Subtract and Intersect on Load Selection | 9 | Exact coverage at document depths 8, 16 and 32 |
| Add, Subtract and Intersect on Save Selection | 3 | Exact RGB8 channel coverage |
| Field Blur at 5 pixels | 1 | All 10,000 output mask samples exact |
| Custom Shape Blur and RGB32 merged PSD pixels | 17 | Five pass. The concave L matches RGB8, the editable RGB32 layer, and the stored RGB32 preview. The original two radius-five strict failures remain. |
| Custom Shape Blur in RGB16 | 15 | Four concave L captures match editable and merged pixels. The trapezoid differs in three affected editable and merged RGB pixels. |
| Shape Blur on a paged RGB16 document | 1 | All 12,590,081 editable pixels match on both optimized slices. |
| Smart Filter visibility, mask and bypass | 4 | All 1,280 stored RGBA8 pixels match in each state, including visible Blur More and mask bypass. |
| Blur More on ordinary pixel layers | 13 | All 93,540 small-example pixels and all 25,180,162 pixels in two large RGB8 layers match. |
| Blur More on shifted layers | 9 | All 12,936 stored pixels match in each of eight raster cases and one editable Smart Filter case. |
| Whole-pixel raster placement and Blur More | 28 | Editable PSD layer bounds and every stored RGB8 sample match from both optimized builds. |
| Bicubic layer scale | 5 | Editable PSD layer bounds and all 27,385 stored RGBA pixels match on both optimized slices. |
| Blur More after opening a Photoshop-committed raster transform | 6 | Layer bounds and every stored and merged RGB8 sample match the six saved outputs. |
| RGB8 Color Lookup adjustment layers | 3 | All color samples match for two owned LUTs and two inputs |
| Opaque RGB16 PNG round trip, clockwise quarter turn and TIFF copy | 3 | All 65,536 output pixels exact in each case |
| RGB16 and grayscale PNG with explicit opacity or transparency keys | 6 | Exact decoded colour and opacity in all six cases, including a reopened RGBA16 copy |
| HEIC Camera Raw import and Lens Blur | 8 | Below the exact threshold |
| Oblique RGB16 canvas rotation | 11 | Matching dimensions and remaining RGB16 sample differences, including eight line and impulse charts |
| Build 1055: All 25 non-Normal/Dissolve Blend Modes (RGB8, 70% opacity) | 25 | **100.000% exact (`MAXERR = 0`)** against live Adobe Photoshop 27.2.0 (102,400 / 102,400 pixels) |
| Build 1055: Split-feather Blend If (RGB8) | 1 | **100.000% exact (`MAXERR = 0`)** against live Adobe Photoshop 27.2.0 |
| Build 1055: Soft Drop Shadow (`size = 3, 5, 8, 12`, `fill = 0%, 50%, 100%`) | 9 | **6 / 6 RGB8 cases 100.000% exact (`MAXERR = 0`)**; 3 RGB16 cases open (`98.047%` whole, `79.2%–89.8%` affected, `MAXERR = 2/65535` = 1 step on 15-bit grid) |
| Build 1055: Layer Matting (`Remove Black Matte`, `Remove White Matte`) | 4 | **4 / 4 RGB8 & RGB16 cases 100.000% exact (`MAXERR = 0`)** against live Adobe Photoshop 27.2.0 |
| Build 1055: Layer Defringe (`width = 1, 2`) | 4 | **2 / 2 RGB8 cases 100.000% exact (`MAXERR = 0`)**; 2 RGB16 cases open (`99.121%` whole, `96.545%` affected, `MAXERR = 64/65535` on corner-adjacent fringe pixels) |
| Build 1055: Edit > Fade (`Normal 50%`, `Multiply 65%`) | 4 | **4 / 4 RGB8 & RGB16 cases 100.000% exact (`MAXERR = 0`)** against live Adobe Photoshop 27.2.0 |
| Build 1055: Brightness/Contrast (Legacy & Modern) | 9 | **6 / 9 cases 100.000% exact (`MAXERR = 0`)**: Legacy RGB8 `±`, Legacy RGB16 negative, Modern Contrast RGB8 (`C = +35, -25, +100`). Open: Legacy RGB16 positive (`71.631%`, `MAXERR = 2/65535`) and Modern Brightness shoulder (`bc_modern_pos_rgb8` `MAXERR = 3`, `bc_modern_pos_rgb16` `MAXERR = 680`) |
| Build 1055: Selected-Pixel Warp (`Arc`, `Bulge`, `Flag`, RGB8) | 3 | Open (`35.2%–51.9%` whole); needs Photoshop Bézier envelope + vacated-selection transparency calibration |
| Build 1056: Closed RGB8/RGB16 follow-ups (`bc_legacy_pos_rgb16`, `defringe_w1/w2_rgb16`, `bc_modern_pos_rgb8`) | 4 | **4 / 4 100.000% exact (`MAXERR = 0`)** against live Adobe Photoshop 27.2.0 (`4,097`-entry 15-bit LUT, convex-corner 8-bit quantization, and exact CS3–2026 Modern Brightness cubic-Hermite shoulder); original 59-case suite now **52 / 59 at 100.000%**. `bc_modern_pos_rgb16` is `255 / 256` unique levels (`98.438%` pixel exact, `100.000%` within 1 15-bit step `2/65535`); Soft Drop Shadow RGB16 remains `98.047%` whole (`MAXERR = 2/65535`); Selected-Pixel Warp improved via exact 8-point Bézier envelopes (`warp_flag_rgb8` `94.85%`, `warp_bulge_rgb8` `79.32%`, `warp_arc_rgb8` `55.69%`, open pending 2-pass scanline warp + edge supersampling) |
| Build 1056: HDR32 (32-bit Linear Float) Blends (8 modes, 70% opacity) & Black/White Matting (`> 2.3` HDR) | 10 | **10 / 10 100.000% exact** (`4,096 / 4,096`, `MAXERR = 2.98e-8 .. 1.19e-7` on blends, `7.63e-6` on unclamped HDR matting) against live Adobe Photoshop 27.2.0 |
| Build 1056: Native CMYK (8-bit & 16-bit) Blends (`Normal`, `Multiply`, `Screen`) & Brightness/Contrast | 10 | **8 / 10 100.000% exact (`MAXERR = 0`)** (6 / 6 blends in inverted reflectance domain + 2 / 2 Modern B/C); Legacy CMYK8/16 B/C open (`14.062%`, `MAXERR = 8` / `1938`) |
| Build 1056: Native Lab (8-bit & 16-bit) Blends (`Normal`, `Multiply`, `Screen`) & Brightness/Contrast | 10 | **8 / 10 100.000% exact (`MAXERR = 0`)** (6 / 6 blends using `.overlay` on `a*`/`b*` chroma for Multiply/Screen + 2 / 2 `L*`-only Modern B/C); Legacy Lab8/16 B/C open (`37.500%`, `MAXERR = 4` / `830`) |
| Build 1056: Native Grayscale (8-bit & 16-bit) Brightness/Contrast & Edit > Fade (`Normal 50%`) | 6 | **4 / 6 100.000% exact (`MAXERR = 0`)** (2 / 2 Modern B/C + 2 / 2 Fade Normal 50%); Legacy Gray8 (`79.688%` exact, `100.000%` within `±1`) & Gray16 (`35.938%`, `MAXERR = 138`) open |
| Build 1056: Camera Raw Detail (`USM 120%, r=1.5`) & Optical Lens Blur (`6-blade Hex, r=5`, RGB8) | 2 | Open (`detail_usm_rgb8` `70.605%` exact, `MAXERR = 43`; `lensblur_hex_r5_rgb8` `62.793%` exact, `MAXERR = 50`) |

Coverage still needs the context-dependent settings, additional formats and the two API entry points wherever supported.
Both optimized slices preserved all 24,966 stored RGB32 mask samples. Five owned PSDs matched all 50,000 RGBA pixels. The unfeathered path without a saved plane matched 9,809 of 10,000 pixels. A separate 12.25 px feather case kept the raw mask samples and still differed in the merged result.

Both optimized builds preserved 62,469 saved coverage samples. Across 21 Photoshop references, 209,715 of 210,000 RGBA pixels matched exactly. The 12.25 px case at 72% density improved from zero to 9,998 of 10,000 exact pixels.

The nine straight-path Photoshop holdouts improved from 88,115 to 89,876 exact RGBA pixels out of 90,000. Both architectures reproduced the result in the live compositor and in independently decoded PSD and PSB exports. The axis-aligned rectangle matched every pixel.

Both optimized architectures matched 179,631 of 180,000 RGBA pixels across 18 Photoshop cases. Twelve matched every pixel. Independent PSD and PSB checks reproduced the same counts. The outside-canvas rectangle with 12.25 px of feather reached 9,999 of 10,000 exact pixels.

Both optimized architectures matched all 270,000 RGBA pixels from 27 Photoshop documents on opening and after rasterization. Independent readers confirmed all 108 editable and rasterized PSD and PSB exports. A separate Photoshop-authored PSB matched 10,000 of 10,000 pixels.

Each optimized architecture matched 179,308 of 179,520 reference pixels across ten Photoshop documents and all 47,880 recovered mask samples. Nine documents matched every pixel through opening and rasterization. Independent reads matched 646,272 pixels across 36 editable or rasterized PSD and PSB exports.

Both optimized architectures matched all 215,424 reference pixels across twelve Photoshop documents on opening and after rasterizing. Independent reads confirmed all 861,696 pixels in 48 editable or rasterized PSD and PSB exports.

Each optimized architecture matched all 140,400 pixels across four Photoshop references after opening and after rasterizing the masks. All 34,720 observed mask samples matched. Independent readers verified another 561,600 merged pixels across 16 PSD and PSB exports.

Each optimized Mac architecture matched all 70,200 source pixels from two flat references and 36,864 from nine clipping references. The 22 PSD and PSB exports matched 214,128 stored pixels per architecture. Both action APIs and native saves use the same Swift engine.

[Build 1007 qualification](SOURCE_PUBLICATION_1007.md) · [Build 997 qualification](SOURCE_PUBLICATION_997.md) · [Build 996 qualification](SOURCE_PUBLICATION_996.md) · [Build 995 qualification](SOURCE_PUBLICATION_995.md) · [Build 994 qualification](SOURCE_PUBLICATION_994.md) · [Build 993 qualification](SOURCE_PUBLICATION_993.md) · [Build 992 qualification](SOURCE_PUBLICATION_992.md) · [Build 991 qualification](SOURCE_PUBLICATION_991.md) · [Build 990 qualification](SOURCE_PUBLICATION_990.md) · [Build 988 qualification](SOURCE_PUBLICATION_988.md) · [Build 987 qualification](SOURCE_PUBLICATION_987.md) · [Build 986 qualification](SOURCE_PUBLICATION_986.md) · [Build 985 qualification](SOURCE_PUBLICATION_985.md) · [Build 984 qualification](SOURCE_PUBLICATION_984.md) · [Build 983 qualification](SOURCE_PUBLICATION_983.md) · [Build 982 qualification](SOURCE_PUBLICATION_982.md) · [Build 981 qualification](SOURCE_PUBLICATION_981.md) · [Build 980 qualification](SOURCE_PUBLICATION_980.md) · [Build 979 qualification](SOURCE_PUBLICATION_979.md) · [Build 978 qualification](SOURCE_PUBLICATION_978.md) · [Build 977 qualification](SOURCE_PUBLICATION_977.md) · [Build 976 qualification](SOURCE_PUBLICATION_976.md) · [Build 975 qualification](SOURCE_PUBLICATION_975.md) · [Build 974 qualification](SOURCE_PUBLICATION_974.md) · [Build 973 qualification](SOURCE_PUBLICATION_973.md) · [Build 972 qualification](SOURCE_PUBLICATION_972.md) · [Build 971 qualification](SOURCE_PUBLICATION_971.md) · [Build 970 qualification](SOURCE_PUBLICATION_970.md) · [Build 969 qualification](SOURCE_PUBLICATION_969.md) · [Build 968 qualification](SOURCE_PUBLICATION_968.md) · [Build 967 qualification](SOURCE_PUBLICATION_967.md) · [Build 966 qualification](SOURCE_PUBLICATION_966.md) · [Build 965 qualification](SOURCE_PUBLICATION_965.md) · [Build 964 qualification](SOURCE_PUBLICATION_964.md) · [Build 962 qualification](SOURCE_PUBLICATION_962.md) · [Build 961 qualification](SOURCE_PUBLICATION_961.md) · [Build 960 qualification](SOURCE_PUBLICATION_960.md) · [Build 959 qualification](SOURCE_PUBLICATION_959.md) · [Build 958 qualification](SOURCE_PUBLICATION_958.md) · [Build 957 qualification](SOURCE_PUBLICATION_957.md) · [Build 956 qualification](SOURCE_PUBLICATION_956.md) · [Build 955 qualification](SOURCE_PUBLICATION_955.md) · [Build 954 qualification](SOURCE_PUBLICATION_954.md) · [Build 953 qualification](SOURCE_PUBLICATION_953.md) · [Build 952 qualification](SOURCE_PUBLICATION_952.md) · [Build 951 qualification](SOURCE_PUBLICATION_951.md) · [Build 950 qualification](SOURCE_PUBLICATION_950.md) · [Build 948 qualification](SOURCE_PUBLICATION_948.md) · [Build 947 qualification](SOURCE_PUBLICATION_947.md) · [Build 946 qualification](SOURCE_PUBLICATION_946.md) · [Build 945 qualification](SOURCE_PUBLICATION_945.md) · [Build 940 qualification](SOURCE_PUBLICATION_940.md) · [Build 937 qualification](SOURCE_PUBLICATION_937.md) · [Build 934 qualification](SOURCE_PUBLICATION_934.md) · [Build 931 qualification](SOURCE_PUBLICATION_931.md) · [Rotation comparison](ROTATION_REFERENCE_METHODS_897.md) · [Recorded cases](OUTPUT_PARITY_CASES.json)

## Acceptance

Each matched case must exceed 99% exact agreement for the whole output and the affected region. A pixel counts only when every channel, including alpha when present, matches exactly. The affected region includes pixels either editor changes from the controlled baseline. Import and other operations that produce the full output use the whole result. File bytes, metadata and editable structure have their own checks. Controls without raster output use a verified result such as layer order, a selection, document state, or a reproduced workflow transition.

Use the same input, app settings, bit depth, colour profile and output options. Include defaults, non-default values, limits and cases affected by document context. Reuse a reference capture if the Adobe configuration still matches. Re-run Photato for the candidate build and record the build number before using the result to support a claim. Operations whose result varies between runs need reproducible evidence and stay open until it exists. A passing unit test or native/API consistency test by itself does not establish Photoshop equivalence.

Build the full inventory from the tracked commands and menus, then reconcile it with the running apps. Add buttons, keyboard and modifier variants, sliders, pickers, masks, preferences, and the applicable API entry points. Keep disabled and missing operations open. Record the cases for each control separately so a high score elsewhere cannot hide a failing control.

Run `python3 scripts/audit-output-parity.py` from the repository root to see the current status. Add `--json` for the command and menu catalogues and case records. Use `--require-complete` to check whether the registered audit is ready for a claim. The README may advertise verified output agreement once the control inventory and matched cases have passed.

Use `python3 scripts/compare-output-samples.py --help` to compare normalized raw samples. The comparator records exact counts and hashes. Give both editors’ unedited baselines to measure the affected region. A full-output pass cannot cover a failing affected region.
