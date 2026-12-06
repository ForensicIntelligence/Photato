# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **1016** · The 10 most recent entries, newest first.

## 2026-12-06 — Step 1016 — Preserve Exposure coverage and prepare developer handoff

The local Universal checkpoint includes the beta follow-up for floating windows, zoom and resize, default measurements and update checks. Flatten can reuse completed composite work and draws the baked Background directly in the qualified RGB32 path. Exposure now preserves tested transparency and uses measured channel and selection rounding. The handoff records how to run, test, compare and continue the app.

The optimized Apple Silicon regression accounted for 6,587 cases. 6,497 passed, 75 failed, 15 skipped, and 0 were interrupted. The published source and download remain at 1015. Recorded development time is 28d 8h 52m 59s. The estimated desktop workflow parity remains 55%.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1016) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1016.md) · [Developer handoff](DEVELOPER_HANDOFF.md)

## 2026-12-02 — Step 1015 — Improve floating windows, movable previews, and canvas feedback

Photato opens to an empty workspace and opens images in separate windows by default. The option to open documents as tabs is in Settings. Floating images now own their dialogs. Layer Style, filters, Curves, Levels and other live adjustments use movable preview panels. Applied effects appear below their layers and can be opened for editing.

Liquify, Select and Mask, and Content-Aware Fill keep their previews inside their panes. Layer moves and Sky Replacement keep showing completed previews during a drag. Local image generation queues one model session at a time on Macs with 16 GiB or less.

The UI and API regression run passed 176 tests. Recorded development time is 26d 2h 38m 49s. The estimated Photoshop 2026 desktop workflow parity remains 55%.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1015) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1015.md)

## 2026-12-01 — Step 1014 — Extend editable Knockout across RGB blend modes

Shallow and Deep Knockout support more blend modes in RGB8, RGB16 and RGB32. The shared renderer handles differences in how Photoshop mixes Fill Opacity, fractional transparency and RGB color choices. Darker Color and Lighter Color choose an entire RGB color. PSD and PSB keep the settings editable.

Blending Options, the Photato API and the Adobe-compatible layer manifest share the same Knockout data. The supported list varies by bit depth. Combined Knockout with Blend If or active layer effects remains under study.

Each test run matched all 392 Photoshop reference composites exactly. The release tests passed on Apple Silicon and Intel under Rosetta. In the live Photato check, Undo restored the original Shallow style after changing it to Deep.

Recorded development time is 26d 2h 34m 53s. The overall Photoshop 2026 desktop workflow estimate stays at 55%.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1014) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1014.md)

## 2026-12-01 — Step 1013 — Add OpenRouter image generation and editing

Photato can use your OpenRouter key and chosen image model for Generate Image and Prompt to Edit. OpenRouter Settings includes a searchable model list and indicates which models accept an image. The key is stored in Keychain.

The AI Workspace has an OpenRouter tab. An optional setting makes OpenRouter the provider for the two Edit menu commands. Generated and edited images arrive as new layers, with one Undo step. The authenticated Photato API can use the same commands after you enable access in OpenRouter Settings.

Recorded development time is 26d 2h 17m 36s. The overall Photoshop 2026 desktop workflow estimate stays at 55%.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1013) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1013.md)

## 2026-12-01 — Step 1012 — Fix document windows, Levels and generated PSD copies

Use the Move tool to copy artwork between documents by dragging it onto another canvas or tab. Floating documents can come forward independently. Closing the last document leaves a workspace with New Document and Open.

Command‑L opens Levels on the active document. The histogram has black, midtone and white input handles, plus black and white output handles. Model Setup is visible at the top of local generation sheets. On Macs with 16 GB of memory or less, supported local diffusion pipelines use their reduced-memory mode and start with one variation.

Save a Copy makes a Photoshop-format copy with editable layers and embedded variations. About Photato thanks contributors, starting with `plugsnpixels`.

Recorded development time is 26d 2h 17m 36s. The overall Photoshop 2026 desktop workflow estimate stays at 55%.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1012) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1012.md)

## 2026-12-01 — Step 1011 — Add editable Knockout to Normal RGB layers

Photato can edit Shallow and Deep Knockout in Blending Options and through the authenticated API. PSD and PSB preserve the setting.

Both optimized architectures passed 1,100 selected checks. The Knockout matrices matched every stored composite sample in 51 owned Photoshop files, covering 208,896 pixels per architecture. Twelve holdouts passed editable PSD and PSB round trips.

The qualified Knockout paths cover Normal RGB layers, Fill Opacity, group boundaries and grouped clipping. Other blend modes, combined effects and maximum-size whole-canvas editing remain open.

Recorded development time was 26d 1h 24m 06s. The overall Photoshop 2026 desktop workflow estimate remains 55%.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1011) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1011.md) · [Reference notes](PhotoCraftSwift/docs/KNOCKOUT_1011.md)

## 2026-12-01 — Step 1010 — Match RGB32 Blend If composites on Normal layers

Photato matches the tested Photoshop RGB32 Normal layer composites when either Blend If range is active, including mixed opacity and fill.

The renderer keeps the source and backdrop interpolation in linear color, preserves transparent areas outside the raster, and uses the full lower layer when the viewport covers only part of a document.

Both optimized architectures passed 1,097 selected checks. The native RGB32 matrices matched 110,592 visible pixel and alpha samples in 27 Photoshop files. Nine files matched the decoded PSD composite and preserved their ranges and rendered samples through editable PSB.

The tested cases cover Normal pixel layers. RGB32 adjustments, other blend modes, clipping and effect combinations need additional comparisons.

Recorded development time was 25d 23h 57m 55s. The overall Photoshop 2026 desktop workflow estimate remains 55%.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1010) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1010.md) · [Reference notes](PhotoCraftSwift/docs/BLEND_IF_1010.md)

## 2026-12-01 — Step 1009 — Add editable Blend If ranges to layers

Photato can edit Blend If for pixel and adjustment layers through Blending Options and the authenticated API. Gray and RGB ranges remain editable in PSD and PSB files.

A separate range for This Layer and Underlying Layer controls how the current layer blends into the artwork below. The Layers filter finds active ranges. The adjustment renderer preserves existing transparency, and 16-bit Posterize uses the corrected boundary calculation.

Both optimized architectures passed 1,096 selected checks. The tested Photoshop references matched all 249,856 RGB8 and RGB16 raster pixels and 65,536 adjustment pixels in every saved channel. Four clear-backdrop RGB32 files also matched 16,384 alpha words.

Full 32-bit Blend If compositing, knockout, layer effect interactions and other advanced blending cases still need qualification. These comparisons cover the documented fixtures.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1009) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1009.md) · [Reference notes](PhotoCraftSwift/docs/BLEND_IF_1009.md)

## 2026-12-01 — Step 1008 — Filter grouped layers and advanced blending settings

Photato’s Layers panel and authenticated API can filter folders and their descendants or find layers that use advanced blending settings.

Closing sibling folders hides their contents and moves a hidden selection to its visible parent. Advanced Blending matches independent clipping, RGB channel restrictions and retained enabled effect flags. Editable PSD and PSB saves use the current channel restrictions once and remove the block when the restrictions are cleared.

Both optimized architectures passed all 1,067 selected checks. The independently authored Photoshop PSD kept the expected filter matches through native, PSD and PSB saves. The native Group picker, sibling disclosure and child-to-parent selection were exercised on the signed Apple Silicon app.

Blend If, knockout and some transparency options remain open. The qualified release preserves the documented limits of earlier RGB32 comparisons.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1008) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1008.md) · [Reference notes](PhotoCraftSwift/docs/LAYER_GROUP_FILTER_1008.md)

## 2026-12-01 — Step 1007 — Preserve authored RGB32 previews and independent clipping

Photato preserves verified RGB32 preview arithmetic in eligible flat and grouped Photoshop documents. Normal clipping with Blend Clipped Layers as Group disabled now matches the measured Photoshop output at an empty stack start, inside an isolated Normal group, or over an opaque backdrop.

Each optimized Mac architecture matched all 70,200 source pixels from two flat references and 36,864 from nine clipping references. The 22 PSD and PSB exports matched 214,128 stored pixels per architecture. Both action APIs and native saves use the same Swift engine.

Independent root and Pass Through clipping over partially transparent backdrops still differs. These comparisons check the stored preview planes in the named fixtures. Full Photoshop workflow and whole-file parity remain open.

Both Mac architectures passed 1,023 selected checks. The signed Universal macOS 14+ preview passed both offscreen checks.

**Development progress.** 25d 21h 1m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1007) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1007.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).
