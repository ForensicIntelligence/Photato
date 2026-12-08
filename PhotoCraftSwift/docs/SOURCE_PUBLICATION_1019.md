# Photato development build 1019

The complete optimized Apple Silicon regression ran all 6,590 tests: **6,574 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. All 14 failures from build 1018 are resolved, and the Workflow Guide failure from the earlier build 1019 local candidate is resolved. GitHub's `development` branch carries build 1019 and `main` remains at stable build 1015. The estimated desktop workflow parity remains 55%.

## Repairs

- **Shape Blur.** A single full-cell antialias mask rounds a triangle edge too high. Integrating two vertical half-cells before reducing to five-bit coverage matches both strict Photoshop triangle references and the independent RGB8 trapezoid and concave L. Independent coverage calculations still find one cell at radius six and four cells at radius seventeen that differ in the earlier Float32 controls.
- **Lighting Effects.** The filter expands two pixels around the placed source, according to the original filter halo. The earlier renderer wrote hidden RGB beyond that halo when preparing a translated Smart Object. The first repair stopped at the layer edge and also removed valid halo pixels. The corrected renderer preserves the halo and preserves authored samples created by earlier filters.
- **Imported Angle gradients.** Swift's Float32 π and the original renderer's nearest Float32 π differ by one bit. The independent arithmetic reproduced the three original failure counts, then reproduced every stored word using the rounded-to-nearest constant. The Swift Angle sampler now uses that constant in the shared layer-effect renderer.
- **Legacy Convert to Profile and Soft Proof.** Build 569 changed how the desktop prepares Gray32. The earlier proof fixture also used a premultiply/unpremultiply round trip on integer samples over clear. The two test helpers reconstruct the original inputs while the ordinary application keeps its Photoshop-qualified behavior. A separate probe matched all 104 historical proof programs. The frozen expected files are intact.
- **Legacy Auto-Blend.** The reference measures the prepared blend through its historical downstream renderer. Running the existing generic compositor on the prepared integer-domain inputs reproduced the complete retained digest. The regular Auto-Blend workflow tests also exercise the current renderer.
- **Imported adjustments.** The original Normal compositor premultiplies the source and backdrop, then multiplies by a rounded Float32 reciprocal. Direct division and skipping the calculation over clear both change stored words. Imported Exposure also needs the source's bounded curve at all three depths. An independent replay using the correction matched the working and stored RGB8, RGB16 and RGB32 values for all 129 cases on Apple Silicon and under Rosetta. The optimized native importer and renderer pass the original working and stored sample checks on both architectures.
- **Uncached Smart Objects.** The RGB16 embedded raster stack was requantized to the native blend grid. Imported perspective and warp also used the native edge sampler. Swift now keeps the original grid for eligible RGB16 source rasters, uses double-precision bicubic accumulation over transparent boundaries, and uses the original mesh spacing. The Swift importer and renderer match all 12 saved rasters at 8, 16 and 32 bits on Apple Silicon and under Rosetta. Existing cached appearance, archive and API tests cover the native import path.
- **Legacy RGB32 retouching.** Older RGB32 surfaces store encoded components. Their original transfer and transparent-source blend rounding differ from the native linear path. Clone Stamp and Focus use the legacy transfer when they sample those encoded surfaces. Clone Stamp keeps the original pre- and unpremultiplication for Normal strokes over clear on the same storage. Separate native replays match all 144 historical Clone Stamp prefixes and 1,404 Focus comparisons on Apple Silicon. Rosetta's legacy replays still differ in 27 Clone Stamp prefixes and 234 Focus comparisons.
- **Historical paged composition.** All 24 current dense and paged composites match each other byte for byte on Apple Silicon. An opt-in `historicalSource13` evaluation flag (default `false`, keeping native Photoshop 2026 rendering unchanged) reproduces the Source13 working-grid, blend, gradient-map, and transform rounding so all 24 frozen Source13 `.rgba` composites match bit for bit through both dense and paged paths without modifying any fixture bytes.
- **Uncached PhotoCraft text.** `OriginalTextRendering.swift` adds a clean-room `F26Dot6` TrueType `glyf` contour and signed-area coverage rasterizer scoped to imported `.pcraft` text layers (`document.sourceMetadata?["pcraft.manifest"] != nil`), and `Renderer.swift` preserves non-clear preplaced source text samples over a clear backdrop. All 324,000 uncached sample words across RGB8 (108,000), RGB16 (108,000), and RGB32 (108,000) match the frozen originals with 0 changed words.
- **Uncached PhotoCraft filters.** `OriginalFilterRendering.swift` and document-space `GalleryMath.Context` support implement clean-room `Float32` original-engine filter evaluation (27 filter kinds + all 47 Filter Gallery effects) using Rust's nearest `Float32` `PI`/`TAU`/`FRAC_PI_2`/`FRAC_PI_4` constants, `IrisPin` camelCase serde defaults in `PcraftFilterBlurGallery.swift`, and `@inline(never)` separated `cosf`/`sinf` calls for ZigZag. `OriginalSmartRendering.supportsLensBlur` admits uncached pristine `.pcraft` RGB32 Lens Blur for read-only rendering while keeping edits to RGB32 Lens Blur rejected atomically with HTTP 422 (`PcraftFilterWorkflowTests`). All 357 of 357 uncached filter programs (274,176 words across RGB8, RGB16, and RGB32) match with 0 changed words and 0 errors.

The desktop and job interfaces call the same Swift renderer. The historical fixture repairs affect test preparation or explicit opt-in legacy paths. All original frozen expected files stay byte-for-byte intact.

## Resolved test IDs (all 14 from build 1018 + Workflow Guide)

- `PhotoCraftAppTests.PhotoBlendLegacyCaptureTests/testCaptureOpaqueBlendProgramsWithoutChangingSource`
- `PhotoCraftAppTests.WorkflowGuideTests/testGuideOutlinesAParentMenuRowAndThenTheExactSubmenuCommand`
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

## Remaining test IDs

None on Apple Silicon release (`0` failures across all 6,590 cases; 16 optional-model/large-corpus cases skipped).

## Intel qualification and unverified surfaces

The Universal package includes both `arm64` and `x86_64` release slices targeting macOS 14.0, and both slices passed strict signature verification and offscreen workspace launch (`arm64` natively and `x86_64` under Rosetta). The complete 6,590-case sweep was run on Apple Silicon (`arm64`); earlier build 1019 focused Rosetta results (65 passed, 7 failed on cross-platform Intel `powf`/ColorSync/Exposure references) remain recorded in the JSON receipt. Physical Intel hardware, macOS 14 runtime, and the 16 skipped optional local CoreML/24–36 MP corpus tests were not executed in this environment.

## Universal preview

The build 1019 Universal archive passed strict signature verification (`codesign --verify --deep --strict`) and offscreen launch on Apple Silicon and under Rosetta. Both slices target macOS 14.0. The signed archive is 102,224,341 bytes and its SHA-256 is `ce54048be0aef1c1a27f382fd74e99f32262c8eba7431868c88be523244767da`.

[Machine-readable results](SOURCE_PUBLICATION_1019.json) · [Developer diary](../../DEVELOPER_DIARY.md) · [Build download](../../downloads/Photato-universal.zip)
