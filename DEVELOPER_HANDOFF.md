# Photato developer handoff

Updated December 6, 2026

This is the starting point for a developer taking over Photato. It explains what runs today, where changes belong, how we compare the application with Photoshop 2026, and how to decide whether a result is ready to publish.

## Start here

- **Product.** Photato is a free and open-source native Swift image editor for macOS 14 and later. The same source builds for Apple Silicon and Intel. Local AI features have their own hardware, OS, model, and entitlement requirements.
- **Public baseline.** The latest public source and Universal download are build **1015**, commit `fa199c6defd6411dea59bdc2b179d58c4fe27de9`. The README’s **55%** is a desktop workflow estimate. Use the command and output ledgers when assessing an individual workflow. [Public checkpoint](https://github.com/ForensicIntelligence/Photato/commit/fa199c6defd6411dea59bdc2b179d58c4fe27de9) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1015.md) · [Public diary](https://forensicintelligence.ca/photato/diary.html)
- **Current development checkpoint.** Build 1017 is on `development` with a matching Universal preview. The complete 6,590-case Apple Silicon run of the Clone Stamp update is underway. The last completed full run covered the Exposure changes and recorded 6,551 passes, 21 failures and 16 skips, with no new failing test IDs. The 1016 handoff branch remains available as a reference. [Build 1017 qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1017.md)
- **Read next.** Use the current work order to pick a task, the status document for the latest facts, and the diary for how each checkpoint was reached. Large historical notes sometimes describe a state that has since changed. Newer qualification records and executable tests decide current behavior. [Work order](PhotoCraftSwift/docs/CURRENT_WORK_ORDER.md) · [Status](PhotoCraftSwift/docs/STATUS.md) · [Developer diary](PhotoCraftSwift/docs/DEVELOPMENT_DIARY.md)

## Provenance and the compatibility target

The project began with an extracted snapshot of the Rust PhotoCraft editor. `photocraft-main/` retains that source as licensed provenance and a migration reference. The Swift app and engine live in `PhotoCraftSwift/`. PhotoCraft-derived work remains under MIT OR Apache-2.0 with upstream attribution. Asset, fixture, and model licenses are recorded independently. [Repository history](REPOSITORY.md) · [Attribution](PhotoCraftSwift/ATTRIBUTION.md) · [MIT](PhotoCraftSwift/LICENSE-MIT) · [Apache-2.0](PhotoCraftSwift/LICENSE-APACHE)

Photoshop 2026 is the behavioral target. The clean-room process uses the desktop application’s observable behavior, independently authored inputs, saved outputs, and public specifications. Photoshop reference capture may use the app’s supported scripting interface to repeat a desktop operation. The corresponding implementation is written in Swift. The Rust engine is an additional reference for preserving imported PhotoCraft documents and for understanding licensed upstream behavior. Qualification against the Rust output and qualification against Photoshop are tracked separately. [Porting plan](PhotoCraftSwift/docs/PORTING_PLAN.md) · [Adobe feature catalogue](https://www.adobe.com/products/photoshop/features/all.html) · [Photoshop public scripting reference](https://developer.adobe.com/photoshop/uxp/ps_reference/media/batchplay/)

## Repository map and editing architecture

| Location | Responsibility |
| --- | --- |
| [PhotoCraft app target](PhotoCraftSwift/Sources/PhotoCraft/) | AppKit and SwiftUI windows, menus, editor panels, commands, gesture routing, document ownership, API and job hosting. Start at [Application.swift](PhotoCraftSwift/Sources/PhotoCraft/Application.swift), [EditorStore.swift](PhotoCraftSwift/Sources/PhotoCraft/EditorStore.swift), and [DocumentWorkspace.swift](PhotoCraftSwift/Sources/PhotoCraft/DocumentWorkspace.swift). |
| [PhotoCraftCore](PhotoCraftSwift/Sources/PhotoCraftCore/) | Document, layers, selections, masks, history, working color coordinates and the pixel engine. Read [Document.swift](PhotoCraftSwift/Sources/PhotoCraftCore/Document.swift), [Engine.swift](PhotoCraftSwift/Sources/PhotoCraftCore/Engine.swift), [Surface.swift](PhotoCraftSwift/Sources/PhotoCraftCore/Surface.swift), and [PixelCommandEngine.swift](PhotoCraftSwift/Sources/PhotoCraftCore/PixelCommandEngine.swift). |
| [PhotoCraftImaging](PhotoCraftSwift/Sources/PhotoCraftImaging/) | Compositing, regional and paged rendering, color management, file encoders and readers, PhotoCraft migration, and model-backed imaging operations. Start at [Renderer.swift](PhotoCraftSwift/Sources/PhotoCraftImaging/Renderer.swift) and [PSDCodec.swift](PhotoCraftSwift/Sources/PhotoCraftImaging/PSDCodec.swift). |
| [PhotoCraftAI](PhotoCraftSwift/Sources/PhotoCraftAI/) | Optional AI runtime and provider clients. The app coordinates feature permissions, model choices, cancellation and presentation. |
| [Tests](PhotoCraftSwift/Tests/) | Separate Core, Imaging, App, and AI XCTest modules. Look for tests named after the workflow or for independently captured fixtures under each module’s `Fixtures` directory. |
| [Xcode project](PhotoCraftSwift/Photato.xcodeproj/) and [package manifest](PhotoCraftSwift/Package.swift) | The Xcode project is the native run and archive entry point. SwiftPM builds the same source and owns the regression suite. `project.yml` is the synchronized XcodeGen specification. |
| [Developer records](PhotoCraftSwift/docs/) | Detailed log, diary, behavior ledgers, API contracts, fixtures and release receipts. From the root, [scripts/](scripts/) contains publication and output checks. Native build scripts are under [PhotoCraftSwift/scripts/](PhotoCraftSwift/scripts/). |

Native controls and both APIs feed the same document operations. The editor resolves the active document and target, validates the command against the current revision, prepares expensive work off the UI thread where supported, then commits with Undo. Rendering reads a document snapshot and can use regional updates or paged tiles. Compare the preview, committed pixels, Undo/Redo state and written file whenever a change crosses those boundaries.

Signed RGB32 pixels are stored as linear samples. Integer RGB and retained process channels have their own working grids and packing rules. Working ICC data describes how to interpret the stored coordinates. Embedded source ICC and metadata can have independent provenance. Preserve space, bit depth, alpha semantics, and editable records through every path. [RGB32 storage](PhotoCraftSwift/docs/RGB32_STORAGE_REFERENCES.json) · [Working profiles](PhotoCraftSwift/docs/WORKING_PROFILE_REFERENCES.json) · [Native archive index](PhotoCraftSwift/docs/NATIVE_INDEX_REFERENCES.json)

Large documents rely on implicit pixels, tile ranges, paged storage, bounded visible rendering, and scratch-backed history where eligible. Keep a small full-render comparison and test a large regional or streamed case when changing these paths. Photato supports logical dimensions through 300,000 pixels per side on eligible paths. PSD, PSB, masks, filters and exporters each have separate limits and storage requirements. [Large PSB workflow](PhotoCraftSwift/docs/LARGE_PSB_WORKFLOW_REFERENCES.json) · [Current work order](PhotoCraftSwift/docs/CURRENT_WORK_ORDER.md)

## What has been built

This map describes implemented workflow families. The build 1016 command ledger contains 657 command IDs. It records 471 as partial and 186 as pending against full acceptance. The menu inventory contains 810 rows, including menu structure and controls. The 55% estimate considers desktop workflows and compares their breadth, editability and output fidelity. It is separate from these counts. [Command ledger](PhotoCraftSwift/docs/COMMAND_PARITY.csv) · [Menu inventory](PhotoCraftSwift/docs/MENU_PARITY.csv)

| Area | What to look for today | Reference |
| --- | --- | --- |
| Desktop workspace | Empty workspace, document tabs and floating image windows, shared panels, per-document zoom, bounded scrolling/preview canvases, movable native dialogs, recent files, recovery, update checks and build identification. | [Latest published workspace qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1015.md) · [Beta follow-up](PhotoCraftSwift/docs/BETA_FEEDBACK_2026-12-03.md) |
| Menus, shortcuts and controls | Photoshop-style factory defaults, shortcut sets, menu visibility and color settings, tool-specific Options bars, modifier cursor feedback and contextual panel commands. | [Menu comparison](PhotoCraftSwift/docs/MENU_PARITY.csv) · [Cursor references](PhotoCraftSwift/docs/TOOL_CURSOR_REFERENCES.json) |
| Selections and masks | Marquees, lasso-family and sampling selections, mask painting, Select and Mask, supported subject/object workflows, Quick Mask, alpha and spot channels, linked and unlinked pixel/vector masks, conditional feather and density handling. | [Command matrix](PhotoCraftSwift/docs/COMMAND_PARITY.csv) · [Mask interchange example](PhotoCraftSwift/docs/SOURCE_PUBLICATION_930.md) |
| Transform, crop and vectors | Move/align/distribute, canvas and image size, Crop, Free Transform, perspective, Warp and supported Smart Object transforms. Editable paths, shapes, vector masks and artboards have separate native and interchange records. | [Transform reference](PhotoCraftSwift/docs/TRANSFORM_REFERENCE.md) · [Editable Smart Object warp](PhotoCraftSwift/docs/EDITABLE_SMART_OBJECT_WARP_667.md) · [Command matrix](PhotoCraftSwift/docs/COMMAND_PARITY.csv) |
| Painting and retouch | Brush, clone, healing, eraser, gradients and pattern tools, adjustment brushes, masking, Content-Aware operations and a growing set of specialty retouch tools. Preview behavior, pressure/cursor feedback, and committed strokes are tested independently. | [Interactive painting](PhotoCraftSwift/docs/INTERACTIVE_PAINTING_REFERENCES.json) · [Command matrix](PhotoCraftSwift/docs/COMMAND_PARITY.csv) |
| Layers and compositing | Ordinary layers and groups, clipping, linked content, Smart Objects, supported Smart Filters, fills, text, layer comps, editable styles, Blend If, Knockout, merge/stamp and Flatten. Comparisons pin mode, depth, coverage, order and backdrop. | [Knockout checkpoint](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1014.md) · [Flatten Image](PhotoCraftSwift/docs/FLATTEN_IMAGE.md) |
| Adjustments and filters | Editable and destructive tone, color and HDR Exposure paths, filters with native draft/Apply flows, filter history, filter stacks and effects such as Sky Replacement. The same edit engines serve desktop and compatible API commands. | [Exposure references](PhotoCraftSwift/docs/EXPOSURE_REFERENCES.json) · [Output evidence](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md) |
| Camera Raw and photos | Native RAW development, sidecars, settings transfer, filmstrip workflows, eligible HDR and panoramas, geometry, masking, profiles, related metadata, and supported Lens Blur/depth workflows. The file and processing limits vary by operation. | [Camera Raw](PhotoCraftSwift/docs/CAMERA_RAW_REFERENCES.json) · [Camera Raw command coverage](PhotoCraftSwift/docs/COMMAND_PARITY.csv) |
| Files and prepress | Editable `.photato` archives, older native reads, supported `.pcraft` migration, PSD and PSB, TIFF and BigTIFF, ordinary raster formats, RAW, supported PDF/linked data, component channels, color profiles, proofing and print. Open and export capabilities are tracked independently. | [Document opening](PhotoCraftSwift/docs/DOCUMENT_OPENING_REFERENCES.json) · [Large PSB](PhotoCraftSwift/docs/LARGE_PSB_WORKFLOW_REFERENCES.json) · [Command matrix](PhotoCraftSwift/docs/COMMAND_PARITY.csv) |
| Learning and help | Onboarding, searchable Help, and an optional Workflow Guide opened with the lightbulb near Export As. It ranks authored suggestions by context, offers walkthroughs, highlights supported controls, and lets Show Me replay the cue. Suggestions use the authored ranking without user tracking. | [Help content](PhotoCraftSwift/Sources/PhotoCraft/PhotatoHelpContent.swift) · [Workflow Guide](PhotoCraftSwift/Sources/PhotoCraft/WorkflowGuide.swift) · [Highlighting](PhotoCraftSwift/docs/WORKFLOW_GUIDE_HIGHLIGHTS_621.md) |
| Automation and AI | Native Actions and both local HTTP interfaces. Optional local generation and selection models, OpenRouter image operations, and supported Apple Intelligence routes with runtime gates. Results from generation can remain in editable layers or variant workflows. | [Automation API](PhotoCraftSwift/docs/AUTOMATION_API.md) · [Generate Image](PhotoCraftSwift/docs/GENERATE_IMAGE.md) · [OpenRouter](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1013.md) |

## Set up and run the project

1. Check out the source snapshot you are evaluating. Open `PhotoCraftSwift/Photato.xcodeproj`, select **Photato / My Mac**, and run the shared scheme with Command-R. The deployment target is macOS 14. Current toolchain guidance is Xcode 27 and Swift 6.4. A clean checkout can build the existing project without XcodeGen. Use XcodeGen 2.45.2 when regenerating project settings or resources from `project.yml`. [Contributor guide](PhotoCraftSwift/CONTRIBUTING.md)
2. Run tests from the Swift package. The script builds a native XCTest bundle and configures its principal class before AppKit initializes the document controller. Permit local loopback for server tests and AppKit access for window tests. [Test launcher](PhotoCraftSwift/scripts/test.sh) · [Bundle setup](PhotoCraftSwift/scripts/configure-xctest.sh)
3. For a Photoshop-dependent or externally licensed case, read its fixture instructions first. A fresh checkout may need the optional Layer Comps reference in the location described by its README. Keep its upstream terms and record the exact fixture/pin. [Layer Comps fixture](PhotoCraftSwift/Tests/PhotoCraftImagingTests/Fixtures/layer-comps/README.md)

```sh
cd PhotoCraftSwift
./scripts/test.sh
./scripts/test.sh -c release --filter 'ExposureWorkflowTests|ExposureInterchangeTests'
./scripts/build-app.sh
```

The desktop build script creates the native slices, collects licensed resources, combines the slices with `lipo`, ad-hoc signs the app and verifies the signature. The checked-in Xcode project supplies the separate App Store configuration. Native test bundle and App Store signing workflows use different artifacts. [Build script](PhotoCraftSwift/scripts/build-app.sh) · [App Store preparation](PhotoCraftSwift/docs/APP_STORE_PREPARATION.md)

For a compiled Intel XCTest bundle on Apple Silicon, configure the bundle and launch the tests under Rosetta. SwiftPM discovery on this Mac uses a native test helper, so direct Intel XCTest execution is useful after compiling the bundle. Run from `PhotoCraftSwift/` because some tests read paths relative to the package. The final optimized Apple Silicon regression used the discovered inventory and direct XCTest in batches of at most 110 IDs, with one AppKit lane and separate temporary test homes. The Contact Sheet cancellation and maximum paged-canvas cases used isolated processes. Count every listed ID as passed, failed, skipped, interrupted, or missing. Keep independent run logs when diagnosing a failure. [Exact 1016 inventory totals and failures](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1016.json)

```sh
./scripts/configure-xctest.sh /absolute/path/to/PhotatoPackageTests.xctest
arch -x86_64 xcrun xctest -XCTest 'PhotoCraftImagingTests.ExposureInterchangeTests' \
  /absolute/path/to/PhotatoPackageTests.xctest
```

## How the APIs work

The desktop automation panel enables the optional local server and displays its loopback URL and session token. Use bearer authentication. A document must be shared or imported through the applicable route. The server separately controls document transfer, settings writes, and resource jobs. Read advertised supported commands at `GET /v1/capabilities`. Send document edits through the revision-aware command route described in the API guide. Use actual commands advertised by the running build.

```sh
curl --fail-with-body \
  -H "Authorization: Bearer ${PHOTATO_TOKEN}" \
  "${PHOTATO_BASE_URL}/v1/capabilities"
```

- **Photato API.** Use its command schemas, document IDs, revisions, capability flags, async work where defined, and explicit Undo semantics. Start at [AutomationService.swift](PhotoCraftSwift/Sources/PhotoCraft/AutomationService.swift) and [AutomationCommands.swift](PhotoCraftSwift/Sources/PhotoCraft/AutomationCommands.swift).
- **Adobe-compatible API.** Configure its clients with the local base URL and local token. Supported v2 operations share the same Swift image engine and use the documented requests, jobs, responses and errors for each covered endpoint. Use the compatibility matrix to determine which service operations, descriptors and resources are covered. Adobe’s cloud authentication and proprietary services are separate. [Local contracts](PhotoCraftSwift/docs/AUTOMATION_API.md) · [Compatibility matrix](PhotoCraftSwift/docs/ADOBE_API_COMPATIBILITY.json) · [Adobe v2 GA](https://developer.adobe.com/firefly-services/docs/photoshop/getting-started/v2-ga/)

When adding a desktop operation, define its API capabilities, schema, validation, and tests in the same increment. For Adobe-defined operations, test the published equivalent against the same native editing implementation. Tests use local simulated transports or loopback jobs with synthetic inputs. Protect tokens, source paths, and credentials in logs and fixtures.

## Optional AI and distribution

The editing and file engine runs on both CPU architectures. Individual generation, detection, model download, on-device Apple Intelligence and Private Cloud Compute paths are gated by capability. The Apple Intelligence workflow opens Apple’s interactive Image Playground. The implemented on-device path targets eligible Apple Silicon Macs on macOS 26, and the Private Cloud Compute path is gated on macOS 27 and Apple’s availability checks. Local generation and OpenRouter are separate provider choices. Some Apple capabilities require production signing and entitlements. The user opts into providers and downloads. The OpenRouter key is stored in Keychain. Keep model licensing, provider-specific request behavior, memory constraints, cancellation, and the document’s editability in the proof for each feature. [Generation lifecycle](PhotoCraftSwift/docs/AI_GENERATION_LIFECYCLE.md) · [Local Generative Fill](PhotoCraftSwift/docs/LOCAL_GENERATIVE_FILL.md) · [OpenRouter client](PhotoCraftSwift/Sources/PhotoCraftAI/OpenRouterClient.swift)

Photato is free open-source software. The App Store bundle ID is `ca.forensicintelligence.photato`. The public Universal alpha and the App Store archive have separate signing and distribution steps. App Store releases require manual approval, alongside the user’s requested free pricing and accurate alpha wording. The product page and public diary use the already published build. [App Store preparation](PhotoCraftSwift/docs/APP_STORE_PREPARATION.md) · [Project page](https://forensicintelligence.ca/photato/) · [Public diary](https://forensicintelligence.ca/photato/diary.html)

## How to compare an operation with Photoshop 2026

1. **Define the behavior.** Find the exact command, panel, tool option or API contract. Record application version, OS, architecture, shortcuts and relevant preferences. Our installed desktop references for the recent Exposure checks used Photoshop **27.2.0**. Key CPU and version differences remain explicit in the ledger. [Adobe feature catalogue](https://www.adobe.com/products/photoshop/features/all.html) · [Menu references](PhotoCraftSwift/docs/MENU_PARITY_REFERENCES.json)
2. **Create an owned fixture.** Use small repeating samples, gradients, geometry, transparency and layer relationships that distinguish plausible algorithms. Include boundaries, inactive/empty targets, rounding positions, one large sparse or paged case when applicable, and a holdout with different settings. Capture the exact source and output hashes. Use another user’s file only when it is authorized and safe to redistribute.
3. **Capture the reference independently.** Execute the operation in Photoshop through the documented UI or an authorized supported scripting interface. Save original and result as appropriate. Record state and editable structure separately from the final display. Save the full and affected regions, independent sample decode, expected errors, PSD layer descriptors, masks, channel words, color profiles or metadata relevant to the operation. Keep captures made for measurement separate from an app-created round trip.
4. **Reproduce the defect before editing.** Capture the current Photato output or the failing assertion. Verify matched inputs, profile, depth, settings, origin, opacity and operation order. Preserve negative results and distinguish source-reader differences from renderer, packing, or UI differences.
5. **Implement in the shared engine.** Keep changes transactional. Use native preview and committed paths, preserve Undo/Redo and layer structure, and use cancellation and revision checks for background work. Apply the same behavior through the enabled APIs, including compatible Adobe jobs when covered.
6. **Verify numerical and workflow results.** Inspect each architecture, the active preview and final committed edit, region and full render, file read/write, relevant APIs, and native controls where needed. Compare all channels including alpha. Affected pixels include locations changed by either editor. A pixel counts only when every channel matches exactly. The acceptance threshold is more than 99% exact pixels both overall and in the affected region. The project’s final goal is byte-identical behavior, so keep remaining differences visible. Compare whole-file bytes, metadata, editability and encoders separately from pixel fidelity.
7. **Preserve the evidence.** Use a new ignored `PhotoCraftSwift/artifacts/runs/` directory for each attempt and keep hashes, numerical comparisons, build flags, test inventory and command output. Store redistributable fixtures with provenance in the correct test module. Add the result to DEVLOG, the diary, the command matrix and the relevant reference manifest. [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md) · [Comparison tool](scripts/compare-output-samples.py) · [Cases ledger](PhotoCraftSwift/docs/OUTPUT_PARITY_CASES.json)

A menu inventory confirms the presence and binding of a command. Numerical comparison confirms the samples it measures. A native round trip confirms preservation of represented fields. Physical interaction, complete file identity, translated Intel execution, and testing on actual Intel hardware are separate evidence. Keep those distinctions in release notes.

## Where to resume work

1. **Use the release regression as the first map.** Resolve new regressions before classifying prior failures. Check failure names, reference versions, test commands and relevance to supported workflows. The checkpoint receipt lists the exact failing IDs and compares them with the prior run. [Regression receipt](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1016.json) The first focus families to revisit after this handoff are broad compositing/interchange, native workflow regressions and large/paged storage. [Work order](PhotoCraftSwift/docs/CURRENT_WORK_ORDER.md) · [Status](PhotoCraftSwift/docs/STATUS.md)
2. **Continue by the maintainer’s priority.** Major quick wins, major still-needed work, minor quick wins, minor still-needed work, major cleanup, minor cleanup, and final checks. Use the current work order for specific commands across selection, layers, masks, layout, typography, color, filters, RAW, formats, AI and APIs.
3. **Continue Exposure from the new evidence.** Normal RGB8/RGB16 masked and transparent cases now blend with combined mask/opacity on the working grid and preserve backdrop alpha. The destructive amount uses the exact selection byte ratio. Tested RGB8 output is exact. The residual RGB16 differences are one working-grid step in the measured files. The native composited RGB16 preview also has a separate one-code alpha difference in the synthetic lower-opacity setup. The tested layered Photoshop files preserve exact stored alpha. The RGB32 strict Rosetta comparison differs in 94 words against a Photoshop capture made on Apple Silicon. Obtain an Intel Photoshop reference before interpreting those differences as incorrect native Intel behavior. The measured normal cases do not establish higher-depth blend, clipped/group contexts, or all color-profile combinations. [Current Exposure evidence](PhotoCraftSwift/docs/EXPOSURE_REFERENCES.json)
4. **Keep the outstanding release qualifications visible.** Validate physical wheel/trackpad and drag feedback, multiple displays, sustained editing responsiveness, memory on the tester’s 16 GiB Apple Silicon configuration, native Intel and minimum macOS runtime, complete formats and presets, and manual App Store validation. [Beta follow-up](PhotoCraftSwift/docs/BETA_FEEDBACK_2026-12-03.md) · [App Store preparation](PhotoCraftSwift/docs/APP_STORE_PREPARATION.md)

## Commit and publication checklist

- Review the diff and fixture provenance. Include the Xcode project and specification, source, tests, and reproducible documentation for the work. Keep credentials, customer files, optional corpus downloads, private certificates, and local artifacts out of Git.
- Run focused regressions and the complete current regression before public publication. Keep strict failures and skips visible. A focused pass and a valid signed package are distinct from the full regression gate.
- Record the cumulative development time, the parity estimate and its basis, the build number, and the exact Universal archive hash. Verify the extracted bundle, signature, both architectures and minimum macOS. Keep the newest and second-newest local builds/source bundles separately for each platform or build series. Retention is a local operation.
- Update the detailed log and human-readable diary, regenerate the GitHub pages, and refresh the historical evidence index. Some older referenced evidence files had already disappeared. Keep the missing-reference findings explicit and check that current evidence has been recorded.
- Publish the matching source, diary and Universal download together after qualification. Use manual approval for App Store release. Keep the website pointing to the exact published build.

```sh
# From the repository root
python3 scripts/check-diary.py --write
python3 scripts/check-diary.py
python3 scripts/check-universal-download.py
python3 PhotoCraftSwift/scripts/audit-development-history.py
python3 PhotoCraftSwift/scripts/audit-development-history.py --check
git diff --check
```

## Evidence index

- [Developer diary](DEVELOPER_DIARY.md), [full diary archive](diary/README.md), [detailed development log](PhotoCraftSwift/docs/DEVLOG.md) and [evidence inventory](PhotoCraftSwift/docs/DEVELOPMENT_HISTORY.json).
- [Command parity](PhotoCraftSwift/docs/COMMAND_PARITY.csv), [menu parity](PhotoCraftSwift/docs/MENU_PARITY.csv) and [output qualification](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
- [Native contributor guide](PhotoCraftSwift/CONTRIBUTING.md), [release process](PhotoCraftSwift/docs/OPEN_SOURCE_RELEASE.md) and [public repository record](REPOSITORY.md).
