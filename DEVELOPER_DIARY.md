# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **1020** · The 10 most recent entries, newest first.

## 2026-12-08 — Step 1020 — Implement 17 Layer, Style, Edit, Selection, and View commands

Added 17 pending Photoshop 2026 commands across the shared Swift engine, native menus, and Photato `/v1` Automation API: Delete Hidden Layers, Rasterize All Layers, Flatten All Masks, Hide/Show All Effects, Scale Effects, Toggle Last State (`Alt+Cmd+Z` / `F1`), Edit > Purge (`Undo`, `Clipboard`, `Histories`, `Video Cache`, `All`), Select > Grow and Select > Similar (across RGB8/RGB16/RGB32), and View commands (`200%`, `Fit Layer(s) on Screen`, `Print Size`, and non-destructive `Flip Horizontal` with mirrored pointer mapping). Reconciled 6 already-bound menu commands in the command ledger, moving 23 commands out of pending (494 partial, 163 pending of 657).

The complete optimized Apple Silicon regression accounted for all 6,601 cases: **6,585 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions. The Universal build 1020 archive (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict signature verification and offscreen workspace launches on Apple Silicon and under Rosetta. Build 1020 is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity is 57%. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1020) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1020.md)

## 2026-12-07 — Step 1019 — Repair Shape Blur, Lighting Effects, and PhotoCraft imports

Shape Blur now matches the saved Photoshop triangle samples in RGB8 and RGB32. Lighting Effects preserves the two-pixel edge around a translated PhotoCraft Smart Object. Imported Angle gradients, adjustments, uncached Smart Objects, uncached PhotoCraft text (all 324,000 sample words across RGB8, RGB16, and RGB32), and all 357 uncached PhotoCraft Smart Filter programs (274,176 words) match their frozen source expectations bit for bit without modifying any fixture bytes or changing native Photoshop 2026 rendering. Historical Source13 paged composition parity also matches all 24 frozen stacks alongside current dense-versus-paged equality, and Clone Stamp and Focus match the historical Apple Silicon stroke references for encoded RGB32 surfaces.

The final complete optimized Apple Silicon regression accounted for all 6,590 cases: **6,574 passed, 0 failed, and 16 skipped**, with 0 missing and 0 interruptions — resolving all 14 failures from build 1018 as well as the Workflow Guide menu-coordinate test. The Universal build 1019 archive (`arm64` + `x86_64`, macOS 14.0 minimum) passed strict signature verification and offscreen workspace launches on Apple Silicon and under Rosetta. Build 1019 is published on both `development` and `main`. Estimated Photoshop 2026 desktop workflow parity remains 55%. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1019) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1019.md)

## 2026-12-07 — Step 1018 — Preserve imported gradients and RGB16 Smart Object pixels

Imported PhotoCraft gradients now preserve their original final-stop rounding. RGB16 Smart Objects also retain visible source samples when the stored raster extends past the canvas. The Crop and Image Stack regressions now compare the stored PSB representation and the independently calculated RGB16 values.

The full optimized Apple Silicon run accounted for all 6,590 cases. 6,560 passed, 14 failed and 16 skipped. There were no interruptions. 7 previously failing cases passed. No new cases failed. The Universal preview passed signature, macOS 14 deployment target and offscreen launch checks on Apple Silicon and Intel under Rosetta. The desktop parity estimate remains 55%. Recorded development time is 28d 11h 23m 55s. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1018) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1018.md)

## 2026-12-07 — Step 1017 — Faster Exposure previews and measured HDR Clone Stamp

Exposure now reuses its measured transfer in large RGB previews. Native linear RGB32 Clone Stamp uses the arithmetic measured in Photoshop, with exact results at 100 tested pixels. The branch carries a matching Universal preview and its regression receipt.

The complete 6,590-case Apple Silicon run passed 6,553 tests, failed 21 and skipped 16. Both new Clone Stamp tests passed. Every case was accounted for and the failure list was identical to the preceding Exposure run. The desktop parity estimate remains 55%. Recorded development time is 28d 10h 19m 17s. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1017) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1017.md)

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
