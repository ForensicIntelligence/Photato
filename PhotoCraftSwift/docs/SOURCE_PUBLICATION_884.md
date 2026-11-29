# Camera Raw Radius trial

The test renderer links the frozen build 883 Swift libraries. Only the sharpening blur is replaced in the diagnostic. The color reconstruction and Amount, Detail and Masking response remain those of build 883. The two input charts are owned RGB8 images. Camera Raw 18.1.1 produced the independent RGB8 references.

At Radius 1.4, the native production renderer made the 10.3-pixel texture band gain 0.717 at Amount 60 and Detail 60. Adobe measured 0.376. The fractional-pass trial measured 0.368. Radius 1 produced exactly the same RGB8 and RGB16 bytes as build 883 on all five controls.

| Settings at Radius 1.4 | Build 883 mean RGB8 error | Trial mean RGB8 error |
| --- | ---: | ---: |
| Detail 25, Masking 0 | 1.486 | 1.009 |
| Detail 60, Masking 0 | 1.878 | 1.219 |
| Detail 60, Masking 20 | 1.663 | 1.206 |
| Detail 60, Masking 40 | 1.203 | 0.993 |
| Detail 60, Masking 70 | 0.602 | 0.571 |
| Detail 60, Masking 100 | 0.177 | 0.155 |

The dense and file-backed trial agreed at both native depths across all 11 cases. The RGB16 inputs were converted from the owned RGB8 charts. The Adobe comparison covers RGB8. The broad-range kernel diagnostic also compared dense and file-backed Float32 impulse planes across 91 combinations of Radius and pixel scale. They matched exactly. At every setting the weights preserved unit mass and the predicted per-axis variance. The largest setting needed six separable box passes. Forty-five synthetic raster trials at RGB8, RGB16 and RGB32 also retained every alpha word and identical dense and file-backed output across fractional and extreme pixel scales.

Detail 25 still over-amplifies the 2.6-pixel band at Radius 1.4. A numerical trial that separately scaled the highest frequencies improved this setting but worsened the independent Amount 85 result and some Masking settings. That response was held back.

The first native probe lacked the library compilation flag and used the wrong pixel-depth initializer. The second compiled but omitted the GuernikaKit dependencies at link time. The third run linked the existing object modules explicitly and passed all 11 comparisons.

The initial Swift diagnostic led to the candidate below. Mixed noise reduction, reduced-resolution previews, sensor inputs and high-depth Adobe references still need verification.

The native candidate now uses the tested blur schedule in both Detail renderers and adds an Adobe image regression with four settings. The candidate built in Xcode and passed 13 focused tests. The rebuilt engine reproduced all 11 diagnostic outputs at both tested depths. Initial candidate preparation stopped on the plist indentation. The version was updated with a parsed-value check and the candidate inputs were pinned. The candidate includes the repaired build 883 fixture paths.

## Wider Adobe references

Ten additional Camera Raw 18.1.1 exports measured Radius from 0.5 to 3, with the original chart reserved for the three independent checks. All outputs retained their chart dimensions and embedded sRGB profiles. Their embedded Camera Raw settings matched the XMP recipes. The export options on the second chart initially reopened with a different format and profile. Reopening Photoshop restored the verified PNG export settings before saving those three files.

| Comparison | Build 883 mean error | Candidate mean error |
| --- | ---: | ---: |
| Radius05-Detail25-Masking0-Alternate | 2.075 | 0.787 |
| Radius08-Detail25-Masking0-Alternate | 0.953 | 0.814 |
| Radius18-Detail25-Masking0-Alternate | 2.228 | 1.294 |
| Radius25-Detail25-Masking0-Alternate | 3.404 | 2.010 |
| Radius30-Detail25-Masking0-Alternate | 4.105 | 2.512 |
| Radius25-Detail90-Masking0-Alternate | 3.649 | 1.704 |
| Radius25-Detail25-Masking40-Alternate | 1.264 | 0.981 |
| Radius05-Detail25-Masking0-Original | 2.499 | 0.556 |
| Radius25-Detail25-Masking0-Original | 3.928 | 1.400 |
| Radius30-Detail25-Masking0-Original | 4.890 | 1.991 |

The initial shared blur raised the mean RGB8 error for a positive local mask at Radius 2.5 from 0.598 to 0.889 within the fully covered region. The repaired candidate retains the established local radius kernel and takes the independently measured continuous response for global sharpening. The renderer reuses the same pass when the local and global schedules match. The native workspace and Photato API use this shared renderer. A synthetic XMP experiment initially used noncanonical namespace prefixes. A separate attempt fed the local mask to a global-only diagnostic entry point. The valid comparison used the project’s preserved XMP syntax and normal masked-render entry point.

Xcode built the repaired candidate. Fifteen focused tests passed, including the existing luminance and color Detail tests, new held-out Radius checks, and a combined positive local and global sharpening check. At RGB8 and RGB16, the production engine retained the improved outputs in all ten global cases and exactly matched build 883 in both measured positive local cases. The sixteen-bit inputs were converted from the chart originals. The Photoshop comparisons use RGB8.

The repaired renderer also reproduced all eleven original Radius anchor cases byte for byte on the two tested depths. The ten wider references and these anchors cover sixteen improved RGB8 comparisons and five unchanged Radius 1 controls.

Photato developed six Nikon D70s RAW recipes at full sensor-derived dimensions of 3,008 × 2,000. The native workflow retained the original NEF bytes and the editable adjustment recipe. This test covers native RAW development. The Adobe RAW comparisons are pending.

The 15 focused Debug checks and 673 optimized checks per architecture passed. The Intel lane ran under Rosetta. The signed Universal macOS 14+ ZIP passed both launch checks. It contains 104,391,737 bytes with SHA-256 `740cb339cc20cdbd44faf875add2f0acd61cdc8929082aeedeb2cd33c1279591`.

**Development progress.** 24d 0h 15m 14s of recorded work · 50% estimated Photoshop 2026 desktop workflow parity.

[Reference files](reference/camera-raw-sharpen-radius-884) · [Measurements and qualification](SOURCE_PUBLICATION_884.json).
