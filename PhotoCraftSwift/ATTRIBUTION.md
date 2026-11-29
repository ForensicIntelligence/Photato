# Attribution

Photato, is an independent native Swift fork/port of [PhotoCraft](https://github.com/storytold/photocraft), originally developed in Rust by the ArtCraft Team and PhotoCraft contributors. Native Swift source and documentation are distributed under **MIT OR Apache-2.0**, at the recipient’s option. Original copyright notices and both license texts are retained. Third-party portions retain the licenses listed below.

| Content | Source | License / terms |
|---|---|---|
| Local prompt inpainting runtime | Pinned [GuernikaKit, RandomGenerator and Schedulers](Vendor/README.md) Swift source. GuernikaKit builds on Apple ML Stable Diffusion. | [MIT and Apache-2.0](Vendor/LocalDiffusion-Licenses.txt). Model weights have separate [terms and provenance](docs/LOCAL_GENERATIVE_FILL.md). |
| Lens Blur | PhotoCraft crates/algo/src/blur2.rs polygon iris/depth/highlight/noise equations and engine/src/filters_ext.rs; native Swift prefix-sum implementation with explicit clamped edges, live mask/channel references and independent SwiftUI/API integration. Exact Rust/Adobe pixel equivalence is unqualified. | MIT OR Apache-2.0 |
| Filter Gallery catalogue, 47 artistic effects, procedural textures and synthetic reference images | PhotoCraft crates/algo/src/{artistic,artistic_fx,fxutil,noise}.rs; native Swift translation with independent SwiftUI workspace and shared command/API integration. Fixtures execute original Rust kernels through sequential/RGBA adapters. These are upstream clean-room approximations, not Adobe algorithms or artwork. | MIT OR Apache-2.0 |
| Live shapes | Rectangle/ellipse/polygon geometry adapted from PhotoCraft crates/vector/src/shapes.rs; independent native Swift arrows, retained components, stroke/paint renderer, UI, presets and API. Adobe desktop documentation guides interaction; no Adobe preset artwork copied. | MIT OR Apache-2.0 |
| Object Finder | Independent native Swift instance cache, hover preview, selection, lifecycle and API using Apple Vision and Adobe's documented desktop workflow. No Rust Object Finder implementation was found; builds on existing native selection/mask infrastructure. No Adobe model/assets bundled. | Native Swift: MIT OR Apache-2.0; Apple system framework |
| Mask All Objects | Independent native per-instance Vision mask/group integration following Adobe's documented workflow. PhotoCraft engine/src/layer_menu_cmds.rs was reviewed; its combined-mask limitation is not reproduced. Uses Apple system Vision; no Adobe model or assets bundled. | Native Swift: MIT OR Apache-2.0; Apple framework supplied by macOS |
| Select and Mask guided matting, edge refinement and color decontamination | PhotoCraft crates/algo/src/matting.rs and engine/src/smartselect_cmds.rs; native Swift translation, Accelerate convolution and independent brush/workspace integration | MIT OR Apache-2.0 |
| Editable type and PSD TySh/EngineData | PhotoCraft crates/doc/src/text.rs and crates/text/src/{engine_data,psd}.rs; bounded native model/codec translation, including vertical orientation, OpenType flags and small capitals, with Apple TextKit rendering and editing | MIT OR Apache-2.0 |
| Editable Smart Filter pipeline and filterFX/FEid cache/mask records | PhotoCraft engine/src/smart_cmds.rs, io/src/smart_map.rs and psd/src/filter_effects.rs; bounded native Swift translation in SmartFilters and PSDSmartFilters | MIT OR Apache-2.0 |
| Embedded Smart Object source/cache model and PSD linked/placed records | PhotoCraft crates/doc/src/lib.rs, engine/src/smart_cmds.rs, io/src/linked.rs and smart_map.rs; bounded native Swift translation in SmartObject and PSDSmartObjects | MIT OR Apache-2.0 |
| Ported blend math and architectural behavior | [PhotoCraft](https://github.com/storytold/photocraft), ../photocraft-main; see retained NOTICE and licenses | MIT OR Apache-2.0 |
| Local Blur, Sharpen and Smudge kernels | PhotoCraft crates/algo/src/retouch.rs and paint/src/retouch.rs; numerical Swift port with native sequential editing and alpha-aware stroke mixing | MIT OR Apache-2.0 |
| Pattern sampling, identity and PAT interchange | PhotoCraft crates/compose/src/pattern.rs, doc/src/pattern.rs, psd/src/patterns.rs and compression.rs; bounded native Swift port | MIT OR Apache-2.0 |
| Seven procedural pattern tiles | PhotoCraft crates/engine/src/pattern_cmds.rs, explicitly designated original CC0 procedural assets by upstream | CC0-1.0 |
| Magic Wand and Paint Bucket color regions | PhotoCraft crates/algo/src/selection.rs (wand_region) and paint.rs; native span flood, antialiasing and region filling with layer/mask integration | MIT OR Apache-2.0 |
| Dodge/Burn and Sponge toning equations and spacing-normalized dab strength | PhotoCraft crates/algo/src/retouch.rs and engine/src/retouch_cmds.rs; translated to Swift | MIT OR Apache-2.0 |
| Clone Stamp round-tip falloff, flow accumulation and source-mapping behavior | PhotoCraft crates/paint/src/lib.rs, render.rs and engine/src/presets/clone_source.rs / retouch_cmds.rs; translated/adapted to Swift | MIT OR Apache-2.0 |
| Spot Healing patch completion, proximity match and texture synthesis | PhotoCraft crates/algo/src/inpaint.rs and engine/src/retouch_cmds.rs; deterministic Swift port, bounded cancellable native repair workflow | MIT OR Apache-2.0 |
| Healing Brush membrane solver and seamless cloning | PhotoCraft crates/algo/src/poisson.rs and engine/src/retouch_cmds.rs; numerical Swift port with bounded cancellable storage and shared stroke handling | MIT OR Apache-2.0 |
| Gradient geometry, ramp, interpolation, dither and preset transport | PhotoCraft crates/compose/src/gradient_fill.rs, fill_layout.rs, effects.rs; crates/io/src/gradient_bake.rs; crates/color/src/lib.rs; crates/engine/src/preset_import_cmds.rs; crates/psd/src/grd.rs and descriptor.rs; translated/adapted to retained Swift controls | MIT OR Apache-2.0 |
| Classic Gradient paint geometry and live canvas interactions | PhotoCraft crates/algo/src/paint.rs, crates/ui-egui/src/gradient_ui.rs and stroke_constraint.rs, crates/engine/src/gradient_fill_cmds.rs; translated/adapted into native Swift commands, gesture drafts and AppKit/SwiftUI controls | MIT OR Apache-2.0 |
| Gradient library organization and preset application | PhotoCraft crates/engine/src/presets/gradients.rs, crates/ui-egui/src/preset_panels.rs and preset_files_ui.rs; adapted into native Swift persistence, folders and AppKit/SwiftUI controls | MIT OR Apache-2.0 |
| Color Lookup LUT parsers, interpolation and PSD clrL mapping | PhotoCraft crates/cms/src/lutfile.rs, compose/src/adjust.rs and io/src/adjust_map.rs; native Swift with retained domains, shapers and source files | MIT OR Apache-2.0 |
| Liquify brush displacement, freeze masks, reconstruction and mesh sampling | PhotoCraft crates/algo/src/liquify.rs and ui-egui/src/liquify_ui.rs; native Swift port with separate Apple Vision face detection and native feature deformation | MIT OR Apache-2.0 |
| Eight generated Photato grading looks | PhotoCraft cms/lutfile.rs builtin formulas, explicitly dedicated to CC0; no Adobe LUT assets redistributed | CC0 |
| Classic color adjustments (Vibrance, Black & White, Photo Filter, Channel Mixer, Selective Color) | PhotoCraft crates/doc/src/adjust.rs, compose/src/adjust.rs and io/src/adjust_map.rs; translated to native Swift, with explicit validation and neutral-gray preservation | MIT OR Apache-2.0 |
| Gradient Map controls, adjustment integration and PSD grdm transport | PhotoCraft crates/doc/src/adjust.rs, compose/src/adjust.rs, io/src/adjust_map.rs and engine/src/adjust_params.rs; native retained controls and reference-qualified RGB8 tone lookup | MIT OR Apache-2.0 |
| PSD prediction and HDR metadata | PhotoCraft crates/psd/src/compression.rs and hdr.rs, translated to Swift | MIT OR Apache-2.0 |
| DEFLATE compression | macOS system zlib, dynamically linked; no library source or binary redistributed | zlib license |
| PSD interchange implementation | Original Swift implementation from Adobe's public Photoshop File Formats Specification and PhotoCraft format-module structure | Port source: MIT OR Apache-2.0; specification is reference material, not bundled code |
| Hue/Saturation range overlap approximation | [psd-tools adjustment implementation](https://github.com/psd-tools/psd-tools/blob/1b8c1d404d1b976748e7dbbca33ed5898663371b/src/psd_tools/composite/adjustments.py), Copyright (c) 2019 Kota Yamaguchi; native Swift adaptation of its empirical grid and saturation contribution, with algebraic range lightness and finite positive boost | MIT; see LICENSE-psd-tools, also bundled in the app and displayed in Licenses & Credits |
| Field Notes procedural landscape and layout | Original artwork generated in Sources/PhotoCraft/DemoDocument.swift for this port | MIT OR Apache-2.0 |
| Interface and document fonts | macOS system fonts, not redistributed | Apple system-font terms |
| Interface symbols | SF Symbols rendered by macOS, not redistributed as standalone artwork | Apple SF Symbols terms |

No Adobe, Photoshop, ArtCraft or third-party brand artwork is bundled.

The Photato application icon is the project maintainer's supplied `../PhotatoIcon.png`, copied unchanged to `Assets/PhotatoIcon.png`. The build produces macOS icon sizes from this artwork. This is Photato branding, separate from the upstream authors' artwork and notices.

## Digital Negative

This product includes DNG technology under license by Adobe. The Swift metadata writer uses the public [DNG format specification](https://helpx.adobe.com/camera-raw/desktop/dng-and-file-formats/digital-negative.html).

## Test material

Layer alignment/distribution uses an independent Swift implementation informed by PhotoCraft `crates/engine/src/layer_multi_cmds.rs` and original Photoshop 2026 experiments. The 26 single-operation input/reference pairs and one consecutive-command reference in `Tests/PhotoCraftImagingTests/Fixtures/layout` contain only original procedural rectangles, licensed MIT OR Apache-2.0. Their generators, source hashes and limits are recorded in `docs/LAYER_LAYOUT_REFERENCES.json` and development steps 053–054. The core expected-position fixture is independently decoded from those saved files. These fixtures are excluded from the app bundle; no Adobe code, preset or artwork is included.

The gradient oracles execute the original Rust geometry, interpolation, opacity, HSB conversion, dither, GRD and descriptor code. `docs/GRADIENT_ORACLE.json`, `docs/GRADIENT_PRESET_ORACLE.json` and `docs/GRADIENT_TOOL_ORACLE.json` record source and generated fixture hashes. These algorithm/format fixtures retain MIT OR Apache-2.0 terms and are excluded from the app. The installed Photoshop default and legacy GRD libraries were inspected read-only, including their `phry` folder extensions; no installed preset data or rendered samples are copied into the source or app. The gradient atlas uses original test colors.

The pattern oracle executes original Rust sampling, identity, procedural preset and PAT/PackBits methods with standalone storage adapters. Hashes are in `docs/PATTERN_ORACLE.json`. Generated algorithm fixtures retain MIT OR Apache-2.0 terms; procedural tile pixels are upstream CC0. Installed Photoshop PAT libraries were inspected read-only for compatibility; those installed-library files and pixels are not copied into the source or application bundle. Reports from that inspection retain metadata and hashes only.

The focus/smudge oracle executes the original Rust numerical methods with minimal standalone storage adapters. Source and fixture hashes are in `docs/FOCUS_ORACLE.json`. This generated test data uses upstream MIT OR Apache-2.0 terms and is excluded from the app bundle.

The color-region oracle executes the original Rust `wand_region`, using its sequential row loops and standalone storage adapters. Source and fixture hashes are in `docs/COLOR_REGION_ORACLE.json`. Its 240 cases retain upstream MIT OR Apache-2.0 terms and are excluded from the app bundle.

The toning oracle executes unmodified Rust numerical functions, with only serde traits removed from the standalone harness. `docs/TONING_ORACLE.json` records the source and fixture hashes. These generated test vectors use the upstream MIT OR Apache-2.0 terms and are excluded from the app bundle.

The inpainting oracle is generated by executing the original Rust numerical functions with inert cancellation/progress and their existing sequential scheduling paths. The fixture covers patch completion, texture synthesis and proximity matching; `docs/INPAINT_ORACLE.json` records source and output hashes. It is generated test data under the upstream MIT OR Apache-2.0 terms and is excluded from the app bundle.

The source distribution includes a Photoshop-rasterized derivative of psd-tools `mask.psd`, under the MIT license in `Tests/PhotoCraftImagingTests/Fixtures/LICENSE-psd-tools`. `provenance.json` in that directory records origin, preparation and hashes. The feather and 16/32-bit precision fixtures are original generated test data, re-saved with Photoshop. PSD compression vectors are original deterministic Python/zlib data; their generator and provenance are included. Test files are not embedded in the app. Downloaded reference corpus files retain their upstream licenses and are excluded from version control.

Eight additional unmodified psd-tools adjustment PSDs are bundled only with the tests, under the same MIT notice: four Hue/Saturation references and four RGB/8 and RGB/16 Threshold/Posterize references. Their hashes and pinned commit are recorded in `artifacts/psd-adjustment-fixture-manifest.json` and `artifacts/psd-tonal-step-fixture-manifest.json`; `scripts/fetch-adjustment-fixtures.py` reproduces them. Their metadata records Photoshop 27.1 (Windows) saves. They supply independent saved-composite and format references; no Adobe preset, application code or branded assets are included. Colorize's corrected lightness ordering is independently implemented in Swift and checked against these pixels; psd-tools' documented HSL processing order was also consulted. Threshold and high-depth Posterize use equations checked against the saved references; psd-tools’ Threshold rounding was also consulted; their remaining pixel differences are recorded explicitly.

Three unmodified pattern PSD fixtures from the MIT-licensed psd-tools repository are included in the test resources. Their pinned commit, hashes and paths are recorded in `artifacts/psd-pattern-fixture-manifest.json`; `scripts/fetch-pattern-fixtures.py` reproduces them. These PSDs contain embedded pattern sample pixels, including Adobe-named presets from their original documents. They are interoperability fixtures, not Photato presets, and are excluded from the application bundle. The earlier installed-PAT inspection did not copy any installed Adobe libraries. The linked fill-frame placement adapter follows PhotoCraft `crates/compose/src/lib.rs`; the native implementation is covered by the upstream MIT OR Apache-2.0 attribution.

Five additional unmodified gradient PSD fixtures from the same MIT-licensed psd-tools repository are included only in test resources. Their pinned commit, hashes and creator metadata are recorded in `artifacts/psd-gradient-fixture-manifest.json`. A Photoshop CC 2018 gradient fixture supplies an exact stored-channel reference; its minimal companion has a blank white merged preview. The source-derived mask-frame and canvas-angle models come from `crates/compose/src/lib.rs` and `crates/engine/src/canvas_geom.rs`. PSD merged white matting follows the format behavior documented by `crates/io/src/pixels.rs`, independently qualified against saved fixture channels. No test fixtures are packaged into Photato.

Three unmodified synthetic Gradient Overlay PSDs from psd-tools are included only with the imaging tests under the same MIT license. Their source paths, Git blob IDs and SHA-256 hashes are in `Tests/PhotoCraftImagingTests/Fixtures/PSDGradientOverlay/provenance.json`.

Five Photoshop 2026 Gradient Map PSDs were authored through the available app from an original deterministic RGBA probe. They contain generated test colors, a black-to-white map and Photoshop-generated document metadata; no installed gradient libraries were copied. `docs/GRADIENT_MAP_FIXTURES.json` records hashes and acquisition details. `scripts/generate-gradient-map-probe.py` reproduces the source PNG, and `scripts/inspect-gradient-map-reference.py` independently inspects saved records and merged channels. These original interoperability fixtures are test resources under this project’s MIT OR Apache-2.0 terms and are excluded from the app. One preserved native export was opened in Photoshop to inspect editable controls; it is not a pixel-equivalence reference.

Seven further Photoshop-saved original probes qualify Stripes Map/Fill behavior and record unimplemented Smooth behavior; an eighth native RGB32 fixture verifies legacy retention and export rejection. `docs/GRADIENT_STRIPES_FIXTURES.json` records every hash, preserved native input and independent recalculation check. These are original generated interoperability fixtures under the project’s MIT OR Apache-2.0 terms, excluded from Photato. No installed presets or Adobe implementation code are copied.

An additional original 65,536-pixel RGB16 alpha/color matrix was recalculated and saved through Photoshop 2026 to qualify merged transparency rounding. Its generator, original input and saved reference hashes are recorded in `docs/RGB16_MATTE_REFERENCES.json`. The fixture uses MIT OR Apache-2.0 terms, is excluded from the app bundle, and contains no user image or copied Adobe implementation.

`Tests/PhotoCraftImagingTests/Fixtures/gradient-map-stop-limits.json` contains original procedural Gradient Map records and records extracted from their Photoshop 2026 saves. Five cases document retention of 100 color/opacity stops and truncation of 101. `docs/GRADIENT_MAP_LIMIT_REFERENCES.json` records source hashes, warning observations and the independent decoder. This original interoperability data is MIT OR Apache-2.0, excluded from the app bundle, and includes no user imagery or copied Adobe code/presets.

The RGB16 Gradient Map tone fixtures contain 131,072 measured tone indices and three original 65,536-pixel Stripes documents saved by Photoshop 2026, including reverse and varying alpha. The tone vectors are extracted from saved identity outputs, independently of the native coefficient equation. `docs/GRADIENT_MAP_TONE_REFERENCES.json` records provenance and hashes. The companion 224 RGB8/float vectors capture the preceding native behavior and are regression data, not Photoshop references. All are original generated data under MIT OR Apache-2.0, excluded from the app bundle; no user imagery, Adobe source or installed presets are included.

The Classic RGB16 corpus contains 21 original procedural gradient references and four original Photoshop-saved PSDs. Expected lookup samples were extracted independently from saved merged pixels; no candidate renderer generated the expectations. The native arithmetic is an independent implementation derived from those observations. `docs/CLASSIC_GRADIENT_RESEARCH.json` records provenance, hashes and the two unresolved one-level sample positions. These test fixtures use MIT OR Apache-2.0 and are excluded from the app bundle.

The Layer Via fixtures contain original procedural source/copy/cut documents saved through Photoshop 2026. Three alpha-plane matrices independently qualify 196,608 source/selection pairs across RGB/8, RGB/16 and RGB/32. The 27 small PSD companions remove only the saved selection channel and its resource metadata, retaining all layer records/pixels; full originals and derivation hashes are recorded in `docs/LAYER_VIA_REFERENCES.json`. No Adobe code, installed presets or user pixels are copied. These original interoperability fixtures use MIT OR Apache-2.0 and are excluded from the app bundle.

## Changes from upstream

The native implementation lives in `Sources/`; tests, packaging and documentation here are new or adapted for this fork. It replaces the Rust application/engine with Swift, AppKit, SwiftUI, CoreGraphics, CoreText and ImageIO, with optional system AI integration. See `docs/DEVLOG.md` and `docs/STATUS.md` for the implemented scope and known gaps. The original Rust snapshot in the sibling directory has not been modified.

The layer-merge corpus contains original procedural RGB8/16/32 two-layer color/alpha matrices and small off-canvas/hidden-layer workflow documents saved by Photoshop 2026. Four independent matrices supply 262,144 exact raw RGBA kernel expectations. The fixtures, independent extraction scripts and newly derived Swift arithmetic use MIT OR Apache-2.0 terms; no Adobe implementation code or user artwork is included. Provenance, hashes and limits are recorded in `docs/LAYER_MERGE_REFERENCES.json`. Test fixtures are excluded from the app bundle.


The step116 `original-profile-down-rgb32.rgba` test fixture is a direct channel extraction from the existing procedural Photoshop step058 `photoshop-down-rgb32.psd` reference. It introduces no external artwork or implementation. Source/output hashes, extraction layout and provenance are recorded in `docs/WORKING_PROFILE_REFERENCES.json`.

Step119 adds native PSD/PSB framing informed by PhotoCraft `crates/psd/src/header.rs`, `tagged.rs` and `compression.rs` under MIT OR Apache-2.0. Twelve original procedural PSB files exercise version2 framing/compression; their generator and provenance are included under the same project terms. Ten unmodified PSD/PSB pairs from psd-tools commit `b1b454baa5fdc4d72e26b9b4bd29b2e8ad1fb93b` are test-only interoperability resources under the included MIT license. `Tests/PhotoCraftImagingTests/Fixtures/psb-corpus/provenance.json` records their original paths and hashes. Their Photoshop capture dates/versions are not asserted; one pair remains explicitly unsupported. None of these test documents is packaged into Photato.

Original PhotoCraft content-address decoding uses a native Swift BLAKE3-256 implementation following the official CC0 reference algorithm (BLAKE3-team/BLAKE3, commit f55849f89cd85083c1c9daa2c5de20766f309c00). Official unkeyed test vectors are distributed under CC0; their license is retained with the Pcraft test fixtures. https://github.com/BLAKE3-team/BLAKE3 . Zstandard framing and entropy decoding follow RFC 8878 and the official format specification; no Rust or external Zstandard library is linked into Photato.


Step154 adds six original procedural mask-boundary documents under `Tests/PhotoCraftImagingTests/Fixtures/MaskBoundary`, opened and saved through Photoshop2026 to observe feathering at canvas and off-canvas raster edges. They contain only generated white/black/gray test pixels and document metadata, under MIT OR Apache-2.0. Their manifest records each source, hash and capture provenance. No Adobe code, installed preset, user image or third-party artwork is included; these fixtures are excluded from the app bundle. The native mask-boundary correction is independently implemented from these observations, and broader feather-kernel/vector/Photoshop byte equivalence remains unqualified.


Step175 Auto-Align translates/adapts PhotoCraft `crates/algo/src/features.rs`, `panorama.rs`, `photo_util.rs`, `transform.rs` and `crates/engine/src/align_cmds.rs` under MIT OR Apache-2.0. Harris/steered-BRIEF descriptors, robust motion fits, projection geometry and graph/joint registration run entirely in Swift. The test-only PhotoAlign synthetic texture and original-Rust corner/descriptor oracle use the same license, with source hashes and generation provenance. The installed Photoshop scripts supplied only action vocabulary facts; no Adobe code, presets or photos are redistributed. Lens fitting, exact Photoshop algorithms and full parity remain unqualified.

Step176 Photomerge source collection, union-canvas/new-document construction and layer output are informed by PhotoCraft `crates/engine/src/photo_cmds.rs` (MIT OR Apache-2.0), using the existing native Swift alignment/blending engines. Color conversion uses Apple ColorSync. New workflow tests crop the original step175 synthetic texture; no Adobe code, images or user documents are redistributed. Published Photoshop API routes are not extended with invented Photomerge endpoints.


## Step177: Native HDR merge

`HDRMergeMath.swift`, `HDRToneMapping.swift` and the native HDR workflow translate PhotoCraft’s `algo/hdr.rs`, HDR portions of `tone.rs`, and `engine/photo_cmds.rs` (MIT OR Apache-2.0). Dense response recovery uses Apple Accelerate from Swift. The synthetic HDRMerge fixture and original-Rust oracle are documented in `Tests/PhotoCraftAppTests/Fixtures/HDRMerge/manifest.json`. This is source-port evidence, not a Photoshop pixel oracle; no Adobe binary code or private image was copied.

## Step178: Native image stacks

`ImageStackMode.swift` and `ImageStack.swift` translate the eleven operators and source-layer sampling in PhotoCraft `algo/stack.rs`, `engine/smart_cmds.rs` and `engine/automate_cmds.rs` (MIT OR Apache-2.0). Synthetic fixtures and the original-Rust oracle are recorded in `Tests/PhotoCraftAppTests/Fixtures/ImageStack/manifest.json`. Adobe public documentation and read-only installed Statistics.jsx protocol inspection inform workflow/action interoperability; no proprietary implementation code or private images are copied. Native32-bit summation retains extended values; exact Photoshop normalization and PSD statistical metadata remain unqualified.

### Warp (step179)

`Sources/PhotoCraftCore/Warp.swift` translates `photocraft-main/crates/geom/src/warp.rs` (MIT OR Apache-2.0), including preset approximations and exact Bézier subdivision. `WarpRaster.swift` follows the triangle/UV overlap convention of `crates/algo/src/warp.rs`, with native bounded work and HDR sampling. These upstream preset formulas are approximations, not Adobe algorithms. Synthetic oracle fixtures preserve their source hashes and adapter provenance in `Tests/PhotoCraftAppTests/Fixtures/Warp/manifest.json`.

### Puppet Warp (step180)

`Sources/PhotoCraftCore/PuppetWarp.swift`, `PuppetSolver.swift` and `PuppetEngine.swift` translate the coverage-mesh and cotangent ARAP/ASAP pin workflow in `photocraft-main/crates/algo/src/puppet.rs` (MIT OR Apache-2.0). The native implementation adds bounded work, cancellation, HDR-aware sampling and native Smart Filter integration. Synthetic solver fixtures use original Rust matrix/solver arithmetic; see `Tests/PhotoCraftAppTests/Fixtures/Puppet/manifest.json`. This does not establish Adobe algorithm or pixel equivalence.

### Perspective Warp (step181)

`Sources/PhotoCraftCore/PerspectiveWarp.swift` and `PerspectiveEngine.swift` translate linked-plane homographies, shared-edge correction and straightening from the original PhotoCraft `crates/algo/src/perspective.rs` and `transform.rs` (MIT OR Apache-2.0). The native implementation reuses the Swift homography and HDR sampler, adds validation/work limits and persistent edge locks, and shares the native preview/history/API path. Synthetic fixtures use original Rust geometry arithmetic. This does not establish Photoshop pixel equivalence.

Selection tools (step192): `SelectionGraph.swift`, `SelectionColorModel.swift`, `SelectionSegmentation.swift`, `QuickSelection.swift` and `ObjectSelection.swift` translate the original PhotoCraft `crates/algo/src/segment/{maxflow,gmm,mod,quick,grabcut}.rs` implementations into native Swift under the same MIT OR Apache-2.0 terms. They retain graph-cut/GMM/geodesic and full-resolution boundary refinement concepts; native cancellation, bounds and lasso integration are additions. No Adobe source or assets are incorporated.

The native sky segmentation in `SkySelection.swift` translates PhotoCraft `crates/algo/src/segment/sky.rs` under MIT OR Apache-2.0, reusing its color-model and guided-filter work. Native bounds/cancellation and two-stage tile halos are added. Sky replacement composition uses native editable masks/adjustment layers; no Adobe images, presets or model weights are bundled.

Focus Area (step194) translates the local Laplacian-energy, percentile normalization, guided cleanup and upsampling design from `photocraft-main/crates/algo/src/segment/focus.rs` (MIT OR Apache-2.0) into native Swift. Range direction follows Adobe's documented UI rather than the source's reversed convention. Auto threshold/noise estimation and the native workflow are Photato additions; exact Adobe equivalence is unqualified.

Select People (step197): independently implemented Swift integration of Apple Vision person-instance masks, native thumbnails/hover/picker, multi-person selection and shared API. No third-party model weights or runtime bundled. NASA photographs used only for local non-promotional validation are retained with provenance outside application/source assets.

Optional person-feature model (step198): Google MediaPipe multiclass selfie segmentation, model card May10,2023, author Adel Ahmadyan/Google; the official model card specifies Apache License2.0. Original TFLite SHA256 `c6748b1253a99067ef71f7e26ca71096cd449baefa8f101900ea23016507e0e0`. Independently translated into Core ML operations with original learned weights; changed format and native preprocessing/postprocessing are documented in `docs/PEOPLE_FEATURE_REFERENCES.json`. The model is not suitable as proof of pixel-perfect or Photoshop-equivalent masks. Generated weights are excluded from source PRs and may be included as an optional validated resource in app distributions. Python/TensorFlow/TFLite/CoreMLTools are build-time tools, not shipped runtimes.

### Native Pen and selection tracing (step200)

`Sources/PhotoCraftCore/PathConstruction.swift` and `Sources/PhotoCraftImaging/PathTracing.swift` adapt the cubic least-squares and marching-squares approach from PhotoCraft `crates/vector/src/trace.rs` (MIT; upstream notices retained). The native fitter omits Newton reparameterization and adds independent work limits. Curvature tool interactions and AppKit/API integration are new native Swift work, informed by Adobe documentation; no proprietary Adobe code or assets are used.

Step202 editable shaped text reuses the native Warp formulas translated from PhotoCraft `crates/geom/src/warp.rs`, following the editable outline approach in `crates/text/src/{warp,render}.rs` (MIT OR Apache-2.0). Core Text supplies glyph shaping and font outlines; path placement, fitting, anchored history and native Swift controls are original port integration. Adobe documentation informs workflow vocabulary only; no Adobe code, fonts or artwork is redistributed. Warp formulas and fit behavior are not claimed to be Adobe-identical.

Step212 native distortion filters translate inverse-map mathematics and deterministic noise from PhotoCraft `crates/algo/src/{distort,distort2,noise}.rs` under MIT OR Apache-2.0. Premultiplied high-depth sampling, embedded map storage, native controls, history and API integration are Swift additions. Wave evaluates the full supported generator range; Displace uses byte128 as neutral. These differences and unqualified Photoshop numerical/descriptor equivalence remain documented. No Adobe implementation code is incorporated.

Step213 native Pixelate filters translate PhotoCraft `crates/algo/src/pixelate.rs`, with the deterministic hash, jittered cells and unpremultiplication helpers from `noise.rs`/`fxutil.rs` (MIT OR Apache-2.0). Original Rust code generates18 synthetic reference fixtures through whole-layer RGB/clamped-edge adapters. Native settings, previews, history and APIs are Swift integration. These source references are not independent Adobe output; Photoshop numerical and descriptor qualification remains open.

The native Stylize and Oil Paint engines translate `crates/algo/src/stylize.rs`, `stylize2.rs`, `oil.rs` and their `fxutil.rs`/`noise.rs` helpers from PhotoCraft (MIT OR Apache-2.0). Emboss PSD descriptors follow `crates/io/src/smart_map.rs`. Synthetic Stylize reference images are generated from that original Rust code with documented RGB input adapters; they are not Adobe output fixtures.

Native Render filters translate PhotoCraft engine `extra_cmds.rs` (Clouds) and algo `render.rs`/`noise.rs`/`fxutil.rs` (Fibers/Lens Flare), MIT OR Apache-2.0. Synthetic original-Rust RGB fixtures retain their source and generator hashes. This does not imply Adobe output equivalence or incorporate Adobe implementation code.

Flame, Tree and Picture Frame translate PhotoCraft `crates/algo/src/render2.rs` and the path/render integration in `crates/engine/src/render_cmds.rs` (MIT OR Apache-2.0). The native Swift engine retains the original SplitMix seeds, primitive geometry, color/compositing and nearest-rounded Rust Float PI constant. Seventy synthetic original-Rust RGB8 fixtures are generated with documented Rect/source-over adapters. They demonstrate source parity for those cases, not Photoshop output equivalence. Native dialogs, history, Actions15 and API integration are independently implemented Swift code.

The native Other/Video filters in `OtherVideoEngine.swift` translate PhotoCraft `crates/algo/src/other.rs`, `other2.rs`, and `video.rs` (MIT OR Apache-2.0). Their synthetic reference fixtures are generated from those original algorithms with an RGB8/clamped-halo adapter; they are not Adobe Photoshop output.

### Remaining Blur, Noise and Sharpen workflows (step218)

`ClassicDetailEngine.swift` ports Gaussian presets, radial/shape/Smart/Surface blur, disc median/Dust and fixed sharpening from PhotoCraft `crates/algo/src/blur.rs`, `blur2.rs`, `noise.rs`, `sharpen.rs` and `crates/engine/src/filters.rs` (MIT OR Apache-2.0). The original source snapshot is unchanged. RGB8 references come from unchanged selected Rust functions with documented image/geometry/type and sequential-iterator adapters. Native sliding rank histograms retain median results while avoiding repeated sorting; radial Draft/Good sampling budgets extend the original Best path. This is independent implementation of a Photoshop work-alike, not copied Adobe implementation code or a claim of Photoshop pixel equality.

## Step219 classic tone workflows

`ClassicToneEngine.swift` translates PhotoCraft `crates/algo/src/tone.rs`, Gaussian helpers from `fxutil.rs`, Lab conversion from `crates/color/src/convert.rs`, HSL helpers from `other2.rs`, and Equalize behavior from `crates/engine/src/extra_cmds.rs` (MIT OR Apache-2.0). The synthetic ClassicTone fixtures execute the original Rust functions with standalone scheduling/type adapters; they are not Photoshop output references. Native UI, integration and multi-sample controls are new Swift code.

Rich PhotoCraft fill migration in PcraftFills/PcraftPatterns follows the licensed upstream doc Fill/Pattern, format manifest/convert and compose gradient_fill/pattern models (MIT OR Apache-2.0). Tests/PhotoCraftImagingTests/Fixtures/PcraftFills contains owned procedural source projects and oracle outputs generated from unmodified upstream crates under the same licenses; no proprietary artwork, fonts or Rust runtime is bundled.

Exposure (step302): the full-control transfer and .pcraft control mapping reference the original PhotoCraft doc/compose/format sources under MIT OR Apache-2.0. Owned procedural source fixtures use unchanged original crates only in a test generator. The three Photoshop-authored Exposure PSD references come from storytold/photocraft-corpus at f5b1178cab15309e05b7b504545df3c701f6d8fd; original MIT and Apache notices accompany them in Tests/PhotoCraftImagingTests/Fixtures/Exposure. The expA binary layout follows Adobe’s public Photoshop File Formats Specification. No Photoshop executable or proprietary algorithm code is incorporated.


## Layer Comp interchange fixture

The test-only `Tests/PhotoCraftImagingTests/Fixtures/layer-comps/ag-psd-layer-comps.psd` comes from Agamnentzar/ag-psd commit a74425db6584cc07b1cc135e370916cb4eccfb32, under its MIT license (copyright2016 Agamnentzar). Its complete notice is beside the fixture. It is an independent saved-file reference, not a Photoshop2026 qualification fixture. Public ag-psd structure definitions inform the separately written native descriptor mapping; no runtime JavaScript dependency is included. Detailed provenance is recorded in `docs/PSD_LAYER_COMP_REFERENCES.json`.

## Global Light interchange fixture

The test-only `Tests/PhotoCraftImagingTests/Fixtures/GlobalLight/ag-psd-shadow.lfx2` is a byte-identical 628-byte layer-style payload extracted from `test/read-write/effects/src.psd` in Agamnentzar/ag-psd commit a74425db6584cc07b1cc135e370916cb4eccfb32. It is under the MIT license, copyright2016 Agamnentzar; the complete notice is alongside it. It independently records shared-light participation with a distinct inactive local angle. It is saved-file evidence, not a Photoshop2026 live or pixel-equivalence qualification. The extraction/reference hashes are retained in checkpoint340 evidence.

## Standard selection-transfer calibration

Photato's generated standard RGB8-to-gray selection table is numerical calibration data from owned, programmatically generated reference images processed through the ordinary Photoshop2026 UI. Every RGB8 value was measured, and embedded/untagged and repeated-color checks are retained locally. Only scalar coverage data is included, without vendor artwork, ICC binary/text tags or executable code. The independently framed gray working profile uses recorded numerical tone-response metadata from an owned standard-format output. The Swift implementation and generated calibration artifact are distributed under this project's MIT OR Apache-2.0 terms; Photoshop itself is not distributed or required at runtime. See [the provenance and qualification record](docs/SELECTION_LUMINOSITY.md).


## Optional local super-resolution

Real-ESRGAN, copyright 2021 Xintao Wang, is BSD-3-Clause; see LICENSE-RealESRGAN. The optional realesr-general-x4v3 weights are obtained as a pinned Core ML conversion from hanxiao/real-esrgan-coreml release v1.0.0, conversion source 15ab3bf80a577cecb93bb2b7ed48711ba7d894d5. Model preparation records the source archive and compiled-file hashes. No upstream Python implementation runs in the shipped app. Ordinary builds can omit generated model files; prepare them with scripts/prepare-upscale-model.py. The local provider is independently identified and does not reproduce Adobe/Topaz models or guarantee their output.

Photato includes the SkySegSmall model for local sky masking. The model is a
Core ML conversion by Twist Labs of the U²-Net-small demo weights released by
xiongzhu666. The MIT notice and pinned model provenance ship with the app.
[Published Core ML package](https://huggingface.co/twistlabs/fotometis-sky/tree/97dfe50bf3fe4dc02badea287512afaf4ce857c2) ·
[Original weights and license](https://github.com/xiongzhu666/Sky-Segmentation-and-Post-processing/tree/1f7811b32b64ddc957269defff84bc87a3f0b74f).


Landscape masking uses EoMT-S COCO panoptic weights from the Mobile Perception
Systems Lab at TU/e under the MIT license. The model uses Meta Platforms'
DINOv2 backbone under Apache 2.0. Photato converts the published weights to
Core ML and ships the license notices and model provenance.
[Published EoMT checkpoint](https://huggingface.co/tue-mps/coco_panoptic_eomt_small_640_2x/tree/10f5326794a8ce7e0e975791033ae1c13aec3767) ·
[DINOv2](https://github.com/facebookresearch/dinov2).
