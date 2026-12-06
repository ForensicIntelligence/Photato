# Flatten Image

Layer > Flatten Image and the Layers context menu combine visible artwork into one opaque Background layer over white. Hidden layers require confirmation in the native UI. Cancel, cancellation and changed-source checks preserve the original. The full document is rendered even with a pixel selection; the selection is retained. One Undo restores the original editable graph.

Ordinary static RGB stacks use the shared native compositor, including groups, clipping, transforms, masks, type, shapes, adjustments, effects and resolved Smart artwork within its existing feature/resource budgets. Large output uses pages or implicit pixels; committed resolution is not reduced. The working composite is Float32. For partially transparent composites, Flatten applies the white matte and stores the requested depth in one tile mapping. Integer output is quantized once at document precision, and Float32 output retains extended samples. The matte resolves implicit pixels once and visits allocated tiles.

An aligned, visible, opaque single-layer native RGB, Gray, CMYK or Lab document keeps its numerical source planes and profile. Eligible flat Normal CMYK and Lab stacks at 8 and 16 bits per channel flatten their retained numerical components over paper. CMYK uses zero ink for paper. Lab uses full lightness and neutral chroma. The new Background preserves document depth and profile. PSD and PSB use its stored CMYK or Lab process samples for the merged image and omit redundant merged transparency for the opaque Background. Saved auxiliary channels remain separate. Rich native-component stacks, layered Gray, Indexed, Bitmap, ink and temporal documents still need additional composition support.

Document selection, saved channels, guides, paths, profiles, comps, metadata and libraries remain document-owned. Missing references to removed layers stay observable rather than silently deleting comp or variable definitions. Exact Photoshop handling of those contexts still requires independent qualification. Artboard layers bake through the compositor; the resulting Background uses current canvas coordinates. No layer-specific Smart Object, group, style or mask remains on the new Background.

Compact RGB raster stacks can use a matching full-resolution editor snapshot. The ordinary compositor prepares the same-sized image when the snapshot is missing or stale. This covers 8-, 16-, and 32-bit documents up to 2,097,152 canvas pixels without reducing resolution or clamping Float32 highlights. The full editor redraw can share the single opaque linear Float32 Background’s stored tiles. Regional and forced-paged renders continue to use their existing paths. The same Flatten command handles desktop, authenticated Photato requests and Adobe-compatible action replay. [Qualification and measurements](BETA_FEEDBACK_2026-12-03.md#december-4-2026--verify-issue-8-and-build-1015)

## APIs and Actions

The Photato operation is layer.flatten with optional Boolean discardHiddenLayers (default false). Hidden layers without explicit true return422; invalid input returns400 and busy/stale/revoked operations retain409 handling. State exposes flattenImage availability, hidden IDs, confirmationPending and confirmation requirements. The native UI, API and semantic Actions use the same source-bound prepared edit and history path. Targeted channel/mask contexts require returning to the composite document target.

The published Adobe flattenImage actionJSON event (FltI) runs through existing /v2/execute-actions and /v1/action-jobs resource jobs. No route is invented. Both interfaces keep isolated resource/job lifecycles and hosted output. Adobe's own v2 migration example contains this event; that does not establish complete descriptor or service equivalence.

Semantic recording/replay requires native Actions43. Older operation minimum versions, including Pattern42 and pixel Fill/Stroke41, remain. Native document version84 is unchanged; Background requires83or84when negotiated over the API. There are236typed Photato commands. Factory menu title/order and the absence of a dedicated factory Flatten shortcut are preserved. No canvas tool or modifier cursor action is added.

## CMYK and Lab verification

The 16 owned controls cover 8- and 16-bit inputs, opaque and partly transparent bases, and translated Normal layers with graded alpha. The PSD and PSB merged process words match Photoshop's separately saved Flatten, Multichannel and Delete Channel outputs. Opaque merged-only Photoshop inputs reopen as Backgrounds. Saved alpha and spot channels retain their words in the checked raw and PackBits exports. All 106 focused tests passed on Apple Silicon and Intel under Rosetta. [Development record](DEVLOG.md#december-4-2026--flatten-native-cmyk-and-lab-layers)

## Initial RGB verification

All 19 new cases pass. Of 312 affected optimized cases, 312 pass; 0 fail with 0 assertions and 0 unexpected errors. There are 0 crashes. Independent checks verify 48 RGBA bytes across three analytical vectors and three PNGs, plus six PSD/PSB headers.

At the initial RGB checkpoint, native-component, palette, ink and temporal flattening were open. Full Photoshop output/defaults/live UI, complete L02 merge/rasterization, supported platforms, dense capacity and physical60fps remain open. All104complete scopes are preserved.

Tests use owned artwork, native offscreen controls and real loopback HTTP jobs. They do not constitute live Photoshop qualification. The saved source manifest, binary hash and attempt logs bind the results to the tested source. Installed preview283, private full-source backup298 and store archive332 remain unchanged.

[Adobe desktop workflow](https://helpx.adobe.com/photoshop/desktop/create-manage-layers/get-started-layers/flatten-layers-in-an-image.html) · [Official event IDs](https://developer.adobe.com/photoshop/uxp/2022/ps-reference/media/eventcodes) · [Adobe v2 example](https://developer.adobe.com/firefly-services/docs/photoshop/guides/photoshop-v2-beta/v1-to-v2/convenience-apis/side-by-side) · [Evidence](FLATTEN_IMAGE_REFERENCES.json)
