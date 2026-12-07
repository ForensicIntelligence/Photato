# Photato development build 1018

The public development branch carries build 1018. The release on GitHub’s main branch is build 1015. The development build keeps the existing 55% desktop workflow parity estimate. This checkpoint repairs behavior and test references within existing workflows.

## Repairs and proof

| Issue | Cause | Change and validation |
| --- | --- | --- |
| Imported PhotoCraft gradient samples changed at the final stop | PhotoCraft evaluates the last interval in Float32 when its parameter is exactly at the last stop. Returning the authored stop directly changes the red and blue words in the owned fixture. That also changes an RGB8 rounding tie from 25 to 26. | The importer retains the final-stop rule on the native gradient. The exact source-ramp and rendered RGBA8 fixtures exercise all five styles at three depths. Native archive and authenticated gradient state carry the same optional field. |
| Uncached RGB16 Smart Objects lost visible sample words | Original raster tiles can extend past the logical document bounds. The source-composite guard compared physical dimensions for equality and applied the RGB16 blend grid to the raster when that check failed. The decoded source was already exact. | The fast path uses logical canvas coverage and the flat renderer clips the region to the canvas. The independent probe reproduces all 28 original bound and unresolved RGB16 displacement references. The standard tests exercise the actual importer and renderer. |
| The RGB32 PSB crop assertion reported a lost sample | The test converted correct stored linear PSB words back to encoded sRGB and checked that display value against the original encoded input. The same one-word rounding difference occurs in an uncropped two-pixel control. | The test compares all 320,000 RGB32 channel words in their stored linear representation. It retains full exact RGB8 and RGB16 comparisons and the oversized PSD rejection. |
| Image Stack Mean and Median disagreed with two old RGB16 fixture words | The four eligible green values at the reported coordinate become 30,464, 31,360, 256 and 1,152 on the working compositor grid. Both statistics give 15,808, which stores as 31,616. The old fixture stores 31,615. | The test still checks the original two words before applying the independently calculated correction. It checks every resulting word in the ordinary and paged output. The original fixture bytes remain in Git. |

The current API and desktop routes use the same Swift implementation. In Photato's authenticated gradient schema, `interpolateFinalStop` is optional and affects a Classic fill with zero smoothness. Existing native gradient definitions retain their behavior when the field is absent. The new field is native metadata. PSD, PSB and GRD descriptors do not carry it. Adobe v2 defines no matching editable Gradient Fill command.

## Regression results

The full optimized Apple Silicon run accounted for all 6,590 cases. 6,560 passed, 14 failed and 16 skipped. There were no interruptions. 7 previously failing cases passed. No new cases failed.

Focused Apple Silicon recorded 71 passes out of 72 cases. Rosetta recorded 8 passes out of 8 cases. These targeted Intel checks do not stand in for a complete Intel run.

### Resolved test IDs

- `PhotoCraftImagingTests.LargeCropIOTests/testLargePSBCropRetainsEditedWordsAllDepthsAndPSDRejectsOversize`
- `PhotoCraftImagingTests.PagedImageStatisticsTests/testAll99LegacyProgramsRetainEverySampleBitInOrdinaryAndPagedPaths`
- `PhotoCraftImagingTests.PcraftFillImportTests/testImportedFillContentMatchesIndependentRustRGBA8`
- `PhotoCraftImagingTests.PcraftFillImportTests/testImportedGradientRampsMatchOriginalRustFloatBits`
- `PhotoCraftImagingTests.RelightImportTests/testUncachedRelightMatchesIndependentOriginalWords`
- `PhotoCraftImagingTests.SourceDisplacementImportTests/testBoundProgramsMatchIndependentOriginalMapWordsStrictly`
- `PhotoCraftImagingTests.SourceDisplacementImportTests/testUnresolvedSmartProgramsMatchOriginalIdentityExactly`

### Outstanding test IDs

- `PhotoCraftAppTests.PhotoBlendLegacyCaptureTests/testCaptureOpaqueBlendProgramsWithoutChangingSource`
- `PhotoCraftCoreTests.CloneStrokeSessionTests/testEveryPrefixMatchesPreservedPreOptimizationPixels`
- `PhotoCraftCoreTests.FocusStrokeSessionTests/testCompleteAndIncrementalPrefixesMatchPreOptimizationPixels`
- `PhotoCraftCoreTests.ShapeBlurKernelTests/testPhotoshopOwnedTriangleEightBitReference`
- `PhotoCraftCoreTests.ShapeBlurKernelTests/testPhotoshopOwnedTriangleFloatReference`
- `PhotoCraftImagingTests.LightingImportTests/testUncachedProgramsMatchIndependentOriginalWordsExactly`
- `PhotoCraftImagingTests.PagedCanvasRendererTests/testAll24PriorNativeStacksRemainBitExactThroughPagedComposition`
- `PhotoCraftImagingTests.PagedColorProfileTests/testDenseAndPagedRetainAllFrozenLegacyWordsAndExplicitErrors`
- `PhotoCraftImagingTests.PagedSoftProofTests/testAll104ProgramsMatchEveryFrozenLegacyAndPagedSampleBit`
- `PhotoCraftImagingTests.PcraftFilterImportTests/testUncachedProgramsMatchStrictOriginalEngineWords`
- `PhotoCraftImagingTests.PcraftSmartImportTests/testUncachedSmartRenderingMatchesExactOriginalEngineWords`
- `PhotoCraftImagingTests.PcraftTextImportTests/testUncachedSourceTextCompositeMatchesExactOriginalWords`
- `PhotoCraftImagingTests.SourceAdjustmentImportTests/testOriginalDepthEncodedCompositeWordsExactly`
- `PhotoCraftImagingTests.SourceLayerEffectTests/testAllOriginalEffectReferenceWordsExactly`

The Shape Blur triangle needs additional independent coverage controls. The current native area raster differs from Photoshop at one threshold cell. That difference changes the normalization of the Float32 footprint. The diagnostic that restored the old single-precision power made all historical Apple Silicon focus prefixes pass. Using the current widened power identified 112 unique differing operands, all of which agreed with an independent 85-digit calculation. The retained Intel test had more prefix differences, and three Clone prefix assertions still failed with the older power. The historical hashes remain intact. The remaining renderer and legacy source-import cases retain their exact assertions. Lighting reproduces 62 of 64 uncached references after the Smart Object fix. The translated RGB16 and RGB32 residuals are hidden RGB in eight pixels on the left padding column. A separate profile diagnostic restores all 16 historical profile outputs when it prepares RGB32 grayscale with the original ColorSync conversion. The current grayscale converter has separate Photoshop qualification. The old profile fixture setup remains unchanged in this build.

## Universal preview

The packaged PhotoCraftSwift build contains Apple Silicon and Intel executables with a macOS 14.0 minimum. The extracted ad-hoc signature and both offscreen workspace launches passed. The text and constant data match the corresponding optimized compiler outputs. The translated launch was checked using Rosetta. The archive SHA-256 is `699bbe9e5eca1596f4837986a192d39b56246ced1fbc44b428b34534a95ab936`.

Development time recorded at publication was 28d 11h 23m 55s. The remaining regression failures are tracked for the next development session. [Exact results](SOURCE_PUBLICATION_1018.json) · [Developer diary](../../DEVELOPER_DIARY.md) · [Build download](../../downloads/Photato-universal.zip)

The diary and source links passed the publication checks. The historical evidence audit retains the same 695 missing local artifact references recorded at build 1017. The regenerated index covers all 1,018 milestones.
