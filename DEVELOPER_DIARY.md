# Photato Developer Diary

**[Full diary archive on GitHub](diary/README.md)** · [Website edition](https://www.forensicintelligence.ca/photato/diary.html#entries)

Source build **1007** · The 10 most recent entries, newest first.

## 2026-12-01 — Step 1007 — Preserve authored RGB32 previews and independent clipping

Photato preserves verified RGB32 preview arithmetic in eligible flat and grouped Photoshop documents. Normal clipping with Blend Clipped Layers as Group disabled now matches the measured Photoshop output at an empty stack start, inside an isolated Normal group, or over an opaque backdrop.

Each optimized Mac architecture matched all 70,200 source pixels from two flat references and 36,864 from nine clipping references. The 22 PSD and PSB exports matched 214,128 stored pixels per architecture. Both action APIs and native saves use the same Swift engine.

Independent root and Pass Through clipping over partially transparent backdrops still differs. These comparisons check the stored preview planes in the named fixtures. Full Photoshop workflow and whole-file parity remain open.

Both Mac architectures passed 1,023 selected checks. The signed Universal macOS 14+ preview passed both offscreen checks.

**Development progress.** 25d 21h 1m 19s of recorded work · 55% estimated Photoshop 2026 desktop workflow parity.

[Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1007) · [Qualification](PhotoCraftSwift/docs/SOURCE_PUBLICATION_1007.md) · [Output audit](PhotoCraftSwift/docs/OUTPUT_PARITY_AUDIT.md).

## 2026-12-01 — Step 1006 — Verify authored preview planes through both APIs

Existing nine-reference API regressions now compare the original plane count and original words. Two discovery fields describe verified preview arithmetic and transparent-white raster padding. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1006).

## 2026-12-01 — Step 1005 — Verify flat-stack source arithmetic and transparent padding

Two independent Photoshop flat-stack saves matched on both Debug architectures. A broader Intel test detected a stale host-specific expectation for an authored layer stack. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1005).

## 2026-12-01 — Step 1004 — Preserve three-plane previews and saved selections

Seven opaque Photoshop group references retained their three process planes and distinct saved selections through PSD and PSB. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1004).

## 2026-12-01 — Step 1003 — Write grouped PSD previews from background jobs

Layer sections and composite rendering run in separate writer frames. Native saves and both HTTP job routes share the repaired writer. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1003).

## 2026-12-01 — Step 1002 — Compare grouped previews beyond container parsing

The PSD decoder hands a bounded source view to the verifier after completing the large container frame. This repaired the authenticated import path. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1002).

## 2026-12-01 — Step 1001 — Verify the saved arithmetic of RGB32 groups

Four independent grouped references established the arithmetic when opening eligible files directly. The first authenticated upload exposed excessive stack usage. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1001).

## 2026-12-01 — Step 1000 — Carry verified RGB32 rounding into edits

Cropped previews, sparse rendering and pass-through groups retain the source arithmetic during editing. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-1000).

## 2026-12-01 — Step 999 — Retain Photoshop rounding for verified masks

Fused arithmetic reproduced the captured overlapping outputs when running on Intel. The reader retains the arithmetic only when the saved words agree. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-999).

## 2026-12-01 — Step 998 — Recover overlapping editable RGB32 vector masks

The saved composite is checked against candidate overlapping vector coverage. An early translated-Intel export still differed until the measured source rounding was carried into the renderer. [Development record](PhotoCraftSwift/docs/DEVLOG.md#dev-step-998).
