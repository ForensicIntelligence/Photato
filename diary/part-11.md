[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Previous page](part-12.md) · [Next page](part-10.md)

## December 4, 2026 · Faster Flatten Image

Flatten Image now reuses the current preview when it matches a small RGB8 document. In the two-layer shadow tests, the native command took 12 ms at 640 × 480 and 47 ms at 1100 × 825, down from 229 ms and 1.01 s in build 1015. Output pixels matched and Undo restored the layers. The RGB16 fix also preserves baked pixels in saved Photato, PSD and PSB files while restoring the original Camera Raw preview behavior. [Issue 8 and measurements](../PhotoCraftSwift/docs/BETA_FEEDBACK_2026-12-03.md#8-flatten-small-shadowed-images-faster)

## December 4, 2026 · Knockout and Blend If

Normal RGB8, RGB16 and RGB32 layers in the local candidate can use Shallow or Deep Knockout with This Layer and Underlying Layer ranges. All 72 Photoshop reference composites matched byte for byte, including the cases with translucent layers. Build 1015 remains the public release. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--knockout-and-blend-if)

## December 4, 2026 · Layer visibility redraw

Photato refreshes the whole canvas when toggling a layer changes the compositing rules, even if the layer is outside the canvas. Partial visibility changes still redraw only the affected region when the existing pixels can be reused. The desktop and API use the same behavior. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#december-4-2026--layer-visibility-redraw)

## December 3, 2026 beta follow-up

The local preview shows the build number in About, checks for updates, supports F for screen modes, and lets users set inches as their default. The first beta run exposed an RGB16 redraw mismatch after Flatten. The local renderer now preserves the flattened Background samples after reopening. The public diary and product page describe build 1015, and the Photato links in the diary return to the product page. [December 3 beta report](../PhotoCraftSwift/docs/BETA_FEEDBACK_2026-12-03.md)

## 2026-12-09 — Step 1033 — Implement File Automate, Save for Web, Generate Image Assets, Import Notes/Device, and Scripts Browse — 0 pending commands

Completed the final 8 pending Photoshop 2026 commands, clearing all 163 remaining pending items in `COMMAND_PARITY.csv` (**657 partial, 0 pending out of 657 commands**) and reaching **349** Photato `/v1` Automation API commands. Added `File > Automate > Create Droplet…`, `Conditional Mode Change…`, `Lens Correction…`, `File > Export > Save for Web…` (`Alt+Shift+Cmd+S`), `ImageAssetsGenerator` (`generate.imageAssets`), `File > Import > Notes…` (`notes.import`), `Images from Device…`, and `File > Scripts > Browse…`.

The complete optimized Apple Silicon regression accounted for all **6,615** cases: **6,599 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. The Universal build 1033 archive (`arm64` + `x86_64`, macOS 14.0 minimum, 98.44 MiB) passed strict ad-hoc signature verification and offscreen workspace launches on Apple Silicon and under Rosetta. Build 1033 is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 75%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1033) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1032 — Implement Edit Search palette, Check Spelling, Toolbar customization, and Preset Manager

Added 6 pending Edit and Preset commands: `Edit > Search` (`Cmd+F`) live command/layer search palette, `Edit > Check Spelling…` (`NSSpellChecker` with atomic Undo replacement), `Edit > Toolbar…` customization, and `Edit > Presets > Preset Manager…`, `Migrate Presets`, and JSON `Export/Import Presets`. Verified in `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1032) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1031 — Implement unified 16-tab Photato Settings window and persistent preference store

Added all 16 pending preference commands across `Photato > Settings…` (`Interface`, `Workspace`, `Tools`, `History`, `Export`, `Performance`, `Scratch Disks`, `Cursors`, `Transparency & Gamut`, `Units & Rulers`, `Guides, Grid & Slices`, `Plugins`, `Type`, `Enhanced Controls`, `AI Integrations`, and `Raw Defaults`) backed by persistent `PhotatoSettingsStore`, multi-tab `PhotatoSettingsView`, and `settings.configure` API. Verified in `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1031) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1030 — Implement Image Analysis measurement scale, quantitative logging, Ruler/Count tools, and Scale Markers

Added all 6 pending `Image > Analysis` commands: `Set Measurement Scale` (Default/Custom), `Select Data Points`, `Record Measurements` (`Shift+Cmd+M` computing area, perimeter, gray stats, count, and integrated density into Measurement Log with CSV export), `Ruler Tool`, `Count Tool`, and `Place Scale Marker…`, plus `analysis.measure` and `analysis.scaleMarker` APIs. Verified in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1030) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1029 — Implement all 11 Video Layer frame, footage, restore, reload, and rasterize commands

Added all 11 pending Video Layer commands across sparse and sampled `VideoFrames`: `Insert Blank Frame`, `Duplicate Frame`, `Delete Frame`, `Replace Footage…`, `Interpret Footage…` (1–240 fps), `Show Altered Video`, `Restore Frame`, `Restore All Frames`, `Reload Frame`, and Video Layer `Rasterize` (`Layer > Video Layers > Rasterize` and `Layer > Rasterize > Video`), plus `video.frameOp` API. Verified with Undo/Redo in `Wave45CoreTests` and `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1029) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1028 — Implement Type Work Path, Convert to Shape, Missing Font resolution, Lorem Ipsum, and Default Type Styles

Added 8 pending Typography commands: `Type > Create Work Path` and `Type > Convert to Shape` (CoreText `CTFontCreatePathForGlyph` outline extraction), `Update All Text Layers`, `Manage/Replace All Missing Fonts`, `Paste Lorem Ipsum`, and `Load/Save Default Type Styles`, plus 5 Photato `/v1` APIs. Verified with Undo/Redo in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1028) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1027 — Implement Type Anti-Alias modes, Font Preview Size, and Language Options

Added 15 pending Typography commands: all 7 `Type > Anti-Alias` modes wired onto `TextTypography.antialiasMode` (`type.antiAlias`), `Type > Font Preview Size` (`None` through `Huge`), and `Type > Language Options` (`Default Features`, `East Asian Features`, `Middle Eastern Features`, `Middle Eastern & South Asian Composer`). Verified in `Wave45ImagingTests` and `Wave45WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1027) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1026 — Implement built-in Workspace presets, 9 floating utility panels, and Options/Tools toggles

Added 18 pending Workspace and Window Panel commands: built-in workspaces (`Photography`, `Painting`, `Graphic and Web`, `Motion`, `Pixel Art`), 9 floating utility panels (`Histogram`, `Info` (`F8`), `Navigator`, `Notes`, `Measurement Log`, `Character Styles`, `Paragraph Styles`, `Tool Presets`, `Modifier Keys`), and `Window > Options` / `Window > Tools` toggles plus `workspace.preset` and `window.panel` APIs. Verified in `Wave23WorkflowTests` and `SavedWorkspaceTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1026) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1025 — Implement Window Arrange multi-document layouts, New Window, and Match View

Added all 16 pending `Window > Arrange` commands: deterministic tiling and cascade layouts (`Tile All Vertically/Horizontally`, `2-up`, `3-up`, `4-up`, `6-up`, `Cascade`, `Tile`), `New Window`, and `Match Zoom`, `Match Location`, `Match Rotation`, and `Match All` across open documents, plus `window.arrange` and `window.matchView` APIs. Verified in `Wave23WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1025) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1024 — Implement Pixel Aspect Ratio, 32-bit Preview, Pattern/Pixel Art Preview, and Color Blindness Proofing

Added 15 pending View and Proofing commands: all 9 `Pixel Aspect Ratio` presets + Custom/Delete/Reset + `Pixel Aspect Ratio Correction`, `32-bit Preview Options…`, `Pattern Preview`, `Pixel Art Preview`, and linear-sRGB Viénot-Brettel `Protanopia` & `Deuteranopia` color-blindness soft proofing across contiguous and paged documents, plus 3 view APIs. Verified in `Wave23ImagingTests` and `Wave23WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1024) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1023 — Implement View Extras, Show overlays, Snap To targets, and document Slices

Added 23 pending View overlay, snapping, and slicing commands: `View > Extras` (`Cmd+H`), all `View > Show` overlays & `Show Extras Options…`, all `View > Snap To` targets, `Layer > New Layer Based Slice`, `View > Lock Slices`, and `View > Clear Slices`, plus `view.overlays`, `view.snapTo`, and `slices.manage` APIs. Verified in `Wave23WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1023) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1022 — Implement Transform Again, Warp Splits, Combine Shapes, and Convert Selection to Shape

Added 11 pending Transform and Shape commands: `Edit > Transform > Again` (`Shift+Cmd+T`), Warp split commands (`Split Warp Horizontally / Vertically / Crosswise`, `Remove Warp Split`), all 5 `Layer > Combine Shapes` boolean/merge operations, and `Select > Convert to Shape`, plus `shapes.combine` and `selection.convertToShape` APIs. Verified with Undo/Redo in `Wave1CoreTests` and `Wave1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1022) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-09 — Step 1021 — Implement Layer Matting, Image Trap, Edit Fade, Brightness/Contrast, and Layer Effect flattening

Added 10 pending Layer, Image, Edit, and Script commands: `Layer > Matting` (`Remove Black Matte`, `Remove White Matte`, `Defringe…`, `Color Decontaminate…`), `Image > Trap…`, `Edit > Fade…` (`Shift+Cmd+F`), destructive & non-destructive `Brightness/Contrast…`, `File > Scripts > Flatten All Layer Effects`, and `Layer > Layer Style > Create Layer`, plus 6 Photato `/v1` APIs. Verified with Undo/Redo in `Wave1CoreTests`, `Wave1ImagingTests`, and `Wave1WorkflowTests`. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1021) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1033.md)

## 2026-12-08 — Step 1020 — Implement 17 Layer, Style, Edit, Selection, and View commands

Added 17 pending Photoshop 2026 commands across the shared Swift engine, native menus, and Photato `/v1` Automation API: Delete Hidden Layers, Rasterize All Layers, Flatten All Masks, Hide/Show All Effects, Scale Effects, Toggle Last State (`Alt+Cmd+Z` / `F1`), Edit > Purge (`Undo`, `Clipboard`, `Histories`, `Video Cache`, `All`), Select > Grow and Select > Similar (across RGB8/RGB16/RGB32), and View commands (`200%`, `Fit Layer(s) on Screen`, `Print Size`, and non-destructive `Flip Horizontal` with mirrored pointer mapping). Reconciled 6 already-bound menu commands in the command ledger, moving 23 commands out of pending (494 partial, 163 pending of 657).

The complete optimized Apple Silicon regression accounted for all 6,601 cases: **6,585 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. The Universal build 1020 archive (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict signature verification and offscreen workspace launches on Apple Silicon and under Rosetta. Build 1020 is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 57%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1020) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1020.md)

## 2026-12-07 — Step 1019 — Repair Shape Blur, Lighting Effects, and PhotoCraft imports

Shape Blur now matches the saved Photoshop triangle samples in RGB8 and RGB32. Lighting Effects preserves the two-pixel edge around a translated PhotoCraft Smart Object. Imported Angle gradients, adjustments, uncached Smart Objects, uncached PhotoCraft text (all 324,000 sample words across RGB8, RGB16, and RGB32), and all 357 uncached PhotoCraft Smart Filter programs (274,176 words) match their frozen source expectations bit for bit without modifying any fixture bytes or changing native Photoshop 2026 rendering. Historical Source13 paged composition parity also matches all 24 frozen stacks alongside current dense-versus-paged equality, and Clone Stamp and Focus match the historical Apple Silicon stroke references for encoded RGB32 surfaces.

The final complete optimized Apple Silicon regression accounted for all 6,590 cases: **6,574 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions — resolving all 14 failures from build 1018 as well as the Workflow Guide menu-coordinate test. The Universal build 1019 archive (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict signature verification and offscreen workspace launches on Apple Silicon and under Rosetta. Build 1019 is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity remains 55%. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1019) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1019.md)

## 2026-12-07 — Step 1018 — Preserve imported gradients and RGB16 Smart Object pixels

Imported PhotoCraft gradients now preserve their original final-stop rounding. RGB16 Smart Objects also retain visible source samples when the stored raster extends past the canvas. The Crop and Image Stack regressions now compare the stored PSB representation and the independently calculated RGB16 values.

The full optimized Apple Silicon run accounted for all 6,590 cases. 6,560 passed, 14 failed and 16 skipped. There were no interruptions. 7 previously failing cases passed. No new cases failed. The Universal preview passed signature, macOS 14 deployment target and offscreen launch checks on Apple Silicon and Intel under Rosetta. The desktop parity estimate remains 55%. Recorded development time is 28d 11h 23m 55s. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1018) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1018.md)

## 2026-12-07 — Step 1017 — Faster Exposure previews and measured HDR Clone Stamp

Exposure now reuses its measured transfer in large RGB previews. Native linear RGB32 Clone Stamp uses the arithmetic measured in Photoshop, with exact results at 100 tested pixels. The branch carries a matching Universal preview and its regression receipt.

The complete 6,590-case Apple Silicon run passed 6,553 tests, failed 21 and skipped 16. Both new Clone Stamp tests passed. Every case was accounted for and the failure list was identical to the preceding Exposure run. The desktop parity estimate remains 55%. Recorded development time is 28d 10h 19m 17s. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1017) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1017.md)

## 2026-12-06 — Step 1016 — Preserve Exposure coverage and prepare developer handoff

The local Universal checkpoint includes the beta follow-up for floating windows, zoom and resize, default measurements and update checks. Flatten can reuse completed composite work and draws the baked Background directly in the qualified RGB32 path. Exposure now preserves tested transparency and uses measured channel and selection rounding. The handoff records how to run, test, compare and continue the app.

The optimized Apple Silicon regression accounted for 6,587 cases. 6,497 passed, 75 failed, 15 skipped, and 0 were interrupted. The published source and download remain at 1015. Recorded development time is 28d 8h 52m 59s. The estimated desktop workflow parity remains 55%.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1016) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1016.md) · [Developer handoff](../DEVELOPER_HANDOFF.md)

## 2026-12-02 — Step 1015 — Improve floating windows, movable previews, and canvas feedback

Photato opens to an empty workspace and opens images in separate windows by default. The option to open documents as tabs is in Settings. Floating images now own their dialogs. Layer Style, filters, Curves, Levels and other live adjustments use movable preview panels. Applied effects appear below their layers and can be opened for editing.

Liquify, Select and Mask, and Content-Aware Fill keep their previews inside their panes. Layer moves and Sky Replacement keep showing completed previews during a drag. Local image generation queues one model session at a time on Macs with 16 GiB or less.

The UI and API regression run passed 176 tests. Recorded development time is 26d 2h 38m 49s. The estimated Photoshop 2026 desktop workflow parity remains 55%.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1015) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1015.md)

## 2026-12-01 — Step 1014 — Extend editable Knockout across RGB blend modes

Shallow and Deep Knockout support more blend modes in RGB8, RGB16 and RGB32. The shared renderer handles differences in how Photoshop mixes Fill Opacity, fractional transparency and RGB color choices. Darker Color and Lighter Color choose an entire RGB color. PSD and PSB keep the settings editable.

Blending Options, the Photato API and the Adobe-compatible layer manifest share the same Knockout data. The supported list varies by bit depth. Combined Knockout with Blend If or active layer effects remains under study.

Each test run matched all 392 Photoshop reference composites exactly. The release tests passed on Apple Silicon and Intel under Rosetta. In the live Photato check, Undo restored the original Shallow style after changing it to Deep.

Recorded development time is 26d 2h 34m 53s. The overall Photoshop 2026 desktop workflow estimate stays at 55%.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1014) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1014.md)

## 2026-12-01 — Step 1013 — Add OpenRouter image generation and editing

Photato can use your OpenRouter key and chosen image model for Generate Image and Prompt to Edit. OpenRouter Settings includes a searchable model list and indicates which models accept an image. The key is stored in Keychain.

The AI Workspace has an OpenRouter tab. An optional setting makes OpenRouter the provider for the two Edit menu commands. Generated and edited images arrive as new layers, with one Undo step. The authenticated Photato API can use the same commands after you enable access in OpenRouter Settings.

Recorded development time is 26d 2h 17m 36s. The overall Photoshop 2026 desktop workflow estimate stays at 55%.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1013) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1013.md)

## 2026-12-01 — Step 1012 — Fix document windows, Levels and generated PSD copies

Use the Move tool to copy artwork between documents by dragging it onto another canvas or tab. Floating documents can come forward independently. Closing the last document leaves a workspace with New Document and Open.

Command‑L opens Levels on the active document. The histogram has black, midtone and white input handles, plus black and white output handles. Model Setup is visible at the top of local generation sheets. On Macs with 16 GB of memory or less, supported local diffusion pipelines use their reduced-memory mode and start with one variation.

Save a Copy makes a Photoshop-format copy with editable layers and embedded variations. About Photato thanks contributors, starting with `plugsnpixels`.

Recorded development time is 26d 2h 17m 36s. The overall Photoshop 2026 desktop workflow estimate stays at 55%.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1012) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1012.md)

## 2026-12-01 — Step 1011 — Add editable Knockout to Normal RGB layers

Photato can edit Shallow and Deep Knockout in Blending Options and through the authenticated API. PSD and PSB preserve the setting.

Both optimized architectures passed 1,100 selected checks. The Knockout matrices matched every stored composite sample in 51 owned Photoshop files, covering 208,896 pixels per architecture. Twelve holdouts passed editable PSD and PSB round trips.

The qualified Knockout paths cover Normal RGB layers, Fill Opacity, group boundaries and grouped clipping. Other blend modes, combined effects and maximum-size whole-canvas editing remain open.

Recorded development time was 26d 1h 24m 06s. The overall Photoshop 2026 desktop workflow estimate remains 55%.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1011) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1011.md) · [Reference notes](../PhotoCraftSwift/docs/KNOCKOUT_1011.md)

## 2026-12-01 — Step 1010 — Match RGB32 Blend If composites on Normal layers

Photato matches the tested Photoshop RGB32 Normal layer composites when either Blend If range is active, including mixed opacity and fill.

The renderer keeps the source and backdrop interpolation in linear color, preserves transparent areas outside the raster, and uses the full lower layer when the viewport covers only part of a document.

Both optimized architectures passed 1,097 selected checks. The native RGB32 matrices matched 110,592 visible pixel and alpha samples in 27 Photoshop files. Nine files matched the decoded PSD composite and preserved their ranges and rendered samples through editable PSB.

The tested cases cover Normal pixel layers. RGB32 adjustments, other blend modes, clipping and effect combinations need additional comparisons.

Recorded development time was 25d 23h 57m 55s. The overall Photoshop 2026 desktop workflow estimate remains 55%.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1010) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1010.md) · [Reference notes](../PhotoCraftSwift/docs/BLEND_IF_1010.md)

## 2026-12-01 — Step 1009 — Add editable Blend If ranges to layers

Photato can edit Blend If for pixel and adjustment layers through Blending Options and the authenticated API. Gray and RGB ranges remain editable in PSD and PSB files.

A separate range for This Layer and Underlying Layer controls how the current layer blends into the artwork below. The Layers filter finds active ranges. The adjustment renderer preserves existing transparency, and 16-bit Posterize uses the corrected boundary calculation.

Both optimized architectures passed 1,096 selected checks. The tested Photoshop references matched all 249,856 RGB8 and RGB16 raster pixels and 65,536 adjustment pixels in every saved channel. Four clear-backdrop RGB32 files also matched 16,384 alpha words.

Full 32-bit Blend If compositing, knockout, layer effect interactions and other advanced blending cases still need qualification. These comparisons cover the documented fixtures.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1009) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1009.md) · [Reference notes](../PhotoCraftSwift/docs/BLEND_IF_1009.md)

## 2026-12-01 — Step 1008 — Filter grouped layers and advanced blending settings

Photato’s Layers panel and authenticated API can filter folders and their descendants or find layers that use advanced blending settings.

Closing sibling folders hides their contents and moves a hidden selection to its visible parent. Advanced Blending matches independent clipping, RGB channel restrictions and retained enabled effect flags. Editable PSD and PSB saves use the current channel restrictions once and remove the block when the restrictions are cleared.

Both optimized architectures passed all 1,067 selected checks. The independently authored Photoshop PSD kept the expected filter matches through native, PSD and PSB saves. The native Group picker, sibling disclosure and child-to-parent selection were exercised on the signed Apple Silicon app.

Blend If, knockout and some transparency options remain open. The qualified release preserves the documented limits of earlier RGB32 comparisons.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1008) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1008.md) · [Reference notes](../PhotoCraftSwift/docs/LAYER_GROUP_FILTER_1008.md)

## 2026-12-01 — Step 1007 — Preserve authored RGB32 previews and independent clipping

Photato preserves verified RGB32 preview arithmetic in eligible flat and grouped Photoshop documents. Normal clipping with Blend Clipped Layers as Group disabled now matches the measured Photoshop output at an empty stack start, inside an isolated Normal group, or over an opaque backdrop.

Each optimized Mac architecture matched all 70,200 source pixels from two flat references and 36,864 from nine clipping references. The 22 PSD and PSB exports matched 214,128 stored pixels per architecture. Both action APIs and native saves use the same Swift engine.

Independent root and Pass Through clipping over partially transparent backdrops still differs. These comparisons check the stored preview planes in the named fixtures. Full Photoshop workflow and whole-file parity remain open.

Both Mac architectures passed 1,023 selected checks. The signed Universal macOS 14+ preview passed both offscreen checks.

**Development progress.** 25d 21h 1m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1007) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_1007.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 1006 — Verify authored preview planes through both APIs

Existing nine-reference API regressions now compare the original plane count and original words. Two discovery fields describe verified preview arithmetic and transparent-white raster padding. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1006).

## 2026-12-01 — Step 1005 — Verify flat-stack source arithmetic and transparent padding

Two independent Photoshop flat-stack saves matched on both Debug architectures. A broader Intel test detected a stale host-specific expectation for an authored layer stack. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1005).

## 2026-12-01 — Step 1004 — Preserve three-plane previews and saved selections

Seven opaque Photoshop group references retained their three process planes and distinct saved selections through PSD and PSB. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1004).

## 2026-12-01 — Step 1003 — Write grouped PSD previews from background jobs

Layer sections and composite rendering run in separate writer frames. Native saves and both HTTP job routes share the repaired writer. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1003).

## 2026-12-01 — Step 1002 — Compare grouped previews beyond container parsing

The PSD decoder hands a bounded source view to the verifier after completing the large container frame. This repaired the authenticated import path. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1002).

## 2026-12-01 — Step 1001 — Verify the saved arithmetic of RGB32 groups

Four independent grouped references established the arithmetic when opening eligible files directly. The first authenticated upload exposed excessive stack usage. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1001).

## 2026-12-01 — Step 1000 — Carry verified RGB32 rounding into edits

Cropped previews, sparse rendering and pass-through groups retain the source arithmetic during editing. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-1000).

## 2026-12-01 — Step 999 — Retain Photoshop rounding for verified masks

Fused arithmetic reproduced the captured overlapping outputs when running on Intel. The reader retains the arithmetic only when the saved words agree. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-999).

## 2026-12-01 — Step 998 — Recover overlapping editable RGB32 vector masks

The saved composite is checked against candidate overlapping vector coverage. An early translated-Intel export still differed until the measured source rounding was carried into the renderer. [Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-998).

## 2026-12-01 — Step 997 — Keep RGB32 vector masks on separate layers

Photato keeps the saved coverage of curved RGB32 vector masks on multiple eligible Normal raster layers when their footprints are separate. The paths remain editable, including when the layers run off the canvas.

Each optimized architecture matched all 140,400 pixels across four Photoshop references after opening and after rasterizing the masks. All 34,720 observed mask samples matched. Independent readers verified another 561,600 merged pixels across 16 PSD and PSB exports.

The overlapping-layer control matched 34,463 of 35,100 pixels. Coverage that the preview leaves unobservable still uses the editable path.

Both Mac architectures passed 1,005 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `e1f814d030116b00803876bae2f2101b86d8272a0c035a87e82d88c361cc56e4`.

**Development progress.** 25d 19h 16m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-997) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_997.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 996 — Preserve observable coverage on clipped RGB32 masks

Clipped and partly transparent RGB32 pixel layers can keep the vector-mask samples visible in the saved Photoshop composite. The editable path supplies coverage at missing positions. The native format marks that distinction.

Both optimized architectures matched all 215,424 reference pixels across twelve Photoshop documents on opening and after rasterizing. Independent reads confirmed all 861,696 pixels in 48 editable or rasterized PSD and PSB exports.

The two partial-coverage references leave 840 samples beyond the canvas and 27 hidden by transparent source pixels. Those positions use the editable path. The existing APIs negotiate native archive version 126 for this coverage.

Both Mac architectures passed 1,004 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `75ae3968e17c9619771a5706755fa3aa6725d58eec063ea1ecab8764ce272873`.

**Development progress.** 25d 18h 53m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-996) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_996.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 995 — Recover curved masks on placed RGB32 layers

Photato can recover the saved coverage of an editable curved vector mask on a placed RGB32 pixel layer. The layer offset, opacity and original pixel alpha stay independent.

Each optimized architecture matched 179,308 of 179,520 reference pixels across ten Photoshop documents and all 47,880 recovered mask samples. Nine documents matched every pixel through opening and rasterization. Independent reads matched 646,272 pixels across 36 editable or rasterized PSD and PSB exports.

A clipped-path control still differs at 212 pixels. The saved preview also leaves 40 coverage samples unobservable in the transparent-edge holdout. Both cases retain their editable paths.

Both Mac architectures passed 1,002 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `c2342fec61f8ba3d1eb1b4996ff56a6bbb98d377050ea5ec522237fc092797ef`.

**Development progress.** 25d 18h 37m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-995) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_995.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 994 — Keep saved curved RGB32 masks editable

Photato now retains the curved RGB32 vector-mask samples that an eligible Photoshop PSD or PSB saved in its real merged preview. The vector path remains editable.

Both optimized architectures matched all 270,000 RGBA pixels from 27 Photoshop documents on opening and after rasterization. Independent readers confirmed all 108 editable and rasterized PSD and PSB exports. A separate Photoshop-authored PSB matched 10,000 of 10,000 pixels.

The source case requires one opaque Normal raster and a real merged alpha plane. The geometry check rejects contradictory saved alpha. Exact coverage for newly authored or changed curves remains open.

Both Mac architectures passed 1,001 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `6a74412015cc9b9367624b8cadadaffd3463bf1c748cb55cee8987bc9763fc7b`.

**Development progress.** 25d 18h 11m 36s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-994) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_994.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 993 — Keep RGB32 vector density when rasterizing

Rasterize Vector Mask now keeps reduced density and feather coverage across placed RGB32 raster layers, including pixels outside the canvas.

Both optimized architectures matched 179,631 of 180,000 RGBA pixels across 18 Photoshop cases. Twelve matched every pixel. Independent PSD and PSB checks reproduced the same counts. The outside-canvas rectangle with 12.25 px of feather reached 9,999 of 10,000 exact pixels.

An authored feathered mask on a 300,000 × 300,000 canvas retained all 7,717 compared viewport pixels and used 1,152 bytes of allocated mask sample storage. The curved cutout without saved coverage matched 9,643 of 10,000 pixels. Exact authored curves remain open.

Both Mac architectures passed 1,000 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `3510d5fa14a4bb830bc50e17efdcd465253d4d523d60709b6d04ed19b616930f`.

**Development progress.** 25d 17h 51m 30s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-993) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_993.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 992 — Generate coverage from straight RGB32 vector paths

Photato now generates Float32 coverage for editable straight-sided vector masks on RGB32 raster layers when the document lacks a saved coverage plane.

The nine straight-path Photoshop holdouts improved from 88,115 to 89,876 exact RGBA pixels out of 90,000. Both architectures reproduced the result in the live compositor and in independently decoded PSD and PSB exports. The axis-aligned rectangle matched every pixel.

At the mask edge, 2,091 of 2,215 relevant pixels matched. Two 300,000 × 300,000 viewport checks matched across their 1,911 overlapping pixels. The 64 × 64 viewport used 256 KiB. Six curved-path references retained their previous output, with 58,263 of 60,000 exact pixels. Exact coverage for authored curves and residual straight-edge samples remains open.

Both Mac architectures passed 999 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `550d91bb8677a326d19e562a961fa50288f195b7773147aa55e6f995901a88bd`.

**Development progress.** 25d 17h 32m 47s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-992) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_992.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 991 — Match more saved RGB32 vector feather settings

Photato now applies the measured Float32 feather and density arithmetic at additional radius settings for saved RGB32 vector masks.

Both optimized builds preserved 62,469 saved coverage samples. Across 21 Photoshop references, 209,715 of 210,000 RGBA pixels matched exactly. The 12.25 px case at 72% density improved from zero to 9,998 of 10,000 exact pixels.

Five translated viewports on a 300,000 × 300,000 document reproduced all 50,000 samples. Editable paths without a saved mask plane and the remaining feather sample differences are open.

Both Mac architectures passed 998 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `44959c3ed9e60d18a3b5ce633f8053a90a217961e0531b198c2435145f86542a`.

**Development progress.** 25d 17h 11m 44s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-991) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_991.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 990 — Retain saved RGB32 vector mask samples

Photato now retains Photoshop’s stored vector-mask coverage when opening supported RGB16 and RGB32 pixel layers in PSD and PSB.

Both optimized slices preserved all 24,966 stored RGB32 mask samples. Five owned PSDs matched all 50,000 RGBA pixels. The unfeathered path without a saved plane matched 9,809 of 10,000 pixels. A separate 12.25 px feather case kept the raw mask samples and still differed in the merged result.

Both optimized architectures passed 997 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `f8197ad90b53485fbd9c2aeb29f3ac607166023ea8b6e84005e5b7d507163924`.

**Development progress.** 25d 16h 51m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-990) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_990.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 989 — Retain saved RGB16 vector mask samples

Both optimized slices preserved all 1,216 stored RGB16 mask samples and matched all 4,096 unfiltered pixels. After Shape Blur, alpha still matched at all 4,096 pixels. The color result matched 3,852 complete pixels, with a maximum difference of eight stored sample units.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-989) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_990.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 988 — Preview Shape Blur through editable vector masks

Shape Blur now includes editable vector masks on eligible layers and groups in its early preview.

The preview keeps the vector mask in document coordinates with its density, feather, and paired pixel mask. A separate viewport check matched all 3,072 pixels against Photato Apply while retaining the editable mask.

The Photoshop radius-nine trapezoid with an editable vector mask matched 57 of the 303 changed editable pixels. The separate large concave L case still matched all 12,590,081 RGB16 pixels on both optimized slices.

Both optimized Mac slices passed 994 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `f0b3c658e00214a24a8cb99f44d65431308b1c49d6e51a8b28f0c9dc304c668a`.

**Development progress.** 25d 16h 23m 32s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-988) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_988.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 987 — Preview feathered and independently positioned masks during Shape Blur

Shape Blur now previews pixel masks with their own integer position and feather settings.

The early viewport keeps mask bounds, density, inversion, and outside coverage. The tests compare the early viewport samples with Apply at all three RGB depths. A separate RGB32 case checks how feathered mask samples outside the viewport affect blending.

The preview tests compare against Photato Apply. Adobe comparisons for the positioned feathered operation remain open. Both optimized Mac slices still match all 12,590,081 pixels in the separate Photoshop concave L reference.

Both optimized Mac slices passed 991 selected checks. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `1b20c1762e4a05a72a83b367000ead4475757e8a20c95f28ccf7cdafa6077386`.

**Development progress.** 25d 15h 57m 31s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-987) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_987.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 986 — Preview grouped and clipped layers during Shape Blur

Shape Blur now previews eligible groups and clipping layers before Apply.

The early viewport shows nested isolated and Pass Through raster groups with their masks, group opacity, and clipping order. The AppKit tests compare the preview with Apply at all three RGB depths. The RGB32 test also checks a mask outside the viewport that changes the visible result.

Grouped preview output was checked against Photato Apply. Photoshop output for the grouped operation remains open. Both optimized architectures still match all 12,590,081 pixels in the separate Photoshop concave L reference.

Both optimized Mac slices passed 988 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `40106784c615901aa96cf953727417345838e647bf148917db38f1530a7814fd`.

**Development progress.** 25d 15h 37m 28s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-986) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_986.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 985 — Keep Dissolve fixed when panning the Shape Blur preview

Shape Blur now previews Dissolve at the same document coordinates used by Apply.

The preview keeps Dissolve samples fixed while panning. The overlapping viewport checks compare stored samples at all three RGB depths. The native dialog test checks two positions against Apply. Both optimized architectures matched all 12,590,081 editable RGB16 pixels in the separate Photoshop concave L case.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Photato’s Dissolve pattern matched 2,925 of 5,865 overlay pixels in the independent 50% opacity case. Feathered and vector masks, groups, and clipping use the completed composite in this build.

Both optimized Mac slices passed 985 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `4b2e4c90995c3369970836bfe7fd4e0da3faf55dcc70a582b53a99c68fc36f67`.

**Development progress.** 25d 15h 4m 49s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-985) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_985.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 984 — Preview Shape Blur with raster blend modes

Shape Blur now shows eligible flat raster stacks with additional layer blend modes in the early viewport.

The tests compared the 26 supported blend modes at all three RGB depths, with a mask and a moved foreground layer. A second check matched the viewport bytes against Apply on both dense and sparse canvases. Both optimized architectures matched all 12,590,081 editable RGB16 pixels in the separate Photoshop concave L case.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Dissolve, feathered and vector masks, groups, and clipping use the completed composite in this build.

Both optimized Mac slices passed 982 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `06b8e418a3381a6a30b276c4943a02d0a2fc16a28c2ec39f310ce69df850f63d`.

**Development progress.** 25d 14h 45m 41s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-984) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_984.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 983 — Match the Shape Blur preview for a single masked layer

The early Shape Blur preview now accounts for an editable pixel mask on a single large raster layer.

The viewport keeps the edited pixels and the mask separate. It uses full-layer opacity facts so a dark mask sample outside the viewport still selects the same compositing path as Apply. The AppKit check compared stored and displayed samples at all three RGB depths, including sparse 300,000 × 300,000 documents. Both optimized architectures also reproduced all 12,590,081 editable RGB16 pixels in the saved Photoshop concave L case.

The separate Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Feathered and vector masks, groups, clipping, and non-Normal modes use the completed composite in this build.

Both optimized Mac slices passed 980 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `b17333b8473c048ca958fca133321ded2adc8771d3d5eceb768f0b30ea971ae0`.

**Development progress.** 25d 14h 27m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-983) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_983.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 982 — Preview RGB32 pixel masks during Shape Blur

Shape Blur now shows editable pixel masks in the early viewport for eligible large RGB32 Normal stacks.

The preview preserves the mask characteristics and full-layer alpha facts used for compositing. A single nonwhite mask sample outside the viewport can affect the visible result. The new comparisons checked stored and displayed samples for dense and sparse documents against the finished Photato composite. Both optimized architectures also matched the saved Photoshop concave L case across all 12,590,081 editable RGB16 pixels.

The Photoshop radius-nine trapezoid still matches 57 of 303 affected pixels exactly. Dissolve still differs in the independent 50% opacity comparison. Feathered and vector masks, groups, clipping, and non-Normal modes use the completed composite in this build.

Both optimized Mac slices passed 979 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `b5d02e564a406f55cf23a52531dea3309759c5616015df612edfb438ee158b88`.

**Development progress.** 25d 14h 21m 1s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-982) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_982.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 981 — Keep editable pixel masks in the early Shape Blur preview

Shape Blur now shows editable pixel masks in the early viewport for eligible large RGB8 and RGB16 raster stacks.

The viewport samples canvas-aligned pixel masks before the complete composite finishes. Mask density, inversion, and linked or unlinked placement remain in effect, and the edit leaves the masks attached. Both optimized architectures exactly matched the 12,590,081 editable pixels in the saved Photoshop concave L case.

The radius-nine RGB16 trapezoid still matches 57 of 303 affected pixels exactly. A separate Photoshop Dissolve comparison also found a difference in the pattern at 50% opacity. RGB32 masks, feathered or vector masks, groups, clipping, and non-Normal blend modes continue to use the completed composite in this build.

Both optimized Mac slices passed 978 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `1accf3d6fb957aa12ee7b88aef693056c0701a16f963c4ecbd4787bcbe6721b0`.

**Development progress.** 25d 13h 53m 35s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-981) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_981.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 980 — Preview Shape Blur inside a flat Normal raster stack

Shape Blur now previews the selected layer together with the layers above and below it in eligible flat Normal stacks.

The preview respects each layer’s opacity and the active selection. It evaluates the visible region while the complete composite runs. The RGB32 path retains the full-document opacity facts that can affect visible samples. Both optimized architectures exactly matched the 12,590,081 editable pixels in the saved Photoshop concave L case.

An independent Photoshop RGB16 trapezoid at radius 9 matched 57 of 303 affected pixels on both architectures, with a maximum difference of eight stored sample units. This case remains below the output threshold. Masked, grouped and clipped layers and non-Normal blend modes still use the completed composite in this build.

Both optimized Mac slices passed 977 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `835af88b67388a2cfd93b81cee615746b7474d81c8dac66ecaea6d63ff10fb45`.

**Development progress.** 25d 13h 43m 8s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-980) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_980.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 979 — Skip unrelated tile rows in the Shape Blur preview

Shape Blur now skips stored tile rows that cannot contribute to the visible preview.

The viewport begins reading at the first source row needed for the filter halo and keeps the full horizontal runs. In the recorded Debug probe, a 96 × 75 crop below 147,744 unrelated tiles fell from 1.1624 to 0.1016 seconds at the median of three runs. The four probe configurations produced the same RGBA checksum. Both optimized architectures again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

The filter command and viewport fields retain their existing API contract. The timing belongs to one sparse fixture. The saved Adobe triangle and trapezoid comparisons still differ.

Both optimized Mac slices passed 975 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `cd938677343415b098666c62547081241ffea89910ed81321b4de7645649412e`.

**Development progress.** 25d 13h 33m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-979) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_979.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 978 — Show the early Shape Blur preview on transparent layers

See the early Shape Blur preview on transparent layers.

Large aligned Normal RGB raster layers can show the filtered viewport while the full composite runs. The preview includes pixel transparency and layer opacity and preserves the existing selection and transparency-lock behaviour. The RGB16 case with a nearly opaque offscreen pixel waits for the full composite when that pixel could change the visible samples. Both optimized architectures again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

This early preview supports a single aligned Normal raster. Layer stacks and pixel masks are in later checkpoints. The saved Adobe triangle and trapezoid comparisons still differ. A Smart Object test was rerun with an isolated home after it reached the shared authorization registry limit.

Both optimized Mac slices passed 974 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `340a6185e0fad63ee92a864b1024039ebf578c599e073df49d70d62d2a067a1c`.

**Development progress.** 25d 13h 24m 9s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-978) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_978.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 977 — Keep selections in the early Shape Blur preview

The early Shape Blur preview respects rectangular and graded pixel selections.

Large aligned RGB raster layers show the selection before the full composite finishes. The viewport reads neighbouring source pixels for the filter halo and applies the same coverage as the committed edit. The new checks compare actual viewport and committed samples including a soft edge and alpha-locked pixels. Both optimized architectures again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

This build still requires a single opaque raster for the early preview. Transparent sources and multilayer previews are in later checkpoints. The earlier strict Photoshop triangle and trapezoid differences remain.

Both optimized Mac slices passed 972 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `d568a41fcc4e533a151eb693bcdb84eff94251c0048b0f8d0c687fbffed24ca1`.

**Development progress.** 25d 13h 0m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-977) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_977.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 976 — Show visible Shape Blur pixels before the full composite

Large Shape Blur can show the visible pixels before it finishes the full composite.

On supported single opaque raster layers, the viewport renders the same source pixels and filter halo as the committed edit. The overview continues to render in the background. The authenticated workspace state reports whether the visible samples came from the early region or the finished composite. Both optimized Mac slices again matched all 12,590,081 editable RGB16 pixels in the owned Photoshop reference.

Selections, transparent sources and ordinary raster stacks are covered by later checkpoints in qualification. The strict triangle and trapezoid comparisons still differ.

Both optimized Mac slices passed 970 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `217985cca2d047b711681cae105cf49222d03cf1fce68ac7158fc84b286d9627`.

**Development progress.** 25d 12h 44m 42s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-976) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_976.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 975 — Inspect actual Shape Blur pixels

Shape Blur opens at actual document pixels on large images.

The native preview uses a clipped viewport that pans and zooms with the image. At 100% the sample buffer has one backing pixel per document pixel. Photato also offers Fit and retains the shared filter and Undo paths. On both optimized Mac slices, the earlier RGB16 Photoshop capture again matched all 12,590,081 editable pixels, including the 103 changed pixels.

The first viewport still waits for the full composite in this build. Earlier strict triangle and trapezoid differences remain.

Both optimized Mac slices passed 968 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `aa54cf02c05395b9320e02d8b69f388c78c2dfd4b660efa3ee7860a526ce13da`.

**Development progress.** 25d 12h 20m 26s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-975) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_975.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 974 — Skip redundant full-coverage Shape Blur blending

Shape Blur skips redundant blending when the entire raster is selected.

The optimized Apple Silicon and Intel slices again matched all 12,590,081 editable RGB16 pixels against the owned 4,097 × 3,073 Photoshop 27.2.0 capture, including the 103 changed pixels. The result has the same RGBA SHA-256 as build 973. A new regression test checks opaque and transparent inputs with transparency locked, including hidden RGB.

The earlier strict triangle and trapezoid differences remain. The actual-pixel preview and selection-aware preview are separate checkpoints in qualification.

Both optimized Mac slices passed 967 selected checks. The ad hoc-signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `de831e5b5da76414e2ea3a7d3044b2696afb1fe3342a2e972508ae50aadeebed`.

**Development progress.** 25d 12h 2m 26s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-974) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_974.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 973 — Run Shape Blur on paged RGB documents

Shape Blur now runs on paged RGB documents.

The independent Photoshop 27.2.0 comparison matched all 12,590,081 editable RGB16 pixels on each optimized Mac slice, including the 103 changed pixels. The source was an owned 4,097 × 3,073 opaque impulse with a five-pixel concave L. The native filter and authenticated API were also tested on a sparse 300,000 × 300,000 canvas. The tests cover a raster layer, an editable Smart Filter, Undo and a soft selection.

The large-document sheet currently displays a reduced overview. Pixel-scale viewport navigation is being qualified separately. The earlier strict triangle and trapezoid differences remain, and fully populated maximum-size layers still need throughput tests.

Both optimized Mac slices passed 966 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `bd455f2750edf269a3688690413dfb85d7bb577de813d7e8f1e4fb5b8d4fe71f`.

**Development progress.** 25d 11h 42m 54s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-973) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_973.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 972 — Match RGB16 custom Shape Blur arithmetic and layer bounds

Photato uses Photoshop’s measured RGB16 arithmetic for custom Shape Blur.

Both optimized slices matched every editable and merged sample on the four owned concave L captures with opaque, transparent and sparse transparent inputs. The measured five-pixel preset also preserves editable layer bounds and hidden-colour handling. The native chooser, authenticated filter command, PSD and PSB output and Undo use the same operation.

The seven-pixel trapezoid is exact in 193 of its 196 affected editable pixels. It remains below the 99% affected-region threshold. The earlier strict RGB8 and RGB32 triangle references still differ. This build’s selected suite keeps those two strict references tracked separately. Opaque merged PSD channel counts also differ from the measured Adobe files.

Both optimized Mac slices passed 963 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `3133855a5f078f309a71e42623b29b6c0161dd8df512687bb1e52cff16c73861`.

**Development progress.** 25d 11h 26m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-972) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_972.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 971 — Preserve RGB32 folder mask settings when rasterizing

Photato preserves live pixel-mask settings when rasterizing RGB32 folder vector masks.

Six vector Density settings and ten combinations with Reveal and Hide pixel masks matched Photoshop 27.2.0. The 128 additional PSD and PSB comparisons matched the stored mask samples, editable path data, signed mask bounds and merged RGB and alpha. The cases include imported coverage and regenerated coverage, before and after rasterizing. The authenticated command uses the same edit and supports Undo.

The quarter-pixel pixel-mask feather and the tested vector settings are covered. Wider Float32 feather averaging and additional blend modes remain under audit.

Both optimized Mac slices passed 962 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `29f05b1257806a8dc9a957ad3987ed49bac87f0d8d0dfa4040c172df1b5593e1`.

**Development progress.** 25d 11h 6m 18s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-971) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_971.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 970 — Match six more RGB32 folder-mask feather radii

Photato matches Photoshop’s measured RGB32 vector-mask feathering at six additional radii.

Pass Through folders share the measured Float32 filter between live rendering and Rasterize Vector Mask. The 288 new PSD and PSB comparisons match stored mask words and bounds, editable vector data, and merged colour and alpha. The tests cover fractional rectangles, one-pixel impulses, an inverted hole and other owned outlines at 0.125, 0.375, 0.75, 1.5, 1.75 and 2 px. The authenticated command and Undo share the native transaction.

Wider area-window feathering, other mask combinations and broader blend coverage remain under audit.

Both optimized Mac slices passed 960 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `43802cc4ac49e0a54bf8e9ea9e1ea5894c97fa497ff83a21d7ea21b91547e780`.

**Development progress.** 25d 10h 49m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-970) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_970.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 969 — Match short RGB32 folder-vector feathering

Photato matches Photoshop’s measured short vector-mask feather settings on RGB32 Pass Through folders.

The canvas and Rasterize Vector Mask share the measured Float32 filter and preserve the correct mask bounds. All 192 PSD and PSB comparisons match stored mask samples, editable path bytes, and merged colour and alpha before and after rasterization. The captures span four radii from 0.25 to 1.25 px and use six owned outlines, including a fractional rectangle and an inverted hole. The native and authenticated commands restore the same vector settings with Undo.

Wider RGB32 feather and other combinations of masks, transforms and blend modes remain under audit.

Both optimized Mac slices passed 958 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `269533465f7fddb9e00c5624ddf04a746ea7d23bc124aed6715fda335ee898c9`.

**Development progress.** 25d 10h 32m 49s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-969) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_969.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 968 — Match RGB16 Pass Through folder composites

Photato matches the measured 16-bit Pass Through folder composites, including partially transparent backdrops and nested groups.

The renderer rounds the before and after alpha contributions separately, then uses them to mix straight colour before matting. Aligned Normal child layers use the measured mask and opacity arithmetic. PSD and PSB match every merged component in 88 new group comparisons, 24 earlier gradient comparisons, and all 200 measured RGB16 Density and Feather profile comparisons. The authenticated rasterization command and Undo use the native transaction.

The comparisons cover measured Normal raster layers, Pass Through folders, and the recorded mask settings. Wider RGB32 feather, transformed child masks, and other blend combinations remain under audit.

Both optimized Mac slices passed 956 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `99a8cf4a442d342093adba3df1a47214fae3e4fa9e0553d9608ce4f13ba6c2d7`.

**Development progress.** 25d 10h 20m 59s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-968) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_968.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 967 — Match RGB16 folder-mask Density and Feather

Photato matches the measured RGB16 Density and Feather samples on Pass Through folder vector masks.

PSD and PSB keep the edited mask settings and exact samples in 200 RGB16 comparisons. Rasterize Vector Mask uses the matching working-grid rounding and the native and authenticated paths share Undo. Across the profile replays, 24 RGB16 and 16 RGB32 merged images match every compared component. The earlier 432 RGB8 comparisons also passed on both architectures.

These comparisons cover the measured feather radii and density settings. Other RGB16 blend combinations and RGB32 feathered rasterization have remaining differences.

Both optimized Mac slices passed 954 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `bfa2242d8a0c4c2a2170c35ab57355b2ed83455536e31a7f6e7f9082ec5e157c`.

**Development progress.** 25d 10h 14m 38s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-967) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_967.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 966 — Preserve editable deep RGB folder masks

Photato preserves editable vector-mask coverage in supported 16- and 32-bit RGB Pass Through folders.

The renderer uses the matching working-grid conversion for each RGB depth. PSD and PSB retain the vector path and mask-channel declarations, and Rasterize Vector Mask keeps the proper raster-mask bounds. Native editing and the authenticated Photato API share the transaction and Undo. The optimized builds matched all 432 earlier RGB8 comparisons, and matched all merged Float32 words in the 16 unfeathered RGB32 comparisons.

Across 48 high-bit-depth comparisons, all mask records and vector path bytes matched. The stored mask samples matched or were absent as expected in 40 cases. The RGB16 stack composite and live feathering still differ from Photoshop in the remaining cases.

Both optimized Mac slices passed 951 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `e35cde086350360591ed8303d619f137af07d22b1fa3d738b1c806149dc1885c`.

**Development progress.** 25d 9h 26m 43s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-966) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_966.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 965 — Preserve editable L, U and stepped folder masks

Photato preserves editable L, U and stepped vector-mask outlines on Pass Through folders.

The eight new RGB8 references cover straight right-angle paths, inward corners, inversion, intersections, XOR, off-canvas contours, and live density and feather. The desktop and authenticated Rasterize Vector Mask workflow preserve the same rendered result and support Undo. Both optimized architectures matched 64 new PSD and PSB comparisons and 368 earlier ones.

Slanted and curved paths, and wider coverage at other colour depths, remain under audit.

Both optimized Mac slices passed 949 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `1dc1e7609ed31b6b2db927cb08e4c488b3591859aebfde7bc93f181f89fc2461`.

**Development progress.** 25d 9h 17m 3s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-965) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_965.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 964 — Preserve editable overlapping rectangular folder masks

Photato preserves editable folder masks when rectangular vector components overlap or white-exterior pixel masks share the same folder.

The 10 overlapping-path references include Add, Subtract, Intersect, Exclude, inverted paths and empty intersections. The 11 white-exterior references cover separate editable raster mask channels, transparent artwork and live density and feather. The canvas, native archive and authenticated Rasterize Vector Mask command share the implementation, including Undo.

This evidence covers straight rectangular RGB8 mask components. Curves, transformed masks and other colour depths have separate open comparisons.

Both optimized Mac slices passed 947 selected checks and 368 independent PSD and PSB comparisons each, including exact merged colour and alpha. The signed Universal macOS 14+ preview passed both offscreen launch checks. The ZIP SHA-256 is `34c663dcb6b739de973b2779fd0e9089e28510618686040d47d0c716e31c8dfc`.

**Development progress.** 25d 8h 56m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-964) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_964.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 963 — Keep white-exterior pixel masks editable on Pass Through folders

A pixel mask created by Hide Selection can keep a white exterior and its own bounds when combined with a folder vector mask. PSD and PSB preserve the separate pixel mask channel alongside the editable vector path.

The 88 independent file comparisons passed. The initial Intel release run reported one Workflow Guide menu-position failure. A targeted rerun passed on both Mac slices. Build 964 includes the white-exterior changes and passed the full selected suite on both slices.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-963) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_964.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 962 — Preserve inverted and compound rectangular folder masks

Photato preserves editable inverted and compound rectangular masks on RGB8 Pass Through folders.

The eight Photoshop references include a fractional inverted rectangle, an inverted rectangle crossing the canvas, a rectangular hole, disjoint islands, and masks paired with editable pixel coverage. Both optimized architectures matched 64 new PSD and PSB comparisons and 136 earlier disjoint-mask cases. The checks covered channel declarations, mask records and samples, and merged colour and alpha. The native and authenticated Rasterize Vector Mask paths also passed Undo checks.

The measured paths use straight rectangular components. Crossing components, curves, and deeper colour modes need separate coverage.

Both optimized Mac slices passed 943 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `8d670bca2214a4aa28aa6d923fd5bd6db6ae85ce32b876640dee23ed42f76c24`.

**Development progress.** 25d 8h 29m 7s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-962) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_962.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 961 — Preserve editable masks when a folder intersection is empty

Photato keeps both editable masks on Pass Through folders when their intersection is empty.

Both optimized architectures matched all merged colour and alpha samples, folder-mask records, channel declarations, and stored mask samples in 136 PSD and PSB comparisons. The 17 reference states include disjoint, touching, one-column, overlapping, off-canvas, and empty masks, with combinations of live Density and Feather. The authenticated Rasterize Vector Mask command shares the native transaction and Undo.

The comparisons cover RGB8 folders and the captured mask settings. Higher bit depths, slanted and curved contours, and other blend modes remain under audit.

Both optimized Mac slices passed 941 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ffa31ea3bf8b692b719dfcda8327fc09a4f6ebc2b0f8106fd976beae5f7bb66c`.

**Development progress.** 25d 8h 13m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-961) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_961.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 960 — Match fractional rectangular vector masks

Photato reproduces the measured subpixel coverage for fractional rectangular masks on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample and all tested folder-mask records and bytes in 32 PSD and PSB comparisons. The tests cover reopening Photoshop files and regenerating the coverage from the editable paths, before and after rasterization.

The tests cover fractional rectangles, combined pixel and vector masks, and live settings on either or both masks. Slanted and curved contours still show antialiasing differences in the independent audit.

Both optimized Mac slices passed 939 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `9174004181fd0b69188e21f74e11348f73453d80273825fac53e4148da39d17e`.

**Development progress.** 25d 7h 53m 1s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-960) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_960.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 959 — Preserve live settings for paired folder masks

Photato preserves separate live density and feather settings for both masks on a Pass Through folder in PSD and PSB.

Across both Mac architectures, all 60 editable folder-mask records and the corresponding stored mask channels matched Photoshop. The audit also matched 144 group-end records across the 72 PSD and PSB comparisons.

Merged pixels matched exactly in 38 of 72 comparisons. Each remaining comparison differed by one sample value at up to two merged RGB pixels and two alpha samples. The lowest affected folder-mask result after baking a vector property was 99.644%. Rasterized child masks reached at least 99.824% exact agreement in the affected area, with a largest individual byte difference of 14.

Both optimized Mac slices passed 937 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ef770c867525d4f7f4da03008f426d5fd7758f63476664ebb1cfccfd93657bbd`.

**Development progress.** 25d 7h 36m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-959) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_959.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 958 — Keep folder vector masks editable in PSD and PSB

Photato preserves editable vector masks on Pass Through folders in PSD and PSB, including folders with a separate pixel mask.

Both Mac architectures matched every merged colour and alpha sample in 60 Photoshop comparisons. The saved folder-mask samples, path data and mask settings matched, along with 120 group-end records.

The tests covered two folder opacities, a hidden backdrop, a second grayscale mask, and live vector-mask density and feather. The lowest affected-area result for child-mask rasterization was 99.809%, with differences of one byte. Disabling a saved pixel mask can expose vector edge samples that were ambiguous in the combined channel.

Both optimized Mac slices passed 935 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `719afbcf09779e60e5e43ab9f1d145bcf431b2a731fee0d163efe2909f46d0cd`.

**Development progress.** 25d 7h 18m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-958) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_958.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 957 — Match the tested folder-mask feather range

Photato matches the tested live pixel-mask feather settings from 0.5 px through 120 px on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample in 80 Photoshop comparisons. The saved folder-mask samples and settings matched, along with 160 group-end records.

The eight tested feather values were 0.5, 1.25, 3, 3.5, 7, 11, 80 and 120 px. Three cases also reduced density to 67%. The lowest affected-area result for child-mask rasterization was 99.800%, with differences of one byte. Other fractional settings and non-aligned masks use the existing fallback.

Both optimized Mac slices passed 933 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `56f53ce155b3a32a892840111d8cffaf1167483bf755382b8cf746b457989d27`.

**Development progress.** 25d 7h 5m 27s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-957) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_957.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 956 — Preserve live density and feather on folder masks

Photato preserves live pixel-mask density and 2.5 px feather on Pass Through folders in PSD and PSB.

Both Mac architectures matched every merged colour and alpha sample in 40 Photoshop comparisons. The saved folder-mask samples, density, feather metadata and 80 group-end records matched too.

The tests covered density at 33% and 67% and live feather at 2.5 px. The lowest affected-area result for child-mask rasterization was 99.824%, with differences of one byte. Other live feather radii still need independent comparisons.

Both optimized Mac slices passed 931 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ef51cf487fc29e6f06a5431e86947c2824c4439495702ff100e5d9f7dffd3d98`.

**Development progress.** 25d 6h 55m 56s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-956) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_956.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 955 — Preserve editable pixel masks on Pass Through folders

Photato preserves editable pixel masks on Pass Through folders in PSD and PSB.

The native compositor and the importer use the same RGB8 mask and opacity calculation. Both Mac architectures matched all merged colour and alpha pixels in 60 Photoshop comparisons. The same comparison matched all 120 group-end records and each tested folder mask.

The tested settings include aligned masks with stored graded edges, several folder opacities, and nested masked groups. Child-mask rasterizations still differ by up to one byte. The lowest affected-area match is 99.809%.

Both optimized Mac slices passed 929 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `ce03454778799ff4ac01fccd5c6411a98928b3c77be7cb5a03340123fdf45368`.

**Development progress.** 25d 6h 14m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-955) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_955.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 954 — Match Photoshop group-end records in PSD and PSB

Photato writes Photoshop-compatible structural closing records for layer groups in PSD and PSB.

The independent file audit matched all 130 group-end records in 60 exports. It checked the name, bounds, ordered channels, flags, blend header and section-divider bytes. Both Mac architectures also matched all merged colour and alpha samples in the 60 comparisons.

Rasterized child-mask samples still differ by up to one byte. The lowest affected-mask match is 99.809%. This audit covers the tested structural fields and pixels. Some other metadata differs across editors.

Both optimized Mac slices passed 927 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d33db1665d5be717273db32b385e23203eb89e66fcd4f07038ccfe27b671dd92`.

**Development progress.** 25d 5h 57m 23s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-954) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_954.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 953 — Preserve folder opacity beneath other layers

Photato preserves editable masks in reduced-opacity Pass Through folders beneath other layers and in nested or successive folders.

Both Mac architectures matched all 23,240 merged colour and alpha pixels in each of 60 Photoshop PSD and PSB comparisons. The samples cover a partially transparent top raster, hidden and translucent backdrops, and nested or successive opacity scopes.

The affected child-mask regions matched at least 99.809%. Individual differences are at most one byte. The group-end visibility flag and exact editable mask samples remain open in this build.

Both optimized Mac slices passed 926 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `273242c547914cf56bbe758102cff4e10628a782447f644b9ba1ca97007ab130`.

**Development progress.** 25d 5h 40m 53s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-953) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_953.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 952 — Keep folder masks editable over transparency

Photato preserves editable masks in reduced-opacity Pass Through folders over translucent layers and transparency.

Both Mac architectures matched all 23,240 merged colour and alpha pixels in each of 60 Photoshop PSD and PSB comparisons. The samples cover opacity at 33%, 57%, and 80%, with each of the three child masks rasterized separately and together.

The affected child-mask regions matched at least 99.790%. Individual differences are at most one byte. The group-end visibility flag, additional group arrangements and exact editable mask bytes remain open in this build.

Both optimized Mac slices passed 924 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `28904e3700318899cc89ff1be8f1f317a9e0c3732d459dfa9c1f4171ccf79a71`.

**Development progress.** 25d 5h 26m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-952) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_952.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 951 — Preserve editable masks at reduced folder opacity

Photato preserves editable masks in reduced-opacity Pass Through folders over opaque layers.

Both Mac architectures matched all 23,240 merged RGB pixels in each of 30 Photoshop PSD and PSB comparisons. The examples cover opacity at 33%, 57%, and 80%, with each of the three editable masks rasterized individually and together.

Rasterized editable masks differ by at most one byte per changed sample. The lowest exact result across the affected mask areas is 99.805%. This build verifies opaque backdrops. Transparent backdrops, additional group arrangements and exact editable coverage remain open in this checkpoint.

Both optimized Mac slices passed 922 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `2a6962ceb1a5cd287de528f28d6abbeb6d3a97a241076a3e91a56b7a6df7400f`.

**Development progress.** 25d 5h 17m 57s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-951) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_951.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 950 — Preserve editable masks in nested Pass Through folders

Photato preserves editable masks inside nested Pass Through folders.

Both Mac architectures matched Photoshop 27.2.0 in 20 PSD and PSB comparisons with two nested folders at full opacity. Each of the 23,240 merged RGB pixels matched over opaque and translucent backdrops, along with the translucent alpha plane. The tests cover editable saves and individual and combined mask rasterization.

Rasterized target masks differed by one byte at 26–40 samples per mask. A group-end flag also differed. The separate 57% folder-opacity control still differed from Photoshop in this build.

Both optimized Mac slices passed 920 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `80de2e9dbc065b4034294559f6423a66ee9045c32cd33630688bd79dec48127b`.

**Development progress.** 25d 5h 1m 24s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-950) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_950.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 949 — Build Photato inside the Xcode script sandbox

Xcode now generates the app icon and compiles optional Core ML assets in its writable temporary directory. The maintained project and XcodeGen spec declare the wrapper inputs and preserve macOS 14 support. Universal Debug built with script sandboxing enabled. Model output matched all 147,456 Sky and 5,146,800 Landscape CPU samples. The build also verified adding and removing the optional People Parts and Local Upscale assets.

[Build 949 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_949.md).

## 2026-11-30 — Step 948 — Retain vector-only coverage in neighboring layers

Photato preserves the merged color when editable masks sit next to a vector-only mask in an RGB8 layer stack.

Photoshop 27.2.0 saved three owned examples with the vector-only layer below, between, or above the editable masks. Both Mac architectures matched all 23,240 merged RGB pixels in each of 24 PSD and PSB comparisons. The vector-only neighbor kept its saved coverage while each target was rasterized alone and with the other targets.

Rasterized target masks differed by one byte at 28–40 samples per mask. The comparisons verify the visible output and the unchanged vector-only layer. Exact rasterized samples and other layer geometries still need verification.

Both optimized Mac slices passed 918 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `b806b492287a73dc60e8608470424ef5002a4b36e4459385cacd38d075220e7e`.

**Development progress.** 25d 4h 44m 59s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

The Xcode Debug build needed a local script sandbox override for the icon conversion. The older archive paths listed by the strict historical evidence check are still unavailable in the public checkout. This checkpoint adds no new missing references.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-948) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_948.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 947 — Recover three and four overlapping editable masks

Photato preserves saved RGB8 color and alpha in layered files with three or four overlapping editable masks.

Photoshop 27.2.0 saved two owned examples with translucent and opaque backdrops. Both Mac architectures matched all 23,240 merged RGB and alpha samples in each of 22 PSD and PSB comparisons. The comparisons include the editable files, individual mask rasterizations, and rasterizing every mask.

Rasterized editable masks differed by one byte at 26–39 samples per mask. Independent recomposition confirmed that both sets of editable values produce the same preview at all 88 and 133 affected positions. Exact editable mask values and extended group configurations still need verification.

Both optimized Mac slices passed 917 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d50d26c53c9f665ad728bbaf5c7472dd2bdad6d2567950bedf103ad84ea1ab07`.

**Development progress.** 25d 4h 28m 18s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-947) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_947.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 946 — Recover paired masks over translucent backdrops

Photato preserves the saved RGB8 color and alpha when two editable masks overlap over transparent or translucent content.

Three owned Photoshop references cover a hidden underlay, a grid with varying opacity, and a grid that is opaque on half the canvas. All 23,240 merged RGB pixels and alpha samples match in each of 24 PSD and PSB comparisons, including when either mask or both masks are rasterized.

The rasterized lower masks differ by one byte at 33–36 samples per reference. The upper masks differ by one byte at 27–28 samples. Enumerating compatible coverage values confirms that both editable pairs produce the same saved color and alpha at the differing positions. Exact editable mask bytes and larger stacks require further checks.

Both optimized Mac slices passed 915 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `4efecc939ca4a4c238be82e0160315617361fea2cc552a09b21e80a741d46f36`.

**Development progress.** 25d 4h 9m 37s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-946) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_946.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 945 — Recover both masks in overlapping RGB8 layers

Photato preserves the saved RGB8 composite when two editable masks overlap over an opaque backdrop.

Four owned Photoshop references cover overlapping layers and masks that cross the right, lower, or upper-left canvas edge. All 23,240 merged RGB pixels match in each of 32 PSD and PSB comparisons, including after rasterizing either mask or both.

The rasterized lower masks differ by one byte at 36–37 samples per reference. The upper masks differ by one byte at 26–33 samples. Thirty differences are outside the merged preview. Enumerating the compatible values confirms that both editable values yield the same saved color inside the preview. Full editable mask byte agreement and translucent or more complex stacks remain open at this checkpoint.

Both optimized Mac slices passed 913 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `67c38eaa7e3aaf832ad90de4f8d2df8069758c2cd789b4e46e0c2bf0400efdee`. The Workflow Guide tests that failed in the intermediate builds passed as part of this checkpoint.

**Development progress.** 25d 3h 54m 36s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-945) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 944 — Read saved mask coverage over opaque backgrounds

Recover coverage from three-channel Photoshop previews with a proven opaque backdrop. Keep named alpha channels and restore merged transparency if the backdrop is hidden. Both independent optimized replays matched the saved pixels. The broader Intel test hit the same Workflow Guide check.

[Build 945 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md).

## 2026-11-30 — Step 943 — Match filtered pixel masks in layered RGB8 output

Use translated RGB8 pixel-mask coverage after density and feather. Both independent optimized replays matched the merged reference. The broader Intel test had a Workflow Guide popup failure. It passed three isolated reruns on the same binary.

[Build 945 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md).

## 2026-11-30 — Step 942 — Use the pixel masks on neighboring raster layers

Use translated unfeathered grayscale neighbor masks in the saved layer order. Both architectures passed 908 checks and preserved the neighboring mask planes and merged samples.

[Build 945 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md).

## 2026-11-30 — Step 941 — Recover editable masks on layers with translucent pixels

Reverse the separate raw-pixel alpha and layer-opacity steps. The Photoshop layer uses varying stored alpha and 82% opacity. Both architectures passed 907 checks and matched each merged pixel on the reference.

[Build 945 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_945.md).

## 2026-11-30 — Step 940 — Read mask coverage from ZIP-compressed Photoshop previews

Photato now recovers editable vector mask coverage from Raw, PackBits, ZIP and predicted ZIP merged previews in eligible layered RGB8 files.

The four-layer Photoshop reference matched all 23,240 merged RGB pixels and alpha samples in PSD and PSB, before and after rasterizing the center vector mask. The ZIP tests recoded the saved Photoshop preview and retained the same original samples.

The rasterized editable mask differs by one byte at 15 samples. More than one original mask value can reproduce the saved color and alpha at those positions. Other stack structures, mask settings and color modes still need qualification.

Both optimized Mac slices passed 906 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `447aa1f6371871f14cf8ee5a70c068847cb5dd47abad0c1b7d74c64a9da601f5`.

**Development progress.** 25d 2h 32m 13s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-940) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_940.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 939 — Use merged color to resolve visible mask differences

Check candidate mask values against the stored RGB when the saved alpha permits multiple values. The two visible differences in the four-layer reference are resolved with Raw and PackBits merged previews. Both optimized architectures passed 905 selected checks.

[Build 940 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_940.md).

## 2026-11-30 — Step 938 — Recover mask coverage between translucent raster layers

Recover the range of valid mask values in layer order with partially opaque rasters above and below the target. Both optimized architectures passed 905 selected checks. The four-layer comparison matched all merged alpha samples and differed by one byte at two merged RGB pixels.

[Build 940 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_940.md).

## 2026-11-30 — Step 937 — Match masked RGB8 Normal layer composition

Normal RGB8 raster stacks with eligible editable masks use the integer compositor for display and PSD or PSB export.

Both formats reproduce every merged RGB pixel and alpha sample in the overlapping selection fixture before and after rasterization. A second reference with layer opacity at 58% and a translated grayscale mask also matches every merged RGB and alpha sample.

The overlapping fixture has 14 one-byte differences in its rasterized editable mask. Its saved merged color and alpha admit more than one original mask value at those positions. Other stack structures, mask settings and color modes still need qualification.

Both optimized Mac slices passed 904 selected checks. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `d7c021ef2ff006cac765a17d17356d79717469e87360e71e3b4ea2c3fc8114b6`.

**Development progress.** 25d 1h 34m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-937) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_937.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 936 — Keep recoverable mask coverage under overlapping rasters

Editable coverage retains the valid interval implied by Photoshop’s saved alpha under a single overlapping normal raster. Native archive 125 preserves those intervals. Both optimized architectures passed 903 selected checks. The Intel Landscape analysis uses the CPU path.

[Build 937 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_937.md).

## 2026-11-30 — Step 935 — Recover selection-mask coverage with disjoint visible layers

Recovery now accepts disjoint visible raster siblings and ignores hidden layers. An owned three-layer document matches its Photoshop merged output and both editable masks in PSD and PSB. Both optimized architectures passed 902 selected checks.

[Build 937 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_937.md).

## 2026-11-30 — Step 934 — Match reopened Photoshop selection mask rasterization

Reopened Reveal Selection and Hide Selection PSDs keep both editable masks. Rasterize Vector Mask now matches the saved Photoshop mask for both owned references.

Both stored mask channels, the editable layer pixels, the flattened image and merged alpha match in PSD and PSB. The rasterized Hide Selection case matches all 23,240 mask samples and stores the mask at the canvas origin. Native archive 124 preserves the required coverage.

Both optimized Mac slices passed 901 selected tests. The signed Universal macOS 14+ app passed both offscreen launch checks. The ZIP SHA-256 is `0e868f1dfe6c23a95480eeb85f4ca688c0cbf0ba38a9f07aa70c49ac8618a201`.

**Development progress.** 25d 0h 48m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-934) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_934.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 933 — Recover isolated Reveal Selection coverage from saved alpha

The saved composite alpha recovers the exact mask inside the measured opaque layer. Both optimized reference replays passed. The Intel broad suite had one Camera Raw Landscape abort, so this checkpoint stayed in testing.

[Build 934 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_934.md).

## 2026-11-30 — Step 932 — Preserve cropped vector coverage after reopening Photoshop files

Keep the recorded part of Photoshop’s generated vector mask when a selection leaves a crop or an excluded region. The optimized suite passed 897 checks on each architecture. The first rasterized Reveal Selection comparison still had 32 one-value differences.

[Build 934 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_934.md).

## 2026-11-30 — Step 931 — Keep both Photoshop selection mask channels

Reveal Selection and Hide Selection keep both mask channels when saving PSD and PSB with an existing vector mask and its complete recorded coverage.

The Reveal Selection reference matched 2,016 generated and 2,016 editable samples. The Hide Selection reference matched 3,397 generated and 2,204 editable samples. Each export matched all 3,901 editable RGBA pixels and 23,240 merged RGB pixels.

Both optimized Mac slices passed 892 selected tests. The signed Universal macOS 14+ app passed signature and offscreen launch checks. The ZIP SHA-256 is `0fa7ab7f245261fc07d550ba77760bd1ed7f81f4dbd5c73d5cf1cf9709ef0439`.

**Development progress.** 25d 0h 1m 27s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-931) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_931.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 930 — Preserve empty and painted Photoshop mask channels

Editable PSD and PSB saves preserve Photoshop’s empty and painted pixel masks beside a linked Reveal All vector mask. The first brush stroke stores just its affected region.

Each export matched all 2,226 samples in each of the two mask channels, all 19,200 editable RGBA pixels and all 19,200 merged RGB pixels for the painted-mask reference. The empty and painted mask records also match. Photoshop reopened the PSB and exposed both editable mask controls.

Both optimized Mac slices passed 890 selected tests. The signed Universal macOS 14+ app passed signature and offscreen launch checks. The ZIP SHA-256 is `272e8fe3ccdb48516ea65c16d485b2c801b801c834bb5e8d1740c21c2125f3b7`.

**Development progress.** 24d 23h 39m 21s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-930) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_930.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 929 — Rasterize fill content and keep its masks

Layer → Rasterize → Fill Content converts Solid Color, Gradient Fill and Pattern Fill layers to pixels while keeping their pixel and vector masks. Undo restores the editable fill.

Both optimized Mac slices matched all 19,200 editable RGBA pixels, 19,200 merged RGB pixels and 60 vector path bytes against the captured Photoshop RGB8 Solid Color result in PSD and PSB.

Both slices passed 888 selected tests. The signed Universal macOS 14+ application passed signature and offscreen launch checks. The ZIP SHA-256 is `4b1471caee511b6fdc6fd5b84b1d66e1ee01c6fd607ac00d72f2ac1c3357ebc1`.

**Development progress.** 24d 23h 27m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-929) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_929.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 928 — Preserve the bounds of masks made from selections

Reveal Selection and Hide Selection create paintable pixel masks in the selection’s document-space bounds. Photato’s authenticated API exposes the five native layer-mask creation commands with shared Undo and targeting.

The matched Photoshop workflow created a 56 × 36 pixel mask, rasterized the existing vector mask, and exported PSD and PSB. Each format matched 2,016 stored mask values, 3,901 editable layer pixels and 23,240 merged pixels.

Both architectures passed 882 selected tests. The signed Universal macOS 14+ download passed verification and offscreen launch on both architectures. SHA-256 062126ab044a61e6099113df735b2c7c0ca1643c08b7e6eccdd8f4e65b95692c.

**Development progress.** 24d 23h 0m 15s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-928) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_928.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 927 — Keep pixel-mask bounds when rasterizing vector masks

Layer → Rasterize → Vector Mask preserves an existing pixel mask’s authored bounds when the full vector coverage is available. Reveal All and Hide All can also attach vector masks to a locked Background, converting it to Layer 0 in one Undo.

With full stored vector coverage, each PSD and PSB export matched all 2,016 mask samples, 3,901 editable layer pixels and 23,240 merged pixels. The standalone and Reveal All conversions also matched 28,541 mask samples, 7,802 editable pixels and 46,480 merged pixels per format.

Both architectures passed 878 selected tests. The signed Universal macOS 14+ download passed verification and offscreen launch on both architectures. SHA-256 acf0e11eb9d6a74d9061ea756c1bb8daaf88b8ceea659a6765307d9f01aa5aa7.

**Development progress.** 24d 22h 43m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-927) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_927.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 926 — Implement Rasterize Vector Mask and record qualification failure

Layer › Rasterize › Vector Mask and the Photato API converted an editable vector mask to a paintable layer mask in one Undo. Both optimized architectures matched the Photoshop standalone and Reveal All fixtures, including all 28,541 mask samples per format.

Intel passed 876 selected tests. Apple Silicon passed 875 of 876. The Workflow Guide test for highlighting Save Selection controls failed on two attempts. This candidate was held. Build 927 reran the check successfully on both architectures and includes the feature.

[Build 927 qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_927.md)

## 2026-11-30 — Step 925 — Preserve Photoshop vector-mask coverage through editable saves

Photato keeps the raster coverage saved with an editable Photoshop vector mask. The mask path stays editable. Whole-pixel moves carry the saved coverage with the path, and geometry changes regenerate the coverage.

Four Photoshop RGB8 captures matched in PSD and PSB on both architectures. Each format matched all 17,762 editable raster pixels, 14,013 stored mask samples and 92,960 merged pixels. A separate reopen and nudge matched the vector path, stored mask and all 23,240 merged pixels in each format.

Both architectures passed 873 selected tests. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 cfe5a31239a2fe33b4d3b359ce5840d591b3e92eb78da737b9f7d11231e24991.

**Development progress.** 24d 21h 38m 9s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-925) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_925.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 924 — Reopen pixel layers with warped vector masks

Photato reopens Photoshop pixel layers whose Warp invalidated their live shape controls. Their vector masks stay editable, including the path, linkage, Feather and Density.

Four Photoshop captures reopened in both PSD and PSB. For each format, both optimized builds matched all 17,762 editable raster pixels and retained the vector paths.

Both architectures passed 871 selected tests. The output audit records 123 passes and 36 cases below the threshold. The signed Universal macOS 14+ package passed signature verification and offscreen launch on both architectures. SHA-256 346a377c387dcc0445f7960770474541bcf49352ab562ff81a70d8544abec731.

**Development progress.** 24d 21h 21m 51s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-924) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_924.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 923 — Match 2.5-pixel Feather on aligned RGB8 masks

The RGB8 renderer now uses the measured four-pass response at 2.5 pixels of Feather on aligned layer masks. The layer mask stays editable, with its own bounds, Feather and Density.

The saved PSD matched all 23,240 merged pixels in the owned Photoshop reference, including every one of the 1,332 affected pixels. Both optimized Mac architectures reproduced the result.

Both architectures passed 870 selected tests. The output audit records 122 passes and 35 cases below the threshold. The signed Universal macOS 14+ package passed signature verification and offscreen launch on both architectures. SHA-256 755318ee5ac211a4e23a5ee1133b3844ec2a31abb36499c8082638173de51e9e.

**Development progress.** 24d 21h 6m 33s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-923) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_923.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 922 — Nudge Warp without resampling linked masks

Focus the Custom Warp canvas and use an arrow key to nudge the mesh by one pixel. Hold Shift to move it by ten. A whole-pixel move preserves the original artwork and an independently bounded linked pixel mask. Linked vector paths follow the layer, and unlinked paths stay fixed. The native workspace and `layer.warp` share the edit.

Four Photoshop references matched all 17,130 editable RGBA pixels, 7,296 stored mask samples and both vector paths. The oversized-mask reference matched all 33,408 merged pixels. Undo restored the original position in the native app.

Both architectures passed 869 selected tests. The output audit records 121 passes and 36 cases below the threshold. The signed Universal macOS 14+ package passed signature verification and offscreen launch on both architectures. SHA-256 bbbe644ab0a816a8e0afed1e37d6b6dc7e5391db372347e2e3b31f26ef6f37be.

**Development progress.** 24d 20h 51m 26s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-922) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_922.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 921 — Keep unlinked vector masks fixed during Warp

Warp now leaves an unlinked vector mask fixed and editable while reshaping the artwork on supported pixel layers and Smart Objects. The native workspace and `layer.warp` use the same edit. Native archive version 120 records a retained Smart Object Warp with a vector mask.

All 190 normalized vector-mask bytes from the owned Photoshop reference matched on both optimized Mac architectures. The saved PSD and PSB kept the original path, Feather and Density.

Both architectures passed 868 selected tests. The output audit now records 114 passes and 33 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 adbd972679e58e5eb97744b8e0572d6819a2afd06abcfad7f02be7f48b124ec6.

**Development progress.** 24d 17h 46m 44s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-921) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_921.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 920 — Keep Adobe Arch Warp editable in Smart Objects

Photato now opens the Adobe Arch Warp mesh as an editable preset on supported Smart Objects. New Arch edits use the observed circular geometry. Earlier Photato documents keep their original preset geometry.

Both optimized builds preserved all 33,408 stored layer RGBA16 pixels in each of two owned Photoshop captures on PSD export. A separate PSB reopened in Photoshop with editable vertical Arch at −60%.

Both architectures passed 867 selected tests. The output audit records 114 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 a4a7fa08c2f149d38a8f91f73c2fc606cb6cd81d67f3d9a731d3a1784dcb3582.

**Development progress.** 24d 18h 14m 41s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-920) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_920.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 919 — Keep Warp previews moving during a drag

During a Warp drag, the workspace now finishes the render in progress and keeps the newest pending controls. The canvas can update while the pointer is moving, and Commit applies the latest completed edit.

Three focused Xcode Debug tests covered continuous controls, the final preview, Commit, Undo and the authenticated Photato API. Both optimized architectures passed the focused Warp tests.

Both architectures passed 864 selected tests. The output audit still records 112 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 59d4ffc334609a0c1470ead1892ccbb6f511c3f3a6cf028d9862ead3b48936a9.

**Development progress.** 24d 19h 55m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-919) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_919.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 918 — Render the visible area of warped Smart Objects during Free Transform

Free Transform now renders the visible region of a warped Smart Object before committing the full edit. The preview preserves the editable Warp and uses the linked mask’s feathering around the viewport.

In a 160 × 128 viewport on a 1,536 × 1,152 raster, all 20,480 samples matched the full rendering. Median Core time in Xcode Debug dropped from 13.56 seconds to 0.91 seconds, and the renderer stored nine tiles instead of 432.

Both architectures passed 863 selected tests. The output audit still records 112 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 0f5b5453e3de2a730d45cc20a8f76865cd218d02e8958a2abb3c4d2671e230db.

**Development progress.** 24d 19h 44m 3s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-918) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_918.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 917 — Export earlier rotated masks with editable Feather

Earlier Photato documents could keep a quarter turn or reflection as transform metadata on a linked feathered mask. The PSD and PSB writers now place eligible stored samples on the destination grid and render the merged preview from that same export copy.

Reopening an owned native archive in the earlier representation and exporting it reproduced all 5,427 editable layer RGBA pixels, 6,675 mask samples, and 33,408 merged pixels from the captured Photoshop RGB8 quarter turn on both optimized architectures. PSD and PSB retained 3.5 px editable Feather.

Both architectures passed 861 selected tests. The output audit recorded 112 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 972a1635b0654f6996b3720bb0528e78c9ac838598412b3b8b5b6419f64c9f5c.

**Development progress.** 24d 19h 24m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-917) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_917.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 916 — Keep linked feathered masks editable after quarter turns

Free Transform now reorients eligible linked raster masks with the pixel layer at grid-aligned quarter turns and reflections. The editable Feather setting remains on the destination mask grid. The native and Photato API paths share the transform.

Both optimized architectures matched all 5,427 editable layer RGBA pixels, 6,675 mask samples, and 33,408 merged pixels in the owned Photoshop 27.2.0 quarter-turn capture. All 6,364 affected merged pixels matched. The PSD and PSB reopened with 3.5 px Feather.

Both architectures passed 860 selected tests. The output audit recorded 109 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 7e71ba189ef9c21f9fc15096442bea9d68b1f7ee7745aa648b98919afc0af512.

**Development progress.** 24d 19h 15m 0s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-916) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_916.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 915 — Resize large linked feathered masks

Bicubic Free Transform now resizes eligible linked raster masks in tiles. The same scaling phase applies to the visible preview and the saved mask. Feather remains editable.

A 300,000 × 300,000 native document reopened with an editable 225,000 × 225,000 mask and the original 3.5 px Feather. An 8,128 × 8,128 PSB reopened with an exact 6,096 × 6,096 mask. Both optimized slices also reproduced the two previously captured Photoshop RGB8 scales.

Both architectures passed 859 selected tests. The output audit recorded 106 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 f342f410e59a95125d3cb68bbf91459111d6446c818c4d7d27dd9c398ba31db8.

**Development progress.** 24d 18h 58m 9s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-915) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_915.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 914 — Keep linked feathered masks editable when scaling

Axis-aligned Bicubic Free Transform now stores eligible linked RGB8 masks on the resized raster layer grid. The scale keeps Feather editable and can be saved to PSD and PSB. The zoomed preview uses the same mask phase as commit.

Two owned Photoshop 27.2.0 desktop captures reproduced all 11,542 stored mask bytes, 9,648 editable RGBA pixels and 66,816 merged pixels on both optimized architectures. The affected region accounted for 13,256 of the merged pixels. The native and authenticated API workflows agreed and Undo restored the originals.

Both architectures passed 857 selected tests. The output audit recorded 106 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 e24a425ad02a400b7991e459982d6d68fce01a779311b1bf178d912e05ea296e.

**Development progress.** 24d 18h 39m 54s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-914) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_914.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 913 — Copy mapped viewport crops by tile rows

Large crops from mapped documents now copy stored tile rows into the output. The crop skips output tiles that match the implicit pixel and owns its samples after the source mapping is released.

For 768 × 512 mapped crops on Apple Silicon, the median Debug benchmark dropped from 233.19 to 53.83 ms when aligned to the tile grid, and from 232.49 to 55.59 ms when unaligned. The before and after Float32 hashes match.

Both architectures passed 855 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 92c23145e76294d4074795545a12fe97b6211eafdedce32b1b6ae4ba39929212.

**Development progress.** 24d 18h 7m 4s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-913) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_913.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 912 — Speed up close Free Transform previews

Close Free Transform previews now sample the visible source region and copy stored viewport rows in spans. Aligned crops can share whole resident tiles. A crop from mapped storage owns its samples so the original mapping can be released.

For a 768 × 512 viewport with a cutout outside the visible region, the optimized headless render went from 63.23 to 26.72 ms on Apple Silicon and from 84.62 to 44.15 ms under Rosetta. Display bytes were identical. The separate Debug crop benchmark went from 155.68 to 5.54 ms for an unaligned resident crop and preserved every stored Float32 bit.

Both architectures passed 853 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 e34c7dedbe9399a31a6203f62d631af06ead586048ee9509d264f3021f5e13f7.

**Development progress.** 24d 17h 47m 23s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-912) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_912.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 911 — Limit transform sampling to the visible region

The close transform sampler uses the source rows and columns required by the visible portion of the canvas. The headless comparison reproduced the same display bytes on native Apple Silicon and Rosetta. This checkpoint is included in the build 912 Universal package. [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_912.md).

## 2026-11-30 — Step 910 — Preview masked layers and Smart Objects at high zoom

Zoomed Free Transform now shows eligible groups, pixel and vector masks, and resolved Smart Objects in the visible canvas region. Linked masks follow the transform, including a margin for feathering. Unlinked masks retain their document position.

The native Debug test compared 35,802 display pixels with the normal Photato commit across 18 combinations. The fixtures include an inverted feathered pixel mask, an inverted cubic vector mask, and a Smart Object that began in perspective. Five retained Photoshop scale comparisons reproduced all 27,385 editable RGBA pixels and their layer bounds on both architectures.

Both architectures passed 848 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 8e24a5ccce5408cf695a773c8c0d01488f7b4fca3d7b5e77e25996352736835b.

**Development progress.** 24d 17h 31m 44s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-910) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_910.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 909 — Keep close Free Transform previews sharp on large canvases

Free Transform now draws the visible region of eligible large RGB raster documents when zoomed in. Pan, zoom and window resizing update the view while the original pixels remain available for the final commit.

The native test moved a raster stamp on a 300,000 × 300,000 canvas and matched the committed display after changes to pan, zoom and viewport size. A separate test compared 36,540 displayed pixels across axis scaling, affine rotation, perspective and three interpolators. Five retained Photoshop desktop scale comparisons also reproduced all 27,385 editable RGBA pixels and layer bounds on both architectures.

Both architectures passed 847 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 d883e65458ce56fcf166418cc943f5e79de4ae81d7d0ad995ee448d04dbe8eaa.

**Development progress.** 24d 17h 14m 54s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-909) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_909.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 908 — Scale edited sparse layers at the maximum document size

Free Transform can resample eligible nonuniform RGB8 layers at 300,000 pixels per side. The tiled Bicubic path preserves the implicit fill and the edited tiles, including transparent areas across tile boundaries. The native layer and Photato API commit use the same sampler.

The 75% scale matched 20,725 RGBA samples against bounded dense reference crops, including the true layer edges. A reduction to one pixel retained the sample selected by the normalized filter weights. All five earlier Photoshop desktop comparisons retained matching editable bounds and all 27,385 RGBA pixels on both architectures.

Both architectures passed 844 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ package passed verification and offscreen launch on both architectures. SHA-256 de971b16277955801b540b7f5cdd0407ca931799de895d9b8de1d5f91c1db43a.

**Development progress.** 24d 16h 57m 22s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-908) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_908.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 907 — Match Photoshop bicubic output during editable layer scaling

Free Transform applies a separable Bicubic filter to eligible editable RGB8 layers scaled along their axes. It keeps the layer at the requested whole-pixel origin and preserves editable transparency. The Photato HTTP command follows the same native commit path, including Undo and stale revision protection.

Build 907 matched the editable PSD layer bounds and all 27,385 RGBA pixels in five Photoshop 2026 desktop comparisons on both Mac architectures. The cases cover enlargement, reduction, mixed axis scales, and opaque and transparent layers. The measured bytes belong to decoded editable layers.

Both architectures passed 842 selected tests. The output audit recorded 100 passes and 31 cases below the threshold. The signed Universal macOS 14+ ZIP passed verification and offscreen launch on both architectures. SHA-256 8c516a61c34e631187b7f9ef2711d7d7dcafd820224fef6ad425cb5163e5775d.

**Development progress.** 24d 16h 31m 29s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-907) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_907.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 906 — Keep editable raster samples intact during whole-pixel moves

Whole-pixel Free Transform moves keep the raster's original component samples and the hidden RGB beneath transparent pixels. Blur More resolves the same whole-pixel location in older documents that store translation across a layer position and an affine transform. It uses the existing sparse filter and keeps the document-space selection and filter mask aligned.

Build 906 matched the editable layer bounds and every stored RGBA sample in 28 Photoshop comparisons on each Mac architecture. Build 905 matched 20 of the same comparisons. The cases cover Move, Free Transform with three interpolators, and Blur More on opaque or transparent layers with pixels beyond the canvas. They measure editable layer output in PSD.

Both architectures passed 822 selected tests. The output audit recorded 95 passes and 31 cases below the threshold. The signed Universal macOS 14+ ZIP passed extraction and offscreen launch on both architectures. SHA-256 ba4200fd1ad9f5dca8e782a6b2d7b2e75874e6f1a179d92c4a418a6e700a0a66.

**Development progress.** 24d 15h 23m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-906) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_906.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 905 — Keep saved alpha channels in layered Photoshop files

Layered Photoshop files can list merged transparency before saved alpha in their metadata. Photato opens the saved channel as editable coverage and keeps the transparency attached to the image preview when exporting PSD or PSB. Older files with saved-only channel metadata continue to open.

The Apple Silicon and translated Intel builds matched the saved layer bounds and every stored and merged RGBA sample in six Photoshop Blur More comparisons. The inputs were saved Photoshop raster layers after scale, rotation, and a fractional move. For each input, Photato reproduced the whole-layer result and the result inside the same saved selection. Free Transform interpolation remains a separate comparison.

Both architectures passed all 776 selected tests. The output audit recorded 67 passes and 31 cases below the threshold. The Universal macOS 14+ ZIP passed signature, extraction and offscreen launch checks on both slices. SHA-256 7d9718ee7f00237afaca41102f33d15542cbfc2f3cb2cc0ebe327cc007f3f12c.

**Development progress.** 24d 15h 5m 58s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-905) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_905.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 904 — Blur More follows layers beyond the canvas

Blur More follows an integer-positioned raster layer past the canvas edge. Select All preserves existing off-canvas samples. Eligible selected edits on layers at the axis limit use smaller working areas, with one pixel of source data on each shared edge. Shifted Smart Objects keep Blur More editable.

Both optimized architectures matched every stored RGBA sample and the layer bounds in eight Photoshop PSD outputs across RGB8, RGB16 and RGB32. The shifted RGB8 Smart Filter also matched all 12,936 stored pixels. The native and authenticated HTTP tests verified a shifted 300,000-pixel-wide selection and Undo. Sparse Float32 output at 300,000 × 300,000 preserves the exact tested HDR samples, including hidden RGB and off-canvas samples. Blur More retains locked Float32 opacity through feathered selections.

The output audit reproduced all 92 recorded cases. 61 passed the strict threshold and 31 fell below it.

All 775 selected optimized tests passed on Apple Silicon and translated Intel. Both slices also replayed the two large Photoshop examples, with 12,590,081 stored pixels each. The Universal macOS 14+ ZIP passed signature, extraction and offscreen launch checks on both architectures. SHA-256 `ab68f258b14f82578b49d4d76c77e66587f743263f6275850c9303387a18a9fc`.

**Development progress.** 24d 14h 13m 16s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-904) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_904.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 903 — Run Blur More on large documents

Blur More now applies to large RGB layers and editable Smart Filters. The renderer reads a one-pixel border around each patch, so it keeps the same samples across tile boundaries. Rectangular selections use the same calculation and preserve the source outside the selection.

Two 4,097 × 3,073 Photoshop PSDs matched all 12,590,081 stored pixels each, including the opaque and translucent cases. The two selected-area comparisons use the full Photoshop result inside the rectangle and the original outside. Both optimized architectures also passed native and HTTP tests for 300,000 × 300,000 sparse raster layers and Smart Objects.

The Xcode Debug app built and passed the focused core tests. All 768 selected optimized tests passed on Apple Silicon and translated Intel. Both slices separately replayed the large Photoshop examples and the smaller Blur More references. The Universal macOS 14+ ZIP passed signature, extraction and both offscreen launch checks. SHA-256 `47368b8eee20f72083a377bfeab5f1367c3281b5ef7fd536499bd53721b46132`.

**Development progress.** 24d 12h 43m 26s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-903) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_903.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-11-30 — Step 902 — Match Photoshop’s Blur More and keep the filter editable

Blur More now uses the measured Photoshop operation at RGB8, RGB16 and RGB32. The filter stays editable in PSD and PSB and works through the native editor and both local APIs.

All 93,540 pixels and all 41,870 affected pixels match across eleven owned Photoshop examples. They include an RGB8 selection, dense HDR colour, translucent layers and sparse RGB32 opacity. All four Smart Filter controls match the 1,280-pixel reference. Build 901 matched zero pixels while the filter was visible or its black mask bypassed.

The Xcode Debug app and all 765 selected optimized tests passed on Apple Silicon and translated Intel. Each optimized architecture passed 128 recent checks and 12 additional layer placement and trimming checks. Independent replay verified both slices against the same Photoshop samples. The signed Universal macOS 14+ ZIP passed both offscreen launches. SHA-256 `788b9f02c64418298b7103e2d897c093f1e51da269750c4e16ed9aeb1afbfe89`.

**Development progress.** 24d 11h 28m 10s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](../PhotoCraftSwift/docs/DEVLOG.md#dev-step-902) · [Qualification](../PhotoCraftSwift/docs/SOURCE_PUBLICATION_902.md) · [Output audit](../PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

[Latest entries](../DEVELOPER_DIARY.md) · [Archive index](README.md) · [Previous page](part-12.md) · [Next page](part-10.md)
