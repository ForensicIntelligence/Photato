# Exact Smart Filter visibility and masking

Hiding a Smart Filter stack or fully masking it now preserves the exact unfiltered Smart Object composite. The filters and mask stay editable and can be restored without reapplying them.

On the 1,280-pixel translucent reference, both controls match the stored Photoshop RGB8 and alpha samples across the full image. Build 900 already matched those stored samples. The new build also preserves all 1,280 internal Float32 pixels, up from 1,232. Visible Blur More and bypassing its black mask both remain below the output threshold.

The Xcode Debug build and all 764 selected optimized tests passed on Apple Silicon and translated Intel. Each architecture passed 127 recent checks, including the new identity test and the two checks that failed in build 900. The two separate strict Shape Blur triangle comparisons still fail. The signed Universal macOS 14+ ZIP passed extraction and both offscreen launch checks. SHA-256 `3a43e2b4942c2e9276161a281cd5ccde01cab01400183cd9d82c6198acab60cb`.

The shared renderer keeps a no-effect stack on the ordinary Smart Object rendering path. Linked sources and imported appearances keep their existing preparation paths. Tests cover three depths, affine and projective placement, the dense and paged compositors, mask bypass, partial density, and a single revealed pixel. The authenticated API checks mask editing and Undo using the same renderer.

In Photoshop 2026, the owned RGB8 chart was converted to a Smart Object, saved as a baseline, and given a Blur More Smart Filter. Save a Copy captured the visible stack, the hidden stack, an enabled black mask, and the same mask bypassed. Photato ran the equivalent states through its shared commands. Stored RGBA8 comparisons used independently decoded PSD merged samples. Raw native Float32 composites compared Photato before and after each action.

- [Qualification receipts](SOURCE_PUBLICATION_901.json)
- [Output audit](OUTPUT_PARITY_AUDIT.md)
- [Adobe Smart Filter controls](https://helpx.adobe.com/photoshop/desktop/effects-filters/smart-filters/apply-and-manage-smart-filters.html)
- [Adobe Smart Filter masking](https://helpx.adobe.com/photoshop/desktop/effects-filters/smart-filters/mask-smart-filter-effects.html)
