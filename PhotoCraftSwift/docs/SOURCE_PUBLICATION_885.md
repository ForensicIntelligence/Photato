# Camera Raw sharpening at wide radii

The Swift renderer now smooths the luminance sharpening residual at larger radii and lower Detail values. This applies in dense and file-backed rendering through the same Camera Raw engine used by the workspace and Photato API. The added filtering leaves Radius 1.4 and below, maximum Detail, and the positive local radius kernel unchanged. No command or parameter changes are needed.

The fitted response improved seven wider-radius comparisons across two owned RGB charts. The fit used three settings on the alternate chart. On the held-out chart, mean RGB8 error fell from 1.400 to 0.750 at Radius 2.5 and from 1.991 to 0.906 at Radius 3. The three low-Radius comparisons retained their bytes. The existing held-out Radius regression now checks both improvements.

## Independent Nikon D70s comparison

Adobe Camera Raw 18.1.1 exported six copies of the same publicly licensed raw.pixls.us NEF (record 1117, CC0 1.0). The exports retain all 3,008 × 2,000 pixels as RGB16 sRGB PNG. The UI showed no resize and no output sharpening. Embedded XMP confirms Adobe Standard, As Shot white balance, process 15.4, no crop, no lens profile correction, and the active Detail values. At zero Amount, Camera Raw omits the inactive Radius, Detail and Masking values. Libpng reads the original 16-bit words. Pillow is used only to inspect the ICC profile.

The compared region is the centre 488 × 488 pixels. Neutral image structure correlates at 0.957 without a pixel shift. Neutral Photato and Adobe output differ by 6.78 RGB8 levels on average. Each sharpening response is measured against its own engine’s neutral development, so the table measures the adjustment rather than the full RAW color pipeline. The mixed recipe includes both sharpening and luminance noise reduction.

| Nikon settings | Build 884 error (RGB16 levels) | Prototype error (RGB16 levels) |
| --- | ---: | ---: |
| Radius05 | 116.06 | — |
| Radius18-Detail0 | 125.09 | 81.36 |
| Radius30-Detail25 | 151.63 | 54.61 |
| Radius25-Detail90-Masking40-NR20 | 51.67 | 51.68 |
| Radius30-Detail100 | 162.20 | 162.20 |

The prototype was measured before the integrated implementation. It preserves exactly matching dense and file-backed 16-bit output on the four full Nikon workflows it covers. The mixed recipe changes by at most one 16-bit code per tested sample and has no meaningful improvement. Maximum Detail reproduces build 884. Nikon file-wide output, Adobe RAW color and demosaicing, stronger noise reduction, and additional sensors still need separate validation.

`compare-nikon-raw.py` initially checked the ICC profile’s vendor display name. It now checks the embedded profile description and records its digest. No Adobe pixels changed. The first Debug test invocation used a reserved zsh variable. The next invocation reached the linker but lacked the developer library search path for XCTest Swift support. Both fixes were limited to the test driver. Product code and fixture bytes are unchanged between attempts.

Build 885's Xcode Debug app was built from four changes across 9,686 pinned inputs. Fifteen focused tests passed, including the tightened held-out chart thresholds. The dense and file-backed renderer matched across 45 further RGB8, RGB16 and RGB32 cases and preserved every alpha word. Normal Nikon development matched the recorded full-frame prototype in each active case. Zero Amount, Radius 0.5 and Detail 100 matched build 884 byte for byte. All six developments retained the original NEF and editable settings. The 15 focused Debug checks and 673 optimized checks per architecture passed. The Intel lane ran under Rosetta. The signed Universal macOS 14+ ZIP passed both launch checks and contains 104,394,088 bytes with SHA-256 `ed7273f5d598d592748394d44c87b9af23823f5a39d8a7087d1d076dcaacb255`.

**Development progress.** 24d 0h 57m 03s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Owned chart references](reference/camera-raw-sharpen-texture-885) · [Measurements and qualification](SOURCE_PUBLICATION_885.json).
