# Build 883 · Camera Raw sharpening Masking

Build 882 was published at commit 262d0364a20e8e26c9a1c78bc3ebbd6dd0029f6d with the matching signed Universal ZIP. All 75 selected Debug checks and 669 optimized checks per architecture passed. The [GitHub diary and download check](https://github.com/ForensicIntelligence/Photato/actions/runs/46293531652) passed. The archive SHA-256 is `2c6251c5e20f27fa58d6a68822530f6c89d2265f0294a19692f8e324227fc03a`.

## Matched Adobe Masking references

Eight additional Photoshop 2026 Camera Raw 18.1.1 PNG exports retained source dimensions and sRGB, with output sharpening off. The alternate chart varied Masking at fixed Amount 60, Radius 1.4 and Detail 60. Separate unmasked controls varied Radius and Detail. The original chart held out Masking 40 and 75 for evaluation. Its observed median retained sharpening response at those settings was 0.851 and 0.482. The alternate chart's median at Masking 40 was 0.540.

## Swift candidate

The shared Detail renderer now uses a Masking-dependent smooth transition from zero to full response. It retains the existing blurred luminance edge metric. The fit uses only the alternate chart. Both evaluated strengths on the original chart were held out.

| Adobe reference | Build 882 mean error | Build 883 mean error | Peak error, RGB8 levels |
| --- | --- | --- | --- |
| Detail60-Radius14-Masking20 | 1.708 | 1.663 | 46 → 31 |
| Detail60-Radius14-Masking40 | 1.331 | 1.203 | 45 → 42 |
| Detail60-Radius14-Masking70 | 0.657 | 0.602 | 35 → 33 |
| Detail60-Radius14-Masking100 | 0.202 | 0.177 | 27 → 19 |
| Detail25-Radius10-Masking40 | 1.376 | 0.987 | 32 → 26 |
| Detail25-Radius10-Masking75 | 0.983 | 0.828 | 24 → 20 |

Both Masking 0 renders preserved their build 882 bytes at RGB8 and RGB16. Dense and paged Swift output agreed byte for byte for all eight settings at both native depths. The RGB16 checks used conversions of the owned chart inputs. The Adobe comparison is RGB8. The settings and rendering path are shared by the native workspace and Photato API.

Remaining work includes reproducing Adobe's edge profile and color reconstruction across settings and verifying additional RAW and high-depth Adobe references. The linear color-ratio experiments remain separate from this build.

[Reference files](reference/camera-raw-sharpen-masking-883) · [Native measurements and qualification](SOURCE_PUBLICATION_883.json).

Xcode built the app successfully. The 58 selected workspace and API checks and eight core tests passed. Sharpening correction also fell or stayed level for every saved sample as Masking increased on the two charts.

The 66 selected Debug checks and 670 optimized checks per architecture passed. The Intel tests ran under Rosetta. Both variants passed the packaged launch checks. The signed macOS 14+ Universal ZIP contains 104,374,632 bytes with SHA-256 `4658f3a9bed5c83375bf9e8eca801f47b641f2e51b27afc5a1a7f5eac805d510`.

**Development progress.** 23d 23h 24m 38s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

A checkout test reproduced a missing-file error in the initial publication. The reference folder now matches the test's lookup, and the same native regression passed from the corrected checkout.
